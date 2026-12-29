#if canImport(UIKit) && os(iOS) && DEBUG
import MidgarCore
import UIKit

@available(iOS 17.0, *)
extension MidgarSidebar {
    /// Does what `MIDGAR_SIDEBAR` asks of a debug launch, two seconds after the panel is first built, so the sidebar can
    /// be seen and timed on a real device with no hand on it: `open`, `peek` (the first look, without using it up), `end`
    /// (open and scrolled to its end), `drag` (pulled open and pushed shut the way a finger would, with the frames of
    /// each logged as `Sidebar drag:`), `spin` (opened, and its solid icon turned and thrown three times, each harder, logged
    /// the same way), or an item's id (opened, then that item followed as a tap would). `open` and
    /// `end` also log what VoiceOver reads in the panel then on screen, as `Sidebar reads:`.
    func runDebugRequest() {
        guard let request = MidgarSidebarConfiguration.debugRequest, !debugRequestRan else { return }
        debugRequestRan = true
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(2)))
            guard let self else { return }
            MidgarLog.notice("Sidebar: MIDGAR_SIDEBAR=\(request)", category: .ui)
            if let column {
                column.debugRun(request)
                return
            }
            switch request {
            case "open":
                open()
                try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(1)))
                MidgarLog.notice("Sidebar reads: \(debugSpokenLabels().joined(separator: " | "))", category: .ui)
            case "peek":
                _ = debugPeek()
            case "end":
                open()
                try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(1)))
                _ = debugScrollToEnd()
                try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(1)))
                MidgarLog.notice("Sidebar reads: \(debugSpokenLabels().joined(separator: " | "))", category: .ui)
            case "drag":
                await debugDragBothWays()
            case "spin":
                await debugSpin()
            default:
                open()
                try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(1.2)))
                if !debugFollow(request) { MidgarLog.notice("Sidebar: no item \(request)", category: .ui) }
            }
        }
    }

    /// Two rounds of a drag open and a drag shut: the first pays for whatever the first showing costs, the second is
    /// what every later swipe feels like.
    private func debugDragBothWays() async {
        for round in 1...2 {
            guard debugDrag(open: true, over: 0.35, round: round) else {
                MidgarLog.notice("Sidebar: the drag could not start, the sidebar cannot open here", category: .ui)
                return
            }
            try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(1.6)))
            _ = debugDrag(open: false, over: 0.3, round: round)
            try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(1.4)))
        }
    }

    /// Opens the panel and, once the icon has turned by itself, spins it the way a finger would, three times and harder each
    /// time.
    private func debugSpin() async {
        open()
        try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(3)))
        for (round, velocity) in [300, 900, 3_000].enumerated() {
            guard let icon = overlay?.panel.debugIcon else {
                MidgarLog.notice("Sidebar: no solid icon to spin", category: .ui)
                return
            }
            debugSpin(icon, at: CGFloat(velocity), round: round + 1)
            try? await Task.sleep(for: .seconds(MidgarFilmPace.stretched(3.5)))
        }
    }

    private func debugSpin(_ icon: MidgarSidebarIconView, at velocity: CGFloat, round: Int) {
        icon.expectFinger()
        icon.take()
        let began = CACurrentMediaTime()
        let stretched = MidgarFilmPace.stretched(0.5)
        let probe = MidgarSidebarDragProbe(name: "spin \(round)")
        self.probe = probe
        probe.start(on: host?.view.window?.windowScene?.screen) { [weak self] probe in
            switch probe.phase {
            case .drag:
                let share = min((CACurrentMediaTime() - began) / stretched, 1)
                icon.drag(by: icon.bounds.width * 1.5 * CGFloat(share * share))
                guard share >= 1 else { return }
                probe.phase = .spring
                icon.letGo(at: velocity)
            case .spring:
                guard !icon.isTurning else { return }
                probe.finish()
                self?.probe = nil
            }
        }
    }

    /// Pulls the panel open or pushes it shut the way a finger would, over `seconds` of the app's time
    /// (`MidgarFilmPace`), and lets go at a flick's speed; the frames of the drag and of the spring after it are counted
    /// and logged as one `Sidebar drag:` line, named for its way and, past the first, its round ("open 2").
    public func debugDrag(open: Bool, over seconds: TimeInterval, round: Int = 1) -> Bool {
        guard open ? (canOpen && !headsOpen) : headsOpen else { return false }
        take()
        let reach = (open ? 0.62 : -0.5) * (overlay?.travel ?? 0)
        let stretched = MidgarFilmPace.stretched(seconds)
        let began = CACurrentMediaTime()
        let probe = MidgarSidebarDragProbe(name: (open ? "open" : "shut") + (round > 1 ? " \(round)" : ""))
        self.probe = probe
        probe.start(on: host?.view.window?.windowScene?.screen) { [weak self] probe in
            guard let self else { return probe.stop() }
            switch probe.phase {
            case .drag:
                let share = min((CACurrentMediaTime() - began) / stretched, 1)
                move(by: reach * CGFloat(share * share * (3 - 2 * share)))
                guard share >= 1 else { return }
                probe.phase = .spring
                release(velocity: open ? 900 : -900)
            case .spring:
                guard animator == nil else { return }
                probe.finish()
                self.probe = nil
            }
        }
        return true
    }

    /// Follows the item `id` names, as a tap on it does: a locked one goes to the purchase screen.
    public func debugFollow(_ id: String) -> Bool {
        guard headsOpen, let panel = overlay?.panel, let item = panel.content.item(id) else { return false }
        panel.follow(item)
        return true
    }

    /// Scrolls the open panel's list to its end.
    public func debugScrollToEnd() -> Bool {
        guard headsOpen, let panel = overlay?.panel else { return false }
        panel.debugScrollToEnd()
        return true
    }

    /// What VoiceOver reads in the panel on screen, element by element from the top: each label, its value, and
    /// whether it is the selected one.
    public func debugSpokenLabels() -> [String] {
        overlay.map(Self.spokenElements(in:)) ?? []
    }

    /// The elements VoiceOver reads inside `root`, on screen, from the top.
    static func spokenElements(in root: UIView) -> [String] {
        var spoken: [(y: CGFloat, x: CGFloat, text: String)] = []
        func walk(_ view: UIView) {
            guard !view.isHidden, view.alpha > 0, !view.accessibilityElementsHidden else { return }
            guard let text = spokenText(of: view) else {
                view.subviews.forEach(walk)
                return
            }
            let frame = view.convert(view.bounds, to: root)
            guard frame.intersects(root.bounds) else { return }
            spoken.append((frame.minY, frame.minX, text))
        }
        walk(root)
        return spoken.sorted { ($0.y, $0.x) < ($1.y, $1.x) }.map(\.text)
    }

    /// One element's words: a view that says it is an element, or a list cell, which the system reads as one from its
    /// own label or else its content's text, a rule that is only loaded while an assistive technology runs.
    private static func spokenText(of view: UIView) -> String? {
        let cell = view as? UICollectionViewListCell
        let label: String?
        if view.isAccessibilityElement {
            label = view.accessibilityLabel
        } else if let cell {
            label = cell.accessibilityLabel ?? (cell.contentConfiguration as? UIListContentConfiguration)?.text
        } else {
            return nil
        }
        var words = [label, view.accessibilityValue].compactMap { $0 }.filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        if view.accessibilityTraits.contains(.selected) || cell?.isSelected == true { words.append("selected") }
        return words.joined(separator: ", ")
    }

    /// Shows the first look now, whether or not it is still owed, and leaves what is owed as it was.
    public func debugPeek() -> Bool {
        guard canOpen, !isShown else { return false }
        peek(remembering: false)
        return true
    }
}

