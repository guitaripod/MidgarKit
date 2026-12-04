#if canImport(SwiftUI) && canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Metal
import MidgarCore
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// The hero for a SwiftUI screen: ``MidgarHeroView`` where a stage can run, and one settled picture of the same
/// hero everywhere else, such as a Mac window and visionOS.
///
/// Give it a frame; its light reaches past that frame by `bleed`, so nothing above it in the hierarchy may clip.
public struct MidgarHero: View {
    private let look: MidgarHeroLook
    private let cards: [MidgarHeroCard]
    private let pulse: AnyHashable?
    private let front: Binding<String?>?
    private let celebration: AnyHashable?
    private let energy: Double
    private let bleed: EdgeInsets
    private let reachesTop: Bool
    private let isOutOfSight: Bool
    private let label: String
    @State private var hasScrolledAway = false

    public static let standardBleed = EdgeInsets(top: 28, leading: 24, bottom: 44, trailing: 24)

    /// - Parameters:
    ///   - pulse: the hero pulses whenever this value changes from one value to another, such as the plan that is
    ///     chosen. The first value to arrive is not a change.
    ///   - celebration: the hero celebrates whenever this value changes, such as a count of purchases.
    ///   - front: the id of the card in front of a fanned hand, or on its way there. The hero writes it as the hand
    ///     moves along, and brings a card to the front when the app writes its id. A still picture leaves it alone.
    ///   - energy: how lively the light is, from 0 to 1.
    ///   - reachesTop: whether the light rises through a navigation bar above the hero to the top of the screen or
    ///     sheet, where a stage runs (``MidgarHeroView/reachesTop``).
    ///   - isOutOfSight: true while the hero is covered or otherwise cannot be seen, where it draws nothing. A hero
    ///     that scrolls away inside a scroll view notices that by itself where the system can say so.
    ///   - label: how the hero names itself in the log.
    public init(
        look: MidgarHeroLook, cards: [MidgarHeroCard] = [], pulse: AnyHashable? = nil, celebration: AnyHashable? = nil,
        front: Binding<String?>? = nil, energy: Double = 0, bleed: EdgeInsets = MidgarHero.standardBleed,
        reachesTop: Bool = true, isOutOfSight: Bool = false, label: String = "Paywall hero"
    ) {
        self.look = look
        self.cards = cards
        self.pulse = pulse
        self.celebration = celebration
        self.front = front
        self.energy = energy
        self.bleed = bleed
        self.reachesTop = reachesTop
        self.isOutOfSight = isOutOfSight
        self.label = label
    }

    public var body: some View {
        content
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .modifier(MidgarHeroSightWatch(hasScrolledAway: $hasScrolledAway))
    }

    /// How long a celebration is worth watching before the screen that shows it closes. Nil where the hero does
    /// not move: under Reduce Motion, and where it is a still picture.
    @MainActor public static var celebrationWorthWatching: Duration? {
        #if (canImport(UIKit) && !os(watchOS) && !os(visionOS)) || os(macOS)
        if #available(iOS 17.0, tvOS 17.0, macOS 14.0, *) {
            return MidgarHeroView.celebrationWorthWatching
        }
        #endif
        return nil
    }

    @ViewBuilder private var content: some View {
        #if canImport(UIKit) && !os(watchOS) && !os(visionOS)
        if #available(iOS 17.0, tvOS 17.0, *) {
            MidgarHeroStage(
                look: look, cards: cards, pulse: pulse, celebration: celebration, front: front, energy: energy, bleed: bleed,
                reachesTop: reachesTop, isOutOfSight: isOutOfSight || hasScrolledAway, label: label
            )
        } else {
            MidgarHeroStill(look: look, cards: cards, bleed: bleed)
        }
        #elseif os(macOS)
        if #available(macOS 14.0, *) {
            MidgarHeroMacStage(
                look: look, cards: cards, pulse: pulse, celebration: celebration, front: front, energy: energy, bleed: bleed,
                isOutOfSight: isOutOfSight || hasScrolledAway, label: label
            )
        } else {
            MidgarHeroStill(look: look, cards: cards, bleed: bleed)
        }
        #else
        MidgarHeroStill(look: look, cards: cards, bleed: bleed)
        #endif
    }
}

