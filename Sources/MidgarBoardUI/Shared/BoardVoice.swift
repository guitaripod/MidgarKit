import Foundation
import MidgarBoard
import MidgarCore

/// What the screens say about everything the board knows, decided once for every platform.
enum BoardVoice {
    static func wayIn(_ wording: MidgarBoardConfiguration.Wording) -> String {
        switch wording {
        case .bug: BoardStrings.reportBug
        case .problem: BoardStrings.reportProblem
        }
    }

    static func symbol(_ wording: MidgarBoardConfiguration.Wording) -> String {
        switch wording {
        case .bug: "ladybug.fill"
        case .problem: "exclamationmark.bubble.fill"
        }
    }

    /// The symbol without its filling, as it stands in a list of settings.
    static func outline(_ wording: MidgarBoardConfiguration.Wording) -> String {
        switch wording {
        case .bug: "ladybug"
        case .problem: "exclamationmark.bubble"
        }
    }

    static func title(_ wording: MidgarBoardConfiguration.Wording) -> String {
        switch wording {
        case .bug: BoardStrings.whatIsBuggingYou
        case .problem: BoardStrings.whatWentWrong
        }
    }

    static func intro(_ audience: MidgarBoardConfiguration.Audience, app: String) -> String {
        switch audience {
        case .everyone: BoardStrings.intro(app)
        case .grownUps: BoardStrings.introForGrownUps(app)
        }
    }

    static func comesAlong(_ audience: MidgarBoardConfiguration.Audience) -> String {
        switch audience {
        case .everyone: BoardStrings.comesAlong
        case .grownUps: BoardStrings.comesAlongForGrownUps
        }
    }

    static var nameUnderIcon: String {
        let info = Bundle.main.localizedInfoDictionary ?? [:]
        let plain = Bundle.main.infoDictionary ?? [:]
        let names = [info["CFBundleDisplayName"], plain["CFBundleDisplayName"], info["CFBundleName"], plain["CFBundleName"]]
        return names.lazy.compactMap { $0 as? String }.first { !$0.isEmpty } ?? ProcessInfo.processInfo.processName
    }
}

extension MidgarBoardConfiguration {
    /// The app's name as the person knows it.
    var appName: String {
        name ?? BoardVoice.nameUnderIcon
    }
}

// MARK: - Beginnings

extension BoardVoice {
    static func title(_ starter: MidgarBoardStarter) -> String {
        switch starter {
        case .crash: BoardStrings.itCrashed
        case .looks: BoardStrings.itLooksWrong
        case .slow: BoardStrings.itIsSlow
        case .missing: BoardStrings.somethingIsMissing
        case .idea: BoardStrings.anIdea
        case .unknown: ""
        }
    }

    static func symbol(_ starter: MidgarBoardStarter) -> String {
        switch starter {
        case .crash: "bolt.fill"
        case .looks: "eye.fill"
        case .slow: "tortoise.fill"
        case .missing: "puzzlepiece.fill"
        case .idea: "lightbulb.fill"
        case .unknown: "questionmark"
        }
    }

    /// What the empty text field asks for a new report. It asks about "this picture" only beside a single one.
    /// - Parameter takesPictures: Whether a picture can be added here, so that asking for one makes sense.
    static func prompt(_ starter: MidgarBoardStarter?, pictures: Int, takesPictures: Bool = true) -> String {
        switch starter {
        case .crash: BoardStrings.whatWereYouDoing
        case .looks where pictures == 0 && takesPictures: BoardStrings.whatLooksWrong
        case .slow: BoardStrings.whatTakesTooLong
        case .missing: BoardStrings.whatIsMissing
        case .idea: BoardStrings.whatWouldYouChange
        default: pictures == 1 ? BoardStrings.whatIsWrongInThePicture : BoardStrings.whatHappened
        }
    }

