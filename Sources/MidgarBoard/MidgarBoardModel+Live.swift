import Foundation
import MidgarCore

/// An open conversation keeps a line to the board, over which answers, reactions and Marcus's typing arrive as they happen. Without one everything still works, only slower: the screen then asks at the pace the service names.
extension MidgarBoardModel {
    /// How long a broken line rests before the conversation is read again and the next one is tried, the last pause for all that follow.
    static let linePauses: [TimeInterval] = [2, 5, 15, 60]
    /// How often the person's typing is passed on, and how long Marcus's counts after the last word of it.
    static let typingPause: TimeInterval = 3
    static let typingShown: Duration = .seconds(6)

    /// Opens a line to the conversation on screen, unless there is one.
    func listen(to id: UUID) {
        guard listening == nil, followed == id, isActive else {
            return
        }
        listening = Task { [weak self, service] in
            guard let known = self?.thread(id)?.knownTo, let line = await service.listen(to: id, since: known) else {
                self?.lineClosed(of: id, isBroken: false)
                return
            }
            self?.line = line
            for await signal in line.signals {
                guard !Task.isCancelled else {
                    return
                }
                self?.hear(signal, in: id)
            }
            self?.lineClosed(of: id, isBroken: true)
        }
    }

    /// Ends the line when the conversation leaves the screen or the app does.
    func hangUp() {
        listening?.cancel()
        marcusRests?.cancel()
        (listening, line, marcusTypes, typedAt) = (nil, nil, nil, nil)
    }

    private func hear(_ signal: MidgarBoardSignal, in id: UUID) {
        guard followed == id else {
            return
        }
        switch signal {
        case .thread(let thread):
            brokenLines = 0
            following?.cancel()
            take(thread)
        case .typing:
            marcusIsTyping(in: id)
        case .gone:
            follow(after: 0)
        }
    }

    /// Notes that the line is gone. One that broke is tried again after a pause; where there never was one, the pace the service named goes on.
    private func lineClosed(of id: UUID, isBroken: Bool) {
        guard !Task.isCancelled else {
            return
        }
        (listening, line, marcusTypes) = (nil, nil, nil)
        guard isBroken, followed == id, isActive else {
            return
        }
        let pause = Self.linePauses[min(brokenLines, Self.linePauses.count - 1)]
        brokenLines += 1
        changed()
        follow(after: pause)
    }

    private func marcusIsTyping(in id: UUID) {
        marcusTypes = id
        changed()
        marcusRests?.cancel()
        marcusRests = Task { [weak self, sleep = surroundings.sleep] in
            guard (try? await sleep(Self.typingShown)) != nil else {
                return
            }
            self?.marcusTypes = nil
            self?.changed()
        }
    }

    /// Passes on that the person is typing, while the conversation is on screen and never for a Kids app.
    func tellTyping(in id: UUID) {
        let now = surroundings.now()
        guard configuration.audience == .everyone, followed == id, let line, typedAt.map({ now.timeIntervalSince($0) >= Self.typingPause }) ?? true else {
            return
        }
        typedAt = now
        line.type()
    }

    /// Puts a reaction on an answer, or takes it off with nil. It shows at once and goes back when it did not arrive.
    public func react(_ reaction: MidgarBoardReaction?, to seq: Int, in id: UUID) {
        guard configuration.audience == .everyone, let before = message(seq, in: id), before.mine != reaction, before.author == .marcus || before.author == .helper else {
            return
        }
        set(reaction, on: seq, in: id)
        Task { [weak self, service] in
            do {
                let answer = try await service.react(reaction, to: seq, in: id)
                self?.merge(answer)
                self?.persist()
            } catch {
                guard self?.message(seq, in: id)?.mine == reaction else {
                    return
                }
                self?.set(before.mine, on: seq, in: id)
                MidgarBoardLog.info("a reaction did not arrive")
            }
        }
    }

    private func message(_ seq: Int, in id: UUID) -> MidgarBoardMessage? {
        thread(id)?.messages.first { $0.seq == seq }
    }

    private func set(_ reaction: MidgarBoardReaction?, on seq: Int, in id: UUID) {
        guard let index = record.threads.firstIndex(where: { $0.id == id }), let place = record.threads[index].messages.firstIndex(where: { $0.seq == seq }) else {
            return
        }
        record.threads[index].messages[place].mine = reaction
        changed()
    }
}
