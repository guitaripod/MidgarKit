import Foundation
import MidgarCore

extension MidgarBoardModel {
    /// How long a screen waits before it asks again for a conversation it could not read.
    static let readingPause: TimeInterval = 20
    /// When to look for an answer that was being written as the person left.
    static let glances: [Duration] = [.seconds(15), .seconds(40)]

    /// A conversation as it stands, or nil once it is gone.
    public func conversation(_ id: UUID) -> MidgarBoardConversation? {
        let thread = thread(id)
        let letters = record.letters.filter { $0.thread == id }
        let isListed = home.threads.contains { $0.id == id }
        guard !record.deletions.contains(id), thread != nil || !letters.isEmpty || isListed else {
            return nil
        }
        return MidgarBoardComposition(
            id: id,
            thread: thread,
            isListed: isListed,
            letters: letters,
            helper: helper,
            awaitsHelper: record.choice == MidgarBoardRecord.Choice(on: true, thread: id),
            translations: translations[id] ?? [:],
            firstUnseen: firstUnseen[id],
            isMarcusTyping: marcusTypes == id,
            sending: sending,
            trouble: trouble,
            running: surroundings.version,
            listing: listing
        ).conversation
    }

    /// What keeps a conversation from being read, while nothing of it is here.
    public func readingTrouble(of id: UUID) -> MidgarBoardTrouble? {
        readingTrouble[id]
    }

    /// What keeps the person's latest words in a conversation from being with Marcus, or nil once they are. A refused message counts until a later one arrived.
    public func holdup(of id: UUID) -> MidgarBoardDelivery? {
        guard let letter = record.letters.last(where: { $0.thread == id && !$0.isPosted && !$0.isOvertaken }) else {
            return nil
        }
        let row = conversation(id)?.rows.last { $0.id == .written(letter.id) }
        return if case .bubble(let bubble) = row?.content { bubble.delivery } else { nil }
    }

    /// Whether the conversation takes this many more pictures.
    public func hasRoom(for pictures: Int, in conversation: UUID?) -> Bool {
        guard let conversation else {
            return pictures <= Self.maximumPictures
        }
        let there = (thread(conversation)?.messages ?? []).filter { $0.author == .person }.reduce(0) { $0 + $1.pictures.count }
        let waiting = record.letters.filter { $0.thread == conversation && !$0.isPosted }.reduce(0) { $0 + $1.pictures.count }
        return pictures <= Self.maximumPictures && there + waiting + pictures <= Self.maximumPicturesOfConversation
    }

    /// Keeps a conversation up to date while it is on screen, and counts what arrives as seen.
    public func follow(_ id: UUID) {
        guard followed != id else {
            return
        }
        followed = id
        glancing?.cancel()
        hangUp()
        brokenLines = 0
        firstUnseen[id] = nil
        follow(after: 0)
        Task {
            await lookAtStore()
        }
    }

    /// Ends ``follow(_:)`` when the conversation leaves the screen.
    public func unfollow(_ id: UUID) {
        guard followed == id else {
            return
        }
        followed = nil
        following?.cancel()
        hangUp()
        firstUnseen[id] = nil
        expectAnswer(in: id)
    }

    /// Reads the followed conversation now or in a while, and again for as long as the service expects something new. Once a line is open the conversation comes over that by itself.
    func follow(after delay: TimeInterval) {
        following?.cancel()
        following = Task { [weak self, sleep = surroundings.sleep] in
            var pause: TimeInterval? = delay
            while let wait = pause {
                if wait > 0, (try? await sleep(.seconds(wait))) == nil {
                    return
                }
                guard !Task.isCancelled else {
                    return
                }
                pause = await self?.readFollowed()
            }
        }
    }

    /// Reads what is new in the followed conversation, opens a line to it and returns when to ask again, if ever. Whatever this device has of it counts, also from an earlier run, so only the first reading ever brings all of it.
    private func readFollowed() async -> TimeInterval? {
        await ready()
        guard let id = followed, isActive, letter(id)?.isPosted != false else {
            return nil
        }
        do {
            let answer = try await service.thread(id, since: thread(id)?.knownTo ?? 0)
            guard !Task.isCancelled else {
                return nil
            }
            take(answer)
            guard followed == id else {
                return nil
            }
            listen(to: id)
            return line == nil && answer.pollAfter > 0 ? answer.pollAfter : nil
        } catch {
            return failedToRead(id, with: error)
        }
    }

    /// Takes in what was read of a conversation, or came over its line.
    func take(_ answer: MidgarBoardThread) {
        let id = answer.id
        readingTrouble[id] = nil
        if marcusTypes == id, answer.messages.contains(where: { $0.author == .marcus }) {
            marcusTypes = nil
        }
        merge(answer, isReading: true)
        persist()
        translate(id)
        if followed == id {
            see(id)
        }
    }