    /// What the empty text field of a conversation asks: for an answer only when the last message asks something.
    static func prompt(in conversation: MidgarBoardConversation) -> String {
        switch conversation.status {
        case .fixed, .solved, .declined: return BoardStrings.anythingElse
        case .stuck: return BoardStrings.yourAnswer
        default: break
        }
        let last = conversation.rows.lazy.reversed().compactMap { row -> MidgarBoardBubble? in
            if case .bubble(let bubble) = row.content { bubble } else { nil }
        }.first
        guard let last, last.author != .person, last.text.contains(where: "?？؟".contains) else { return BoardStrings.writeMore }
        return BoardStrings.yourAnswer
    }
}

// MARK: - Messages

extension BoardVoice {
    static func name(_ author: MidgarBoardAuthor) -> String {
        switch author {
        case .person: BoardStrings.you
        case .helper: BoardStrings.helperName
        case .marcus, .board, .unknown: BoardStrings.marcus
        }
    }

    static func text(_ notice: MidgarBoardNotice) -> String {
        switch notice {
        case .received: BoardStrings.received
        case .working: BoardStrings.working
        case .fixed(.here(let version)): version.map(BoardStrings.fixedHere) ?? BoardStrings.fixed
        case .fixed(.onTheStore(let version, _)): BoardStrings.fixedOnTheStore(version)
        case .fixed(.coming(let version)): BoardStrings.fixedSoon(version)
        case .known: BoardStrings.known
        case .stuck: BoardStrings.stuck
        case .declined: BoardStrings.declined
        case .solved: BoardStrings.solved
        case .reopened(let version): version.map(BoardStrings.reopenedIn) ?? BoardStrings.reopened
        case .helperAway: BoardStrings.helperAway
        case .helperRest: BoardStrings.helperRest
        }
    }

    /// The symbol before a notice; the ladybug itself stands before the first one.
    static func symbol(_ notice: MidgarBoardNotice) -> String {
        switch notice {
        case .received: "ladybug.fill"
        case .working: "hammer.fill"
        case .fixed: "checkmark.seal.fill"
        case .known: "list.bullet.circle.fill"
        case .stuck: "questionmark.circle.fill"
        case .declined: "bubble.left.fill"
        case .solved: "checkmark.circle.fill"
        case .reopened: "arrow.uturn.backward.circle.fill"
        case .helperAway, .helperRest: "moon.zzz.fill"
        }
    }

    static func isGoodNews(_ notice: MidgarBoardNotice) -> Bool {
        switch notice {
        case .fixed, .solved: true
        default: false
        }
    }

    /// The App Store page of the version with the fix, when that is what the person needs next.
    static func update(_ notice: MidgarBoardNotice) -> URL? {
        if case .fixed(.onTheStore(_, let page)) = notice { page } else { nil }
    }

    static func text(_ delivery: MidgarBoardDelivery) -> String? {
        switch delivery {
        case .sent: nil
        case .sending: BoardStrings.sending
        case .waiting(.offline): BoardStrings.waitsForConnection
        case .waiting(.unreachable): BoardStrings.waitsForBoard
        case .waiting(.tomorrow): BoardStrings.waitsForTomorrow
        case .refused(.gone): BoardStrings.refusedGone
        case .refused(.blocked): BoardStrings.refusedBlocked
        case .refused(.unacceptable): BoardStrings.refusedUnacceptable
        case .refused(.nameless): BoardStrings.refusedNameless
        case .refused(.full): BoardStrings.refusedFull
        }
    }

    /// What holds a message up; nil while it is on its way and once it is there.
    static func holdup(_ delivery: MidgarBoardDelivery) -> String? {
        switch delivery {
        case .sent, .sending: nil
        case .waiting, .refused: text(delivery)
        }
    }

