#if canImport(Metal) && canImport(QuartzCore)
import CoreGraphics
import Foundation
import Metal
import MidgarCore
import QuartzCore
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// One of the pictures an app hangs on its hero: a cover, a flag, a poster, its own icon.
public struct MidgarHeroCard: Sendable {
    /// What tells this card from another. A hero handed the same ids again keeps the cards it has.
    public let id: String
    let image: CGImage
    let corner: Double
    let isCutout: Bool

    /// - Parameters:
    ///   - corner: the corner radius as a share of the card's height.
    ///   - isCutout: true for a picture with a shape of its own on a clear ground, such as a symbol or a figure
    ///     cut out of its photograph. It hangs without a card's edge, rim and corners.
    public init(id: String, image: CGImage, corner: Double = 0.07, isCutout: Bool = false) {
        self.id = id
        self.image = image
        self.corner = corner
        self.isCutout = isCutout
    }
}

#if canImport(UIKit) && !os(watchOS)
extension MidgarHeroCard {
    /// An SF Symbol as a cut-out card, for an app with no picture of its own to hang yet.
    public static func symbol(_ name: String, color: UIColor, weight: UIImage.SymbolWeight = .regular) -> MidgarHeroCard? {
        let configuration = UIImage.SymbolConfiguration(pointSize: symbolPointSize, weight: weight)
        guard let symbol = UIImage(systemName: name, withConfiguration: configuration)?.withTintColor(color, renderingMode: .alwaysOriginal) else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = false
        let drawn = UIGraphicsImageRenderer(size: symbol.size, format: format).image { _ in
            symbol.draw(at: .zero)
        }
        return drawn.cgImage.map { MidgarHeroCard(id: "symbol." + name, image: $0, corner: 0, isCutout: true) }
    }

    private static let symbolPointSize: CGFloat = 220
}
#elseif canImport(AppKit)
extension MidgarHeroCard {
    /// An SF Symbol as a cut-out card, for an app with no picture of its own to hang yet.
    public static func symbol(_ name: String, color: NSColor, weight: NSFont.Weight = .regular) -> MidgarHeroCard? {
        let configuration = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: weight)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else {
            return nil
        }
        var frame = CGRect(origin: .zero, size: CGSize(width: symbol.size.width * 2, height: symbol.size.height * 2))
        return symbol.cgImage(forProposedRect: &frame, context: nil, hints: nil).map {
            MidgarHeroCard(id: "symbol." + name, image: $0, corner: 0, isCutout: true)
        }
    }

    private static let symbolPointSize: CGFloat = 220
}
#endif

/// Where a hero's slow work is done: compiling pipelines, uploading pictures and painting a still. One queue of
/// its own, so neither the main thread nor Swift's shared pool ever waits for Metal.
enum MidgarHeroWorkshop {
    private static let queue = DispatchQueue(label: "cc.midgarcorp.hero", qos: .userInitiated)

    static func make<Made: Sendable>(_ work: @escaping @Sendable () -> Made) async -> Made {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    static func pictures(of cards: [MidgarHeroCard], device: MTLDevice) -> [MidgarHeroPicture] {
        hangings(of: cards, device: device).map(\.picture)
    }

    /// The pictures of the cards that can hang, each with its card's id, in the order they hang.
    static func hangings(of cards: [MidgarHeroCard], device: MTLDevice) -> [(id: String, picture: MidgarHeroPicture)] {
        cards.prefix(MidgarHeroLook.mostCards).compactMap { card in
            MidgarHeroRenderer.picture(from: card.image, corner: card.corner, isCutout: card.isCutout, device: device)
                .map { (card.id, $0) }
        }
    }
}

/// Brings a hero's scene what takes time to make: its renderer and its cards' pictures, each made in the workshop
/// and handed over when it is ready.
@MainActor
final class MidgarHeroFeed {
    let scene: MidgarHeroScene
    private let device: MTLDevice
    private let pixelFormat: MTLPixelFormat
    private let label: String
    private var hung: [String]?
    private var hanging: Task<Void, Never>?
    /// The ids of the cards the scene holds, in the order it holds them.
    private var held: [String] = []
    private var isHanging = false
    private var wanted: String?