    private func failedToRead(_ id: UUID, with error: MidgarHTTPError) -> TimeInterval? {
        guard !Task.isCancelled, error != .cancelled else {
            return nil
        }
        guard Self.refusal(for: error) != .gone else {
            lose(id)
            return nil
        }
        readingTrouble[id] = trouble(for: error) ?? .unreachable
        changed()
        return followed == id ? Self.readingPause : nil
    }

    /// Notes how far the person read.
    private func see(_ id: UUID) {
        guard let thread = thread(id), let last = thread.messages.last else {
            return
        }
        let key = MidgarBoardRecord.key(id)
        record.seen[key] = max(last.at, record.seen[key] ?? .distantPast)
        guard thread.summary.unread > 0 else {
            return
        }
        if firstUnseen[id] == nil {
            firstUnseen[id] = thread.messages.filter { $0.author != .person && !$0.isWithdrawn }.suffix(thread.summary.unread).first?.seq
        }
        change(id) { $0.unread = 0 }
        persist()
        changed()
        tellSeen(id)
    }

    /// Tells the service how far the person read. When that does not arrive, the next answer that still counts something as new is the occasion to say it again.
    func tellSeen(_ id: UUID) {
        guard let last = thread(id)?.messages.last else {
            return
        }
        toldSeenAt[id] = surroundings.now()
        Task { [service] in
            try? await service.seen(id, upTo: last.seq)
        }
    }

    /// Goes on watching for an answer: on screen as often as the service says, or at once when it could not know yet, and with a few glances once the person left while one was being written.
    func expectAnswer(in id: UUID, atOnce: Bool = false) {
        guard followed != id else {
            guard line == nil || atOnce else {
                return
            }
            let pause = atOnce ? 0 : thread(id)?.pollAfter ?? 0
            if atOnce || pause > 0 {
                follow(after: pause)
            }
            return
        }
        guard followed == nil, helper == .on, thread(id)?.isWriting == true else {
            return
        }
        glancing?.cancel()
        glancing = Task { [weak self, sleep = surroundings.sleep] in
            for wait in Self.glances {
                guard (try? await sleep(wait)) != nil, !Task.isCancelled else {
                    return
                }
                await self?.refresh()
                guard self?.home.threads.first(where: { $0.id == id })?.unread == 0 else {
                    return
                }
            }
        }
    }

    /// Says whether it is gone. False when that did not arrive.
    public func settle(_ id: UUID, _ outcome: MidgarBoardOutcome) async -> Bool {
        do {
            let answer = try await service.settle(id, outcome, version: surroundings.version)
            guard conversation(id) != nil else {
                return true
            }
            merge(answer)
            persist()
            changed()
            expectAnswer(in: id)
            return true
        } catch {
            if Self.refusal(for: error) == .gone {
                lose(id)
            }
            return false
        }
    }

    /// Remembers whether the helper may read what the person writes. It counts at once and reaches the service before anything it is about.
    public func setHelper(_ on: Bool, in conversation: UUID? = nil) {
        record.choice = MidgarBoardRecord.Choice(on: on, thread: conversation)
        persist()
        changed()
        deliver()
    }

    /// Deletes a conversation here at once, and on the board as soon as it can be reached.
    public func delete(_ id: UUID) {
        forget(id)
        record.deletions.append(id)
        persist()
        deliver()
    }

    /// Drops everything this device has of a conversation, with what was never sent.
    func forget(_ id: UUID) {
        let pictures = record.letters.filter { $0.thread == id }.flatMap(\.pictures)
        record.letters.removeAll { $0.thread == id }
        Task { [store] in
            await store.forget(pictures.map(\.id))
        }
        lose(id)
    }

    /// Drops what the board had of a conversation that was deleted elsewhere. Words that never arrived stay, so the person can still send them. What was only begun goes, once there is no conversation left to go on with.
    private func lose(_ id: UUID) {
        var pictures = (thread(id)?.messages ?? []).flatMap(\.pictures).map(\.id)
        if !record.letters.contains(where: { $0.thread == id }) {
            pictures += draft(in: id).pictures.map(\.id)
            record.drafts[MidgarBoardRecord.key(id)] = nil
        }
        let waiting = record.picturesInUse
        record.threads.removeAll { $0.id == id }
        changeHome { $0.threads.removeAll { $0.id == id } }
        readingTrouble[id] = nil
        persist()
        changed()
        Task { [store] in
            await store.forget(pictures.filter { !waiting.contains($0) })
        }
    }

    /// The bytes of a picture, from this device or else from the board.
    public func picture(_ id: UUID, in conversation: UUID) async -> Data? {
        if let data = await store.data(id) {
            return data
        }
        if let fetch = fetching[id] {
            return await fetch.value
        }
        let fetch = Task { [service, store] () -> Data? in
            guard let data = try? await service.picture(id, thread: conversation), !Task.isCancelled else {
                return nil
            }
            await store.keep(data, for: id)
            return data
        }
        fetching[id] = fetch
        defer { fetching[id] = nil }
        return await fetch.value
    }