    /// The line under a message: what holds it up, or when it was sent and whether it is a translation.
    static func foot(_ bubble: MidgarBoardBubble, showingOriginal: Bool = false) -> String {
        if let fate = text(bubble.delivery) {
            return fate
        }
        let isTranslated = bubble.translation != nil && !showingOriginal
        return [hour(bubble.at), bubble.isEdited ? BoardStrings.edited : nil, isTranslated ? BoardStrings.translated : nil, bubble.isRead ? BoardStrings.readByMarcus : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// A message's words as they are read: those of an answer with its bold words, code and links, the person's own as they wrote them.
    static func markup(_ bubble: MidgarBoardBubble, showingOriginal: Bool = false, leadsOut: Bool) -> BoardMarkup {
        let text = showingOriginal ? bubble.text : bubble.translation ?? bubble.text
        return bubble.author == .person ? .plain(text, leadsOut: leadsOut) : .read(text, leadsOut: leadsOut)
    }

    /// What a message answers, in one line.
    static func text(_ quote: MidgarBoardQuote) -> String {
        let words = quote.author == .person ? quote.text : BoardMarkup.words(of: quote.text)
        return words.allSatisfy(\.isWhitespace) ? BoardStrings.picture(1, of: 1) : oneLine(words)
    }

    /// What to say at the top of the first screen while the board cannot be read.
    static func text(_ trouble: MidgarBoardTrouble) -> String {
        trouble == .offline ? BoardStrings.offlineHome : BoardStrings.unreachableHome
    }

    /// A message as VoiceOver reads it: who, what, when it was sent and what became of it.
    static func spoken(_ bubble: MidgarBoardBubble, showingOriginal: Bool = false, now: Date = Date()) -> String {
        let words = markup(bubble, showingOriginal: showingOriginal, leadsOut: false).words
        let said = words.isEmpty ? name(bubble.author) : BoardStrings.said(name(bubble.author), words)
        return sentences([
            said,
            bubble.quote.map { BoardStrings.answers(BoardStrings.said(name($0.author), text($0))) },
            bubble.mine.map { BoardStrings.youReacted($0.emoji) },
            bubble.his.map { BoardStrings.marcusReacted($0.emoji) },
            text(bubble.delivery) ?? time(bubble.at, now: now),
            bubble.isEdited ? BoardStrings.edited : nil,
            bubble.isRead ? BoardStrings.readByMarcus : nil
        ])
    }

    /// A picture of a message as VoiceOver names it. Where no words say who sent it, the first picture does.
    static func picture(_ number: Int, of bubble: MidgarBoardBubble) -> String {
        let picture = BoardStrings.picture(number, of: bubble.pictures.count)
        return number == 1 && bubble.text.isEmpty ? BoardStrings.said(name(bubble.author), picture) : picture
    }

    /// Joins what a screen reader says one after another. A part without an end of its own gets a full stop, so that the voice pauses there.
    static func sentences(_ parts: [String?]) -> String {
        let parts = parts.compactMap { $0 }.filter { !$0.isEmpty }
        let ended = parts.dropLast().map { part in part.last.map(ends.contains) == true ? part : part + "." }
        return (ended + parts.suffix(1)).joined(separator: " ")
    }

    private static let ends: Set<Character> = [".", "!", "?", "…", ":", "。", "！", "？", "؟", "۔"]
}

extension MidgarBoardBubble {
    /// Whether the board would not take the message, so the person has to do something about it.
    var isRefused: Bool {
        if case .refused = delivery { true } else { false }
    }
}

// MARK: - Lists

/// How a conversation or a known bug stands, in a word and a symbol.
struct BoardStanding: Equatable {
    enum Tone {
        case plain, good, attention
    }

    let text: String
    let symbol: String
    let tone: Tone
}

extension BoardVoice {
    /// Where a conversation stands. Words that never left the device come first, since they are what the person can do something about.
    static func standing(_ summary: MidgarBoardSummary, holdup: MidgarBoardDelivery?, fix: MidgarBoardFix) -> BoardStanding {
        switch holdup {
        case .refused: return BoardStanding(text: BoardStrings.statusNotSent, symbol: "exclamationmark.circle.fill", tone: .attention)
        case .sending, .waiting: return BoardStanding(text: BoardStrings.statusOnItsWay, symbol: "clock.fill", tone: .plain)
        case .sent, nil: break
        }
        switch summary.status {
        case .open, .unknown: return BoardStanding(text: BoardStrings.statusWithMarcus, symbol: "tray.full.fill", tone: .plain)
        case .working: return BoardStanding(text: BoardStrings.statusWorking, symbol: "hammer.fill", tone: .plain)
        case .fixed: return standing(fix)
        case .known: return BoardStanding(text: BoardStrings.statusKnown, symbol: "list.bullet.circle.fill", tone: .plain)
        case .stuck: return BoardStanding(text: BoardStrings.statusStuck, symbol: "questionmark.circle.fill", tone: .attention)
        case .declined: return BoardStanding(text: BoardStrings.statusRead, symbol: "bubble.left.fill", tone: .plain)
        case .solved: return BoardStanding(text: BoardStrings.statusSolved, symbol: "checkmark.circle.fill", tone: .good)
        }
    }

    /// What stands under the heading of the known bugs, where the person can say that they have one of them too.
    static func knownNote(_ audience: MidgarBoardConfiguration.Audience) -> String? {
        audience == .everyone ? BoardStrings.alreadyKnownNote : nil
    }

    static func standing(_ bug: MidgarBoardKnownBug, fix: MidgarBoardFix) -> BoardStanding {
        switch bug.status {
        case .working: BoardStanding(text: BoardStrings.working, symbol: "hammer.fill", tone: .plain)
        case .fixed: standing(fix)
        default: BoardStanding(text: BoardStrings.statusKnown, symbol: "list.bullet.circle.fill", tone: .plain)
        }
    }

    private static func standing(_ fix: MidgarBoardFix) -> BoardStanding {
        let text = switch fix {
        case .here(let version): version.map(BoardStrings.statusFixedIn) ?? BoardStrings.statusFixed
        case .onTheStore(let version, _): BoardStrings.statusFixedIn(version)
        case .coming(let version): BoardStrings.statusFixedSoon(version)
        }
        return BoardStanding(text: text, symbol: "checkmark.seal.fill", tone: .good)
    }

    /// The line under a conversation's first words: what was said last by anyone else, or where it stands.
    static func preview(_ summary: MidgarBoardSummary, standing: BoardStanding, holdup: MidgarBoardDelivery?) -> String {
        guard holdup == nil, let last = summary.last, !last.text.isEmpty, last.author == .marcus || last.author == .helper else {
            return standing.text
        }
        return BoardStrings.said(name(last.author), oneLine(BoardMarkup.words(of: last.text)))
    }

    /// A long text in parts of whole sentences, each short enough to be on screen at once.
    static func parts(of text: String, limit: Int = 420) -> [String] {
        guard text.count > limit else {
            return text.isEmpty ? [] : [text]
        }
        var parts = [""]
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .substringNotRequired]) { _, _, range, _ in
            for piece in pieces(of: text[range], limit: limit) {
                if parts[parts.count - 1].count + piece.count > limit {
                    parts.append("")
                }
                parts[parts.count - 1] += piece
            }
        }
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Cuts a sentence longer than the limit where a word ends, or inside a word that is longer still.
    private static func pieces(of sentence: Substring, limit: Int) -> [Substring] {
        var pieces: [Substring] = []
        var rest = sentence
        while rest.count > limit {
            let head = rest.prefix(limit)
            let cut = head.lastIndex(where: \.isWhitespace).map { rest.index(after: $0) } ?? head.endIndex
            pieces.append(rest[..<cut])
            rest = rest[cut...]
        }
        return pieces + [rest]
    }

    /// How a report began, in one line. One without words began with a picture.
    static func opening(_ text: String, limit: Int = 160) -> String {
        let words = oneLine(text, limit: limit)
        return words.isEmpty ? BoardStrings.picture(1, of: 1) : words
    }

    /// A text without its line breaks, for a list or a banner. A long one ends after a whole word, in a language that parts its words.
    static func oneLine(_ text: String, limit: Int = 160) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard words.count > limit else {
            return words
        }
        let start = words.prefix(limit + 1)
        let space = start.lastIndex(of: " ").flatMap { start.distance(from: start.startIndex, to: $0) > limit / 2 ? $0 : nil }
        let kept = space.map { start[..<$0] } ?? words.prefix(limit)
        return kept.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",;:"))) + "…"
    }
}

