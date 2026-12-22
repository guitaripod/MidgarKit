import Foundation
import MidgarCore

extension MidgarBoardModel {
    /// One thing to bring to the service.
    enum Errand: Equatable {
        case choice(MidgarBoardRecord.Choice)
        case letter(UUID)
        case deletion(UUID)
    }

    /// The pauses between attempts while nothing gets through, the last one for all that follow.
    static let pauses: [Duration] = [.seconds(5), .seconds(15), .seconds(60), .seconds(300), .seconds(900), .seconds(1_800)]
    /// How long pictures wait when the service has no room for them.
    static let pictureRest: TimeInterval = 3_600

    /// Sends what the person wrote and returns the conversation it belongs to at once; the message travels on its own from here. Nil when there is nothing to send.
    /// - Parameters:
    ///   - conversation: Where it is said; nil begins a new conversation.
    ///   - door: How the person came to the board.
    @discardableResult
    public func send(_ draft: MidgarBoardDraft, in conversation: UUID? = nil, through door: MidgarBoardDoor = .settings) -> UUID? {
        guard !draft.words.isEmpty || !draft.pictures.isEmpty else {
            return nil
        }
        record.drafts[MidgarBoardRecord.key(conversation)] = nil
        return post(letter(with: draft, in: conversation, through: door))
    }

    /// Writes a letter from a draft, with the facts about the app when it begins a conversation.
    private func letter(with draft: MidgarBoardDraft, in conversation: UUID? = nil, through door: MidgarBoardDoor) -> MidgarBoardLetter {
        let id = UUID()
        let context = conversation == nil ? context(crash: draft.crash, starter: draft.starter, from: door) : nil
        var letter = MidgarBoardLetter(id: id, thread: conversation ?? id, text: draft.words, pictures: draft.pictures, context: context, writtenAt: surroundings.now())
        letter.refusal = conversation.flatMap { self.letter($0)?.refusal }
        return letter
    }

    /// Puts a letter on its way and returns the conversation it belongs to.
    private func post(_ letter: MidgarBoardLetter) -> UUID {
        record.letters.append(letter)
        persist()
        changed()
        deliver()
        return letter.thread
    }

    /// Tries a refused message once more. Where the first message of its conversation was refused, all of them are tried, since none can arrive without that one.
    public func retry(_ letter: UUID) {
        let whole = self.letter(letter).flatMap { self.letter($0.thread) }.flatMap { $0.refusal == nil ? nil : $0.id }
        for index in record.letters.indices where record.letters[index].id == letter || record.letters[index].thread == whole {
            record.letters[index].refusal = nil
            record.letters[index].notBefore = nil
            record.letters[index].isOvertaken = false
        }
        changed()
        deliver()
    }

    /// Takes back a message the board has not got, and with the first one of a conversation everything else in it. One that is on the wire right now cannot be stopped; when it begins a conversation, that is deleted as soon as it arrived.
    public func withdraw(_ letter: UUID) {
        guard let found = self.letter(letter), !found.isPosted else {
            return
        }
        guard sending != letter else {
            if found.isOpening {
                delete(letter)
            }
            return
        }
        record.letters.removeAll { $0.id == letter }
        Task { [store] in
            await store.forget(found.pictures.map(\.id))
        }
        guard !found.isOpening, conversation(found.thread) != nil else {
            forget(found.thread)
            return
        }
        persist()
        changed()
    }

    /// Begins a new conversation with a message that its own one could not take, and returns the new one. What the person was writing there goes along, since there is no place for it either.
    public func startOver(with letter: UUID) -> UUID? {
        guard let found = self.letter(letter), found.refusal != nil else {
            return nil
        }
        record.letters.removeAll { $0.id == letter }
        let new = self.letter(with: MidgarBoardDraft(text: found.text, pictures: found.pictures), through: found.context?.from ?? .answer)
        record.drafts[MidgarBoardRecord.key(new.thread)] = record.drafts.removeValue(forKey: MidgarBoardRecord.key(found.thread))
        return post(new)
    }

    /// Waits until everything that can be sent right now is with the service, for an app that asks for a moment before it is suspended.
    public func finishSending() async {
        await delivering?.value
    }

    /// Brings everything that waits to the service, one thing after another, unless that is happening already.
    func deliver() {
        guard isLoaded, delivering == nil else {
            return
        }
        returning?.cancel()
        delivering = Task { [weak self] in
            await self?.run()
        }
    }

    /// Carries one errand after another until there is none or the board cannot be reached. A run that was called off, since the Midgar ID went, leaves what was written after that to the next one.
    private func run() async {
        while !Task.isCancelled, let errand = nextErrand {
            do {
                try await carry(errand)
                failures = 0
                trouble = nil
            } catch {
                guard !Task.isCancelled else {
                    break
                }
                guard let trouble = trouble(for: error, on: errand) else {
                    settle(errand, with: error)
                    continue
                }
                hold(trouble)
                delivering = nil
                return
            }
        }
        delivering = nil
        nextErrand == nil ? returnForHeldLetters() : deliver()
        changed()
    }