    /// The card that is in front or on its way there.
    private(set) var front: String?
    /// Called whenever another card takes the front or sets out for it.
    var onFront: ((String) -> Void)?

    /// Called when the renderer or a set of cards has reached the scene, with false when the renderer could not
    /// be built and the hero has nothing to show.
    var onDelivery: ((Bool) -> Void)?

    init(scene: MidgarHeroScene, device: MTLDevice, pixelFormat: MTLPixelFormat, label: String) {
        self.scene = scene
        self.device = device
        self.pixelFormat = pixelFormat
        self.label = label
    }

    func buildRenderer() {
        let device = device, pixelFormat = pixelFormat, label = label
        Task { [weak self] in
            let began = CACurrentMediaTime()
            let renderer = await MidgarHeroWorkshop.make { () -> MidgarHeroRenderer? in
                do {
                    return try MidgarHeroRenderer(device: device, pixelFormat: pixelFormat)
                } catch {
                    MidgarLog.error("\(label) has no renderer: \(error)", category: .ui)
                    return nil
                }
            }
            guard let self else { return }
            if let renderer {
                scene.attach(renderer)
                MidgarLog.info("\(label) renderer ready in \(Int((CACurrentMediaTime() - began) * 1000)) ms", category: .ui)
            }
            onDelivery?(renderer != nil)
        }
    }

    #if DEBUG
    private var rehearsal: Task<Void, Never>?

    /// A run with no hand on the device (`MIDGAR_HERO_REHEARSAL` in the environment): the hero pulses twice,
    /// celebrates, hears two seconds of loud music and then has its hand moved along twice and brought back to
    /// its first card by itself, so the pacing of each stretch can be read from the log.
    func rehearseIfAsked() {
        guard rehearsal == nil, ProcessInfo.processInfo.environment["MIDGAR_HERO_REHEARSAL"] != nil else { return }
        let scene = scene
        let steps: [(wait: Double, act: @Sendable () -> Void)] = [
            (3.0, { scene.pulse() }), (1.6, { scene.pulse() }), (2.2, { scene.celebrate() }),
            (3.4, { scene.setEnergy(0.8) }), (2.0, { scene.setEnergy(0) }),
            (2.0, { scene.advance() }), (0.3, { scene.advance() }), (2.5, { scene.bring(0) }),
        ]
        rehearsal = Task {
            for step in steps {
                try? await Task.sleep(for: .seconds(step.wait))
                guard !Task.isCancelled else { return }
                step.act()
            }
        }
    }
    #endif

    /// Hangs `cards`, unless they are the ones that hang already.
    func show(_ cards: [MidgarHeroCard]) {
        let ids = cards.map(\.id)
        guard ids != hung else { return }
        hung = ids
        hanging?.cancel()
        isHanging = true
        let device = device
        hanging = Task { [weak self] in
            let hangings = await MidgarHeroWorkshop.make { MidgarHeroWorkshop.hangings(of: cards, device: device) }
            guard !Task.isCancelled, let self else { return }
            held = hangings.map(\.id)
            isHanging = false
            scene.hang(hangings.map(\.picture))
            bringWanted()
            onDelivery?(true)
        }
    }

    /// Brings the card with `id` to the front. Asked while cards are on their way, it waits for them.
    func bring(_ id: String) {
        wanted = id
        bringWanted()
    }

    private func bringWanted() {
        guard !isHanging, let id = wanted else { return }
        wanted = nil
        guard let place = held.firstIndex(of: id) else { return }
        scene.bring(place)
    }

    /// Hears from the scene that the card at `place` took the front.
    func fronted(_ place: Int) {
        guard !isHanging, held.indices.contains(place), front != held[place] else { return }
        front = held[place]
        #if DEBUG
        MidgarLog.info("\(label) turns to \(held[place])", category: .ui)
        #endif
        onFront?(held[place])
    }
}
#endif