// MARK: - Time

extension BoardVoice {
    /// The time of a message, with the day once that is not today.
    static func time(_ date: Date, now: Date = Date()) -> String {
        Calendar.current.isDate(date, inSameDayAs: now) ? hour(date) : BoardDates.formatter(hasHour: true).string(from: date)
    }

    /// The hour of a message under a heading that already names the day.
    static func hour(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// The day over the first message of that day.
    static func day(_ date: Date, locale: Locale = .current) -> String {
        BoardDates.formatter(locale).string(from: date)
    }

    /// The time in a list: the hour today, otherwise the day.
    static func shortTime(_ date: Date, now: Date = Date()) -> String {
        Calendar.current.isDate(date, inSameDayAs: now) ? hour(date) : day(date)
    }
}

// MARK: - News

/// The words of a banner about an answer.
struct BoardHeadline: Equatable {
    let title: String
    let message: String
    let isGoodNews: Bool
}

extension BoardVoice {
    static func headline(_ news: MidgarBoardNews) -> BoardHeadline {
        let about = news.opening.allSatisfy(\.isWhitespace) ? opening(news.opening) : BoardStrings.youWrote(oneLine(news.opening, limit: 80))
        switch news.kind {
        case .marcus: return BoardHeadline(title: BoardStrings.marcusAnswered, message: oneLine(BoardMarkup.words(of: news.text), limit: 110), isGoodNews: false)
        case .helper: return BoardHeadline(title: BoardStrings.helperAnswered, message: oneLine(BoardMarkup.words(of: news.text), limit: 110), isGoodNews: false)
        case .fixed(.here): return BoardHeadline(title: BoardStrings.newsFixedHere, message: about, isGoodNews: true)
        case .fixed(.onTheStore(let version, _)): return BoardHeadline(title: BoardStrings.newsFixedOnTheStore(version), message: about, isGoodNews: true)
        case .fixed(.coming(let version)): return BoardHeadline(title: BoardStrings.newsFixedSoon(version), message: about, isGoodNews: true)
        case .known: return BoardHeadline(title: BoardStrings.newsKnown, message: about, isGoodNews: false)
        case .stuck: return BoardHeadline(title: BoardStrings.newsStuck, message: about, isGoodNews: false)
        case .declined: return BoardHeadline(title: BoardStrings.newsRead, message: about, isGoodNews: false)
        }
    }
}

// MARK: - What goes along

/// One fact that goes along with a report, as the person reads it.
struct BoardFact: Equatable, Identifiable {
    let name: String
    let value: String

