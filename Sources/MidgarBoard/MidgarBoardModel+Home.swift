import Foundation
import MidgarCore

/// An answer the person has not seen, for a banner outside the board.
public struct MidgarBoardNews: Sendable, Hashable {
    public enum Kind: Sendable, Hashable {
        case marcus
        case helper
        case fixed(MidgarBoardFix)
        case known
        case stuck
        case declined
    }

    public let conversation: UUID
    public let kind: Kind
    /// What was written, when it was words.
    public let text: String
    /// How the person's report began, to say which one it is about.
    public let opening: String
}

extension MidgarBoardModel {
    /// The shortest time between two looks for answers while the person does something else.
    static let restBetweenLooks: TimeInterval = 15 * 60
    /// How long an unfinished conversation is worth a look, and a finished one.
    static let hope: TimeInterval = 180 * 86_400
    static let lateHope: TimeInterval = 14 * 86_400
    /// How long the App Store's answer counts.
    static let listingAge: TimeInterval = 3_600

    /// What the first screen shows, as far as the service told.
    public var home: MidgarBoardHome {
        record.home ?? MidgarBoardHome()
    }

    /// Whether the board is closed to this person.
    public var isBlocked: Bool {
        home.blocked
    }

    /// Whether the helper may read what the person writes, with their latest answer.
    public var helper: MidgarBoardHelper {
        record.choice.map { $0.on ? .on : .off } ?? home.helper
    }

    /// The person's conversations, the latest first, with the words that are still on their way.
    public var conversations: [MidgarBoardSummary] {
        let arrived = home.threads.filter { !record.deletions.contains($0.id) }
        let elsewhere = Dictionary(grouping: record.letters.filter { letter in !arrived.contains { $0.id == letter.thread } }, by: \.thread)
        let begun = elsewhere.values.compactMap { letters -> MidgarBoardSummary? in
            guard let first = letters.first, let last = letters.last else {
                return nil
            }
            return MidgarBoardSummary(id: first.thread, opening: first.text, last: Self.last(of: last), createdAt: first.writtenAt, updatedAt: last.writtenAt)
        }
        return (arrived.map(withWaitingWords) + begun).sorted { $0.updatedAt > $1.updatedAt }
    }

    /// How many conversations have something the person has not seen.
    public var unread: Int {
        home.threads.filter { $0.unread > 0 && $0.id != followed && !record.deletions.contains($0.id) }.count
    }

    /// Asks the service for everything the first screen shows. Asking twice at a time is asking once.
    public func refresh() async {
        await ready()
        let refresh = refreshing ?? Task { await fetchHome() }
        refreshing = refresh
        await refresh.value
    }

    private func fetchHome() async {
        let asked = surroundings.now()
        do {
            let answer = try await service.home(language: spokenLanguage)
            guard !Task.isCancelled else {
                return
            }
            take(answer, asked: asked)
            homeTrouble = nil
            record.refreshedAt = asked
            persist()
        } catch {
            guard !Task.isCancelled else {
                return
            }
            homeTrouble = trouble(for: error) ?? .unreachable
        }
        refreshing = nil
        changed()
        await lookAtStore()
    }

    /// Call it when the app comes to the foreground. It sends what waits, and asks for answers only when one can be expected and the last look was a while ago, so most people's launches cost the board nothing.
    public func wake() async {
        isActive = true
        await ready()
        deliver()
        if followed != nil {
            brokenLines = 0
            follow(after: 0)
        } else if expectsNews, mayLook {
            await refresh()
        }
    }

    /// Call it when the app leaves the screen.
    public func rest() {
        isActive = false
        following?.cancel()
        hangUp()
        persist()
    }

    /// The language to list the known bugs in, which a Kids app keeps to itself.
    private var spokenLanguage: String? {
        configuration.audience == .everyone ? surroundings.language : nil
    }

    func changeHome(_ change: (inout MidgarBoardHome) -> Void) {
        var home = home
        change(&home)
        record.home = home
    }

    private var mayLook: Bool {
        guard let last = record.refreshedAt else {
            return true
        }
        let elapsed = surroundings.now().timeIntervalSince(last)
        return elapsed < 0 || elapsed >= Self.restBetweenLooks
    }

    private var expectsNews: Bool {
        let now = surroundings.now()
        return home.threads.contains { summary in
            let finished: Set<MidgarBoardStatus> = [.fixed, .declined, .solved]
            return now.timeIntervalSince(summary.updatedAt) < (finished.contains(summary.status) ? Self.lateHope : Self.hope)
        }
    }

    /// Asks the App Store what it offers when a fix may be there already, at most once an hour.
    func lookAtStore() async {
        let fixes = home.threads.compactMap(\.fixedVersion) + home.known.compactMap(\.fixedVersion)
        let isWaiting = fixes.contains { fix in
            guard let version = surroundings.version, MidgarCrashReplies.isVersion(fix), MidgarCrashReplies.isVersion(version) else {
                return false
            }
            return MidgarCrashReplies.compare(version, fix) == .orderedAscending
        }
        let now = surroundings.now()
        guard isWaiting, listedAt.map({ abs(now.timeIntervalSince($0)) >= Self.listingAge }) ?? true else {
            return
        }
        listedAt = now
        if let found = await surroundings.listing() {
            listing = found
            changed()
        }
    }