/// Counts the frames of a scripted drag and of the spring after it, from a display link that also drives the drag,
/// and logs both stretches in one line when the spring has landed.
@available(iOS 17.0, *)
@MainActor
final class MidgarSidebarDragProbe: NSObject {
    enum Phase {
        case drag, spring
    }

    var phase = Phase.drag
    private let name: String
    private var link: CADisplayLink?
    private var tick: ((MidgarSidebarDragProbe) -> Void)?
    private var last: CFTimeInterval = 0
    private var drag = MidgarFrameTally()
    private var spring = MidgarFrameTally()

    init(name: String) {
        self.name = name
    }

    func start(on screen: UIScreen?, _ tick: @escaping (MidgarSidebarDragProbe) -> Void) {
        self.tick = tick
        let link = CADisplayLink(target: self, selector: #selector(fire(_:)))
        link.preferredFrameRateRange = MidgarFrameRate.motion.range(fastest: Float(screen?.maximumFramesPerSecond ?? 60))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func finish() {
        let line = "Sidebar drag: \(name), \(Self.stretch(drag)), spring \(Self.stretch(spring))"
        MidgarLog.notice(line, category: .ui)
        stop()
    }

    /// One stretch as the line reads it, "21 frames, 0 late, worst 17 ms": the worst wait says how late, a whole frame
    /// dropped or a slip of one refresh where an app held to 60 Hz meets a ProMotion screen's own pace.
    private static func stretch(_ tally: MidgarFrameTally) -> String {
        "\(tally.frames) frames, \(tally.late) late, worst \(MidgarFrameTally.milliseconds(tally.worstWait)) ms"
    }

    func stop() {
        link?.invalidate()
        link = nil
        tick = nil
    }

    /// Counts the frame that just went by, unless the spring has landed: the wait before the first tick after landing
    /// holds the panel's work at rest, such as taking the keyboard, which shows on no frame of the motion.
    @objc private func fire(_ link: CADisplayLink) {
        defer { last = link.timestamp }
        tick?(self)
        guard last > 0, self.link != nil else { return }
        let frame = max(link.targetTimestamp - link.timestamp, 1.0 / 120)
        switch phase {
        case .drag: drag.note(wait: link.timestamp - last, frame: frame)
        case .spring: spring.note(wait: link.timestamp - last, frame: frame)
        }
    }
}
#endif