    var id: String {
        name
    }
}

/// The report whose facts a person reads.
enum BoardFactsSubject: Hashable {
    /// The one they are writing, and how they came to the board.
    case draft(MidgarBoardDraft, through: MidgarBoardDoor)
    /// One they sent, with what went along with it.
    case sent(MidgarBoardContext)

    var title: String {
        switch self {
        case .draft: BoardStrings.whatGoesAlong
        case .sent: BoardStrings.whatWentAlong
        }
    }

    /// Whether the facts are still to be gathered.
    var isUnsent: Bool {
        if case .draft = self { true } else { false }
    }

    /// Everything that is in the report besides what the person wrote and attached.
    @MainActor
    func facts(in model: MidgarBoardModel) -> [BoardFact] {
        switch self {
        case .draft(let draft, let door): model.alongside(draft, through: door).map(BoardVoice.facts) ?? []
        case .sent(let context): BoardVoice.facts(context)
        }
    }
}

extension BoardVoice {
    /// Everything in a report's context, in words. A fact the device does not have is not listed.
    static func facts(_ context: MidgarBoardContext) -> [BoardFact] {
        let version = [context.version, context.build.map { "(\($0))" }].compactMap { $0 }.joined(separator: " ")
        let facts: [(String, String?)] = [
            (BoardStrings.factApp, version),
            (BoardStrings.factSource, context.channel.flatMap(source)),
            (BoardStrings.factSystem, context.system),
            (BoardStrings.factDevice, context.device),
            (BoardStrings.factLanguage, context.language.map { Locale.current.localizedString(forIdentifier: $0) ?? $0 }),
            (BoardStrings.factTextSize, context.textSize),
            (BoardStrings.factAccessibility, context.assists.map { $0.map(assist).formatted(.list(type: .and, width: .narrow)) }),
            (BoardStrings.factConnection, context.connection.map(connection)),
            (BoardStrings.factLowPower, context.lowPower == true ? BoardStrings.on : nil),
            (BoardStrings.factPlan, context.plan.map(plan)),
            (BoardStrings.factStarter, context.starter.map(title)),
            (BoardStrings.factDoor, context.from.flatMap(door)),
            (BoardStrings.factCrash, context.crash)
        ]
        return facts.compactMap { name, value in value.flatMap { $0.isEmpty ? nil : BoardFact(name: name, value: $0) } }
    }