    /// What goes next. A no to the helper leaves before anything it could read, a yes after the message it is about.
    var nextErrand: Errand? {
        if let choice = record.choice, !choice.on {
            return .choice(choice)
        }
        if let letter = nextLetter {
            return .letter(letter)
        }
        return record.choice.map(Errand.choice) ?? record.deletions.first.map(Errand.deletion)
    }

    /// The first letter that may leave. One that waits holds back the later ones of its conversation, so they arrive in the order they were written.
    private var nextLetter: UUID? {
        let now = surroundings.now()
        var held: Set<UUID> = []
        for letter in record.letters {
            let waits = letter.notBefore.map { $0 > now } ?? false
            if letter.refusal == nil, !waits, !held.contains(letter.thread) {
                return letter.id
            }
            if !letter.isPosted, letter.refusal == nil || letter.isOpening {
                held.insert(letter.thread)
            }
        }
        return nil
    }

    private func carry(_ errand: Errand) async throws(MidgarHTTPError) {
        switch errand {
        case .choice(let choice):
            try await carry(choice)
        case .letter(let id):
            try await carry(letter: id)
        case .deletion(let id):
            try await service.delete(id)
            record.deletions.removeAll { $0 == id }
            persist()
        }
    }

    private func carry(_ choice: MidgarBoardRecord.Choice) async throws(MidgarHTTPError) {
        let helper = try await service.setHelper(choice.on, thread: choice.thread)
        guard record.choice == choice else {
            return
        }
        record.choice = nil
        note(helper)
        persist()
        changed()
        if choice.on, let thread = choice.thread {
            expectAnswer(in: thread, atOnce: true)
        }
    }

    private func carry(letter id: UUID) async throws(MidgarHTTPError) {
        if letter(id)?.isPosted == false {
            sending = id
            defer { sending = nil }
            changed()
            await describe(id)
            await saved()
            guard let letter = letter(id) else {
                return
            }
            try await post(letter)
        }
        try await sendPictures(of: id)
        guard let letter = letter(id), letter.isDelivered else {
            return
        }
        record.letters.removeAll { $0.id == id }
        persist()
        changed()
        if letter.isOpening {
            readOnDevice(letter)
        }
        expectAnswer(in: letter.thread)
    }

    /// Adds the facts to a letter written before they were gathered.
    private func describe(_ id: UUID) async {
        guard let letter = letter(id), letter.isOpening, letter.context?.version == nil else {
            return
        }
        if alongside == nil {
            await gather()
        }
        update(id) { $0.context = context(crash: letter.context?.crash, starter: letter.context?.starter, from: letter.context?.from) }
    }

    /// Everything that goes along with a draft that begins a conversation now, down to the crash it is about and how the person came. Nil until it is gathered.
    public func alongside(_ draft: MidgarBoardDraft, through door: MidgarBoardDoor) -> MidgarBoardContext? {
        alongside == nil ? nil : context(crash: draft.crash, starter: draft.starter, from: door)
    }

    /// The facts of the device with how the person came, which a Kids app keeps to itself.
    private func context(crash: String?, starter: MidgarBoardStarter?, from door: MidgarBoardDoor?) -> MidgarBoardContext {
        var context = alongside ?? MidgarBoardContext()
        if configuration.audience == .everyone {
            (context.crash, context.starter, context.from) = (crash, starter, door)
        }
        return context
    }

    /// Hands the words over. An answer this version cannot read still means that they arrived.
    private func post(_ letter: MidgarBoardLetter) async throws(MidgarHTTPError) {
        var answer: MidgarBoardThread?
        do {
            answer = try await service.post(letter)
        } catch {
            guard case .decoding = error else {
                throw error
            }
            MidgarBoardLog.error("the board took a message with an answer this version cannot read")
        }
        guard self.letter(letter.id) != nil else {
            return
        }
        update(letter.id) { $0.isPosted = true }
        for index in record.letters.indices where record.letters[index].thread == letter.thread && record.letters[index].refusal != nil {
            record.letters[index].isOvertaken = true
        }
        if letter.isOpening {
            readWhole.insert(letter.id)
        }
        if let answer {
            merge(answer)
        }
        persist()
        MidgarBoardLog.info(letter.isOpening ? "a report arrived" : "a message arrived")
    }

    /// Sends the pictures of a letter whose words arrived. One the service will not take is let go; it would hold up everything after it for good.
    private func sendPictures(of id: UUID) async throws(MidgarHTTPError) {
        while let letter = letter(id), let picture = letter.picturesToSend.first {
            if let data = await store.waitingData(picture) {
                do {
                    try await service.upload(data, contentType: Self.contentType(of: data), picture: picture, thread: letter.thread)
                    markStored(picture, in: letter.thread)
                } catch {
                    if error.serverCode == "busy" {
                        update(id) { $0.notBefore = surroundings.now().addingTimeInterval(Self.pictureRest) }
                        return
                    }
                    if trouble(for: error, on: .letter(id)) != nil {
                        throw error
                    }
                    MidgarBoardLog.error("the board did not take a picture: \(error.serverCode ?? "no code")")
                }
                await store.settle(picture)
            }
            update(id) { $0.picturesToSend.removeAll { $0 == picture } }
            persist()
            changed()
        }
    }