    /// Whether the person has the fix of a conversation or a known bug, or where it is.
    public func fix(in version: String?) -> MidgarBoardFix {
        MidgarBoardFix(fixedVersion: version, running: surroundings.version, listing: listing)
    }

    /// Says that the person has a known bug too, or takes that back. False when it did not arrive.
    public func setMeToo(_ on: Bool, bug: Int) async -> Bool {
        let had = home.known.first { $0.id == bug }?.mine ?? false
        changeHome { $0.known = $0.known.map { $0.id == bug ? $0.counting(on) : $0 } }
        changed()
        do {
            let known = try await service.setMeToo(on, bug: bug, language: spokenLanguage)
            changeHome { $0.known = known }
            persist()
            changed()
            return true
        } catch {
            changeHome { $0.known = $0.known.map { $0.id == bug ? $0.counting(had) : $0 } }
            changed()
            return false
        }
    }

    /// The newest answer nobody told the person about yet. Nil for a Kids app, which never speaks up by itself, and while a conversation is on screen.
    public var news: MidgarBoardNews? {
        guard isLoaded, configuration.audience == .everyone, followed == nil, let newest = untold.first(where: { kind(of: $0) != nil }), let kind = kind(of: newest) else {
            return nil
        }
        return MidgarBoardNews(conversation: newest.id, kind: kind, text: newest.last?.text ?? "", opening: newest.opening)
    }

    /// Notes that the person was told about ``news``. The other answers count as told with it: one banner is enough, and the board marks them all.
    public func newsWasTold() {
        for summary in untold {
            record.announced[MidgarBoardRecord.key(summary.id)] = summary.last?.at
        }
        persist()
    }

    private var untold: [MidgarBoardSummary] {
        conversations.filter { summary in
            summary.unread > 0 && (summary.last?.at ?? .distantPast) > (record.announced[MidgarBoardRecord.key(summary.id)] ?? .distantPast)
        }
    }

    private func kind(of summary: MidgarBoardSummary) -> MidgarBoardNews.Kind? {
        switch (summary.last?.author, summary.last?.event) {
        case (.marcus, _): return .marcus
        case (.helper, _): return .helper
        case (.board, .fixed): return .fixed(fix(in: summary.fixedVersion))
        case (.board, .known): return .known
        case (.board, .stuck): return .stuck
        case (.board, .declined): return .declined
        default: return nil
        }
    }

    /// Takes in the first screen as the service saw it when it was asked. What happened here since then stays.
    private func take(_ answer: MidgarBoardHome, asked: Date) {
        let before = home.threads
        let deleted = Set(record.deletions)
        var threads = answer.threads.filter { !deleted.contains($0.id) }.map { summary in
            var current = before.first { $0.id == summary.id && $0.updatedAt > summary.updatedAt } ?? summary
            if current.unread > 0, let seen = record.seen[MidgarBoardRecord.key(summary.id)], (current.last?.at ?? .distantPast) <= seen {
                current.unread = 0
                if (toldSeenAt[summary.id] ?? .distantPast) < asked {
                    tellSeen(summary.id)
                }
            }
            return current
        }
        let listed = Set(threads.map(\.id))
        threads += before.filter { summary in !listed.contains(summary.id) && (bornAt[summary.id].map { $0 >= asked } ?? false) }
        let helper = helperNotedAt.map { $0 >= asked } == true ? home.helper : answer.helper
        record.home = MidgarBoardHome(threads: threads, known: answer.known, helper: helper, blocked: answer.blocked)
        let kept = Set(threads.map(\.id)).union(record.letters.map(\.thread))
        record.threads.removeAll { !kept.contains($0.id) }
        for index in record.threads.indices {
            if let summary = threads.first(where: { $0.id == record.threads[index].id }), summary.updatedAt == record.threads[index].summary.updatedAt {
                record.threads[index].summary = summary
            }
        }
    }

    private func withWaitingWords(_ summary: MidgarBoardSummary) -> MidgarBoardSummary {
        guard let letter = record.letters.last(where: { $0.thread == summary.id && !$0.isPosted }), letter.writtenAt > summary.updatedAt else {
            return summary
        }
        var current = summary
        current.last = Self.last(of: letter)
        current.updatedAt = letter.writtenAt
        return current
    }

    private static func last(of letter: MidgarBoardLetter) -> MidgarBoardSummary.Last {
        MidgarBoardSummary.Last(author: .person, text: letter.text, at: letter.writtenAt)
    }
}

extension MidgarBoardKnownBug {
    /// The bug with this person among those who have it, or no longer.
    func counting(_ on: Bool) -> MidgarBoardKnownBug {
        guard mine != on else {
            return self
        }
        var changed = self
        changed.mine = on
        changed.people = max(0, people + (on ? 1 : -1))
        return changed
    }
}