/// Tells a hero when it has scrolled out of sight, where the system can say so.
private struct MidgarHeroSightWatch: ViewModifier {
    @Binding var hasScrolledAway: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, macOS 15.0, tvOS 18.0, visionOS 2.0, *) {
            content.onScrollVisibilityChange(threshold: 0.02) { isVisible in
                hasScrolledAway = !isVisible
            }
        } else {
            content
        }
    }
}

/// What a hero's SwiftUI wrapper remembers between updates, to tell a new plan or purchase from the one it has
/// already shown.
final class MidgarHeroMemory {
    var pulse: AnyHashable?
    var celebration: AnyHashable?
    /// The card the hero last said is in front, or the app last asked for.
    var front: String?

    init(pulse: AnyHashable?, celebration: AnyHashable?) {
        self.pulse = pulse
        self.celebration = celebration
    }

    /// Whether `next` is a plan chosen after another. The first value to arrive is not a change.
    func takesPulse(_ next: AnyHashable?) -> Bool {
        guard pulse != next else { return false }
        let hadOne = pulse != nil
        pulse = next
        return hadOne
    }

    func takesCelebration(_ next: AnyHashable?) -> Bool {
        guard celebration != next else { return false }
        celebration = next
        return true
    }

    /// The card the app asks for, when `asked` names another one than the hero last said is in front.
    func takesFront(_ asked: String?) -> String? {
        guard let asked, asked != front else { return nil }
        front = asked
        return asked
    }

    /// Notes the card the hero says is in front. False when that is nothing new.
    func hears(front id: String) -> Bool {
        guard front != id else { return false }
        front = id
        return true
    }
}

#if canImport(UIKit) && !os(watchOS) && !os(visionOS)
@available(iOS 17.0, tvOS 17.0, *)
private struct MidgarHeroStage: UIViewRepresentable {
    let look: MidgarHeroLook
    let cards: [MidgarHeroCard]
    let pulse: AnyHashable?
    let celebration: AnyHashable?
    let front: Binding<String?>?
    let energy: Double
    let bleed: EdgeInsets
    let reachesTop: Bool
    let isOutOfSight: Bool
    let label: String

    func makeCoordinator() -> MidgarHeroMemory {
        MidgarHeroMemory(pulse: pulse, celebration: celebration)
    }

    func makeUIView(context: Context) -> MidgarHeroView {
        MidgarHeroView(label: label, look: look)
    }

    func updateUIView(_ hero: MidgarHeroView, context: Context) {
        hero.look = look
        hero.bleed = UIEdgeInsets(top: bleed.top, left: bleed.leading, bottom: bleed.bottom, right: bleed.trailing)
        hero.reachesTop = reachesTop
        hero.isOutOfSight = isOutOfSight
        if hero.energy != energy { hero.energy = energy }
        hero.show(cards)
        if context.coordinator.takesPulse(pulse) { hero.pulse() }
        if context.coordinator.takesCelebration(celebration) { hero.celebrate() }
        let memory = context.coordinator
        if let asked = memory.takesFront(front?.wrappedValue) { hero.bring(asked) }
        hero.onFront = front.map { front in
            { [weak memory] id in
                guard memory?.hears(front: id) == true else { return }
                front.wrappedValue = id
            }
        }
    }
}
#elseif os(macOS)
@available(macOS 14.0, *)
private struct MidgarHeroMacStage: NSViewRepresentable {
    let look: MidgarHeroLook
    let cards: [MidgarHeroCard]
    let pulse: AnyHashable?
    let celebration: AnyHashable?
    let front: Binding<String?>?
    let energy: Double
    let bleed: EdgeInsets
    let isOutOfSight: Bool
    let label: String

    func makeCoordinator() -> MidgarHeroMemory {
        MidgarHeroMemory(pulse: pulse, celebration: celebration)
    }