    private static func source(_ channel: MidgarBoardChannel) -> String? {
        switch channel {
        case .appStore: "App Store"
        case .testFlight: "TestFlight"
        case .debug: BoardStrings.factDevelopment
        case .unknown: nil
        }
    }

    private static func door(_ door: MidgarBoardDoor) -> String? {
        switch door {
        case .settings: BoardStrings.doorSettings
        case .screenshot: BoardStrings.doorScreenshot
        case .crash: BoardStrings.doorCrash
        case .shortcut: BoardStrings.doorHomeScreen
        case .menu: BoardStrings.doorHelpMenu
        case .answer: BoardStrings.doorAnswer
        case .unknown: nil
        }
    }

    /// What was bought goes by the app's own names; only that it ended is said in words.
    private static func plan(_ name: String) -> String {
        name == "lapsed" ? BoardStrings.planEnded : name
    }

    private static func assist(_ name: String) -> String {
        switch name {
        case "voiceover": BoardStrings.assistVoiceOver
        case "switch-control": BoardStrings.assistSwitchControl
        case "reduce-motion": BoardStrings.assistReduceMotion
        case "reduce-transparency": BoardStrings.assistReduceTransparency
        case "increase-contrast": BoardStrings.assistIncreaseContrast
        case "bold-text": BoardStrings.assistBoldText
        case "invert-colors": BoardStrings.assistInvertColors
        default: name
        }
    }

    private static func connection(_ name: String) -> String {
        let suffix = "-low-data"
        guard !name.hasSuffix(suffix) else {
            return BoardStrings.lowData(connection(String(name.dropLast(suffix.count))))
        }
        switch name {
        case "wifi": return BoardStrings.connectionWiFi
        case "cellular": return BoardStrings.connectionCellular
        case "wired": return BoardStrings.connectionCable
        case "offline": return BoardStrings.connectionNone
        default: return BoardStrings.connectionOther
        }
    }

    /// Where a report is kept and who reads it.
    static func whereItGoes(_ audience: MidgarBoardConfiguration.Audience, helperReads: Bool) -> String {
        switch audience {
        case .grownUps: BoardStrings.whereItGoesForGrownUps
        case .everyone: helperReads ? "\(BoardStrings.whereItGoesNote) \(BoardStrings.helperReadsToo)" : BoardStrings.whereItGoesNote
        }
    }
}