    /// Puts what Marcus wrote into the person's language where the service did not. This happens on the device, and only for a language it already has.
    private func translate(_ id: UUID) {
        guard configuration.audience == .everyone, let language = surroundings.language, !translating.contains(id) else {
            return
        }
        let foreign = (thread(id)?.messages ?? []).filter { $0.author == .marcus && $0.translation == nil && translations[id]?[$0.seq] == nil && !$0.text.isEmpty && !$0.isWithdrawn }
        guard !foreign.isEmpty else {
            return
        }
        translating.insert(id)
        Task { [weak self, translate = surroundings.translate] in
            for message in foreign {
                let text = await translate(message.text, language)
                self?.translations[id, default: [:]][message.seq] = text ?? ""
            }
            self?.translating.remove(id)
            self?.changed()
        }
    }

    func thread(_ id: UUID) -> MidgarBoardThread? {
        record.threads.first { $0.id == id }
    }

    /// Changes a conversation's summary wherever it is kept.
    func change(_ id: UUID, _ change: (inout MidgarBoardSummary) -> Void) {
        if let index = record.threads.firstIndex(where: { $0.id == id }) {
            change(&record.threads[index].summary)
        }
        changeHome { home in
            if let index = home.threads.firstIndex(where: { $0.id == id }) {
                change(&home.threads[index])
            }
        }
    }

    func markStored(_ picture: UUID, in id: UUID) {
        guard let index = record.threads.firstIndex(where: { $0.id == id }) else {
            return
        }
        record.threads[index].messages = record.threads[index].messages.map { $0.storing(picture) }
    }

    /// Takes in what the service says about a conversation. Two answers may arrive in the wrong order: the older one adds the messages this device lacks and changes nothing else.
    /// - Parameter isReading: Whether it holds everything that changed since the last reading, rather than the newest messages.
    func merge(_ answer: MidgarBoardThread, isReading: Bool = false) {
        guard !record.deletions.contains(answer.id) else {
            return
        }
        var merged = answer
        merged.knownTo = isReading ? answer.rev : 0
        if let known = thread(answer.id) {
            let isOlder = answer.rev > 0 && known.rev > 0 ? answer.rev < known.rev : answer.summary.updatedAt < known.summary.updatedAt
            merged = isOlder ? known : answer
            merged.knownTo = isReading ? max(known.knownTo, answer.rev) : known.knownTo
            merged.messages = Self.union(isOlder ? answer.messages : known.messages, isOlder ? known.messages : answer.messages)
            if !isOlder, answer.context == MidgarBoardContext() {
                merged.context = known.context
            }
            forgetOldTranslations(in: merged, before: known)
        }
        if home.threads.contains(where: { $0.id == answer.id }) {
            change(answer.id) { $0 = merged.summary }
        } else {
            bornAt[answer.id] = surroundings.now()
            changeHome { $0.threads.insert(merged.summary, at: 0) }
        }
        record.threads.removeAll { $0.id == answer.id }
        record.threads.insert(merged, at: 0)
        note(answer.helper)
        changed()
    }

    /// Drops what this device translated of an answer whose words Marcus has changed since.
    private func forgetOldTranslations(in thread: MidgarBoardThread, before known: MidgarBoardThread) {
        guard translations[thread.id] != nil else {
            return
        }
        let words = Dictionary(known.messages.map { ($0.seq, $0.text) }) { _, new in new }
        for message in thread.messages where words[message.seq].map({ $0 != message.text }) ?? false {
            translations[thread.id]?[message.seq] = nil
        }
    }

    /// Two runs of messages as one, in order; where both have a message, the newer run's counts.
    private static func union(_ older: [MidgarBoardMessage], _ newer: [MidgarBoardMessage]) -> [MidgarBoardMessage] {
        Dictionary(older.map { ($0.seq, $0) } + newer.map { ($0.seq, $0) }) { _, new in new }.values.sorted { $0.seq < $1.seq }
    }

    /// Remembers what the service says about the helper, and when, for an answer that left before it.
    func note(_ helper: MidgarBoardHelper) {
        changeHome { $0.helper = helper }
        helperNotedAt = surroundings.now()
    }
}

extension MidgarBoardMessage {
    /// The message with one of its pictures marked as arrived.
    func storing(_ picture: UUID) -> MidgarBoardMessage {
        guard pictures.contains(where: { $0.id == picture }) else {
            return self
        }
        var message = self
        message.pictures = pictures.map { $0.id == picture ? MidgarBoardPicture(id: $0.id, width: $0.width, height: $0.height, stored: true) : $0 }
        return message
    }
}