    func makeNSView(context: Context) -> MidgarHeroView {
        MidgarHeroView(label: label, look: look)
    }

    func updateNSView(_ hero: MidgarHeroView, context: Context) {
        hero.look = look
        hero.bleed = NSEdgeInsets(top: bleed.top, left: bleed.leading, bottom: bleed.bottom, right: bleed.trailing)
        hero.isOutOfSight = isOutOfSight
        if hero.energy != energy { hero.energy = energy }
        hero.show(cards)
        if context.coordinator.takesPulse(pulse) { hero.pulse() }
        if context.coordinator.takesCelebration(celebration) { hero.celebrate() }
        let memory = context.coordinator
        if let asked = memory.takesFront(front?.wrappedValue) { hero.bring(asked) }
        hero.onFront = front.map { front in
            { [weak memory] id in
                guard memory?.hears(front: id) == true else { return }
                front.wrappedValue = id
            }
        }
    }
}
#endif

/// One settled picture of a hero, painted once off the main thread for each size, appearance and set of cards.
struct MidgarHeroStill: View {
    let look: MidgarHeroLook
    let cards: [MidgarHeroCard]
    let bleed: EdgeInsets

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @State private var painted: Painted?

    private struct Painted {
        let image: CGImage
        let order: Order
    }

    /// Everything a still depends on. A new order paints a new picture.
    struct Order: Hashable, Sendable {
        var width: Double
        var height: Double
        var cards: [String]
        var look: MidgarHeroLook
        var onDark: Bool
        var pixelsPerPoint: Double
    }

    var body: some View {
        GeometryReader { proxy in
            let order = Order(
                width: Double(proxy.size.width), height: Double(proxy.size.height), cards: cards.map(\.id), look: look,
                onDark: colorScheme == .dark, pixelsPerPoint: Double(displayScale)
            )
            Color.clear
                .overlay(alignment: .topLeading) {
                    if let painted, painted.order == order {
                        Image(decorative: painted.image, scale: displayScale)
                            .offset(x: -bleed.leading, y: -bleed.top)
                            .transition(.opacity)
                    }
                }
                .task(id: order) {
                    guard order.width > 1, order.height > 1 else { return }
                    let cards = cards, bleed = bleed
                    let image = await MidgarHeroWorkshop.make { Self.paint(order, cards: cards, bleed: bleed) }
                    guard !Task.isCancelled, let image else { return }
                    withAnimation(.easeOut(duration: 0.45)) { painted = Painted(image: image, order: order) }
                }
        }
    }

    /// Paints the hero as it stands once its cards have arrived and its light has taken shape.
    nonisolated static func paint(_ order: Order, cards: [MidgarHeroCard], bleed: EdgeInsets) -> CGImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        do {
            let renderer = try MidgarHeroRenderer(device: device)
            let pictures = MidgarHeroWorkshop.pictures(of: cards, device: device)
            let surfaceWidth = order.width + Double(bleed.leading + bleed.trailing)
            let surfaceHeight = order.height + Double(bleed.top + bleed.bottom)
            let placement = MidgarHeroPlacement.framed(
                width: order.width, height: order.height, bleedTop: Double(bleed.top), bleedLeft: Double(bleed.leading),
                bleedBottom: Double(bleed.bottom), bleedRight: Double(bleed.trailing)
            )
            let frame = MidgarHeroDirector.frame(
                look: order.look,
                moment: MidgarHeroMoment(time: 0, cardShapes: pictures.map(\.shape), cardsShownAt: 0, isStill: true),
                aspect: placement.aspect
            )
            return renderer.snapshot(
                frame, look: order.look, pictures: pictures, placement: placement, onDark: order.onDark,
                pixelsPerPoint: order.pixelsPerPoint, width: Int(surfaceWidth * order.pixelsPerPoint),
                height: Int(surfaceHeight * order.pixelsPerPoint)
            )
        } catch {
            MidgarLog.error("Hero still could not be painted: \(error)", category: .ui)
            return nil
        }
    }
}
#endif