    /// What holds everything up until a later attempt, or nil when the failure is about this one thing alone. A service that does not know the way to a new conversation is not there yet.
    func trouble(for error: MidgarHTTPError, on errand: Errand? = nil) -> MidgarBoardTrouble? {
        switch error {
        case .offline, .timeout, .unauthorized, .cancelled:
            break
        case .rateLimited(_, let code):
            guard code != "daily_limit_reached" else {
                return nil
            }
        case .server(let status, _, _):
            guard status >= 500 || status == 0 else {
                return nil
            }
        case .tokenUnavailable(let isTransient):
            guard isTransient else {
                return nil
            }
        case .notFound:
            guard case .letter(let id) = errand, letter(id)?.isOpening == true, letter(id)?.isPosted == false else {
                return nil
            }
        case .paymentRequired, .decoding, .invalidRequest:
            return nil
        @unknown default:
            return nil
        }
        return error == .offline || !surroundings.isOnline() ? .offline : .unreachable
    }

    private func hold(_ trouble: MidgarBoardTrouble) {
        self.trouble = trouble
        changed()
        MidgarBoardLog.info("delivery waits: \(trouble)")
        comeBack(after: Self.pauses[min(failures, Self.pauses.count - 1)])
        failures += 1
    }

    /// Comes back by itself for letters the service asked to bring later.
    private func returnForHeldLetters() {
        let now = surroundings.now()
        guard let next = record.letters.filter({ $0.refusal == nil }).compactMap(\.notBefore).min() else {
            return
        }
        comeBack(after: .seconds(max(1, next.timeIntervalSince(now))))
    }

    private func comeBack(after pause: Duration) {
        returning?.cancel()
        returning = Task { [weak self, sleep = surroundings.sleep] in
            guard (try? await sleep(pause)) != nil else {
                return
            }
            self?.deliver()
        }
    }

    /// Ends an errand the service refused for good.
    private func settle(_ errand: Errand, with error: MidgarHTTPError) {
        MidgarBoardLog.error("the board refused: \(error.serverCode ?? "no code")")
        switch errand {
        case .choice(let choice):
            settle(choice, with: error)
        case .letter(let id):
            if case .rateLimited(let wait, _) = error {
                update(id) { $0.notBefore = surroundings.now().addingTimeInterval(wait ?? Self.untilTomorrow(from: surroundings.now())) }
            } else {
                refuse(id, as: Self.refusal(for: error))
            }
        case .deletion(let id):
            record.deletions.removeAll { $0 == id }
        }
        persist()
        changed()
    }

    /// Notes that the board will not take a message. When it was the first one of its conversation, the ones after it have nowhere to go either.
    private func refuse(_ id: UUID, as refusal: MidgarBoardRefusal) {
        for index in record.letters.indices where record.letters[index].id == id || record.letters[index].thread == id {
            record.letters[index].refusal = refusal
        }
        if refusal == .blocked {
            changeHome { $0.blocked = true }
        }
    }

    /// A yes for a conversation that is gone still counts for the others.
    private func settle(_ choice: MidgarBoardRecord.Choice, with error: MidgarHTTPError) {
        guard record.choice == choice else {
            return
        }
        if error.serverCode == "no_helper" {
            note(.unavailable)
        } else if choice.thread != nil, Self.refusal(for: error) == .gone {
            record.choice?.thread = nil
            return
        }
        record.choice = nil
    }

    static func refusal(for error: MidgarHTTPError) -> MidgarBoardRefusal {
        switch (error, error.serverCode) {
        case (.notFound, _), (.server(status: 410, code: _, message: _), _):
            return .gone
        case (_, "blocked"):
            return .blocked
        case (_, "conversation_full"):
            return .full
        case (.tokenUnavailable, _):
            return .nameless
        default:
            return .unacceptable
        }
    }

    /// Seconds until the service's next day begins, which is at midnight UTC.
    static func untilTomorrow(from date: Date) -> TimeInterval {
        86_400 - date.timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400)
    }

    private static func contentType(of data: Data) -> String {
        data.first == 0x89 ? "image/png" : "image/jpeg"
    }

    /// Lets the device's own model give a report a title Marcus can read, where no other model may.
    private func readOnDevice(_ letter: MidgarBoardLetter) {
        guard configuration.audience == .everyone, helper != .on, !letter.text.isEmpty else {
            return
        }
        Task { [surroundings, service] in
            guard let facts = await surroundings.read(letter.text) else {
                return
            }
            try? await service.facts(facts, thread: letter.thread)
        }
    }

    func letter(_ id: UUID) -> MidgarBoardLetter? {
        record.letters.first { $0.id == id }
    }

    private func update(_ id: UUID, _ change: (inout MidgarBoardLetter) -> Void) {
        guard let index = record.letters.firstIndex(where: { $0.id == id }) else {
            return
        }
        change(&record.letters[index])
    }
}
