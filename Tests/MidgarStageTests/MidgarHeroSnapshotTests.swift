#if os(macOS)
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Metal
import Testing
import UniformTypeIdentifiers
@testable import MidgarStage

/// Writes frames of a hero to `MIDGAR_SNAPSHOT_DIR` for a person to look at, each over the surface a paywall would
/// give it. `MIDGAR_HERO_CARDS` is a folder of pictures to hang (sorted by name), `MIDGAR_HERO_LOOK` picks the
/// atmosphere, motes and arrangement as `glow,dust,fan`, `MIDGAR_HERO_PALETTE` the colours as hex values joined
/// by commas, `MIDGAR_HERO_SURFACE` the surface as hex (dark unless it is bright), `MIDGAR_HERO_MOMENTS` the
/// seconds to draw, `MIDGAR_HERO_SIZE` the frame in points as `390x230`, `MIDGAR_HERO_BLEED` the bleed in points as `top,sides,bottom`, `MIDGAR_HERO_RISE` how many points of page
/// lie above the hero for its light to rise through, `MIDGAR_HERO_BAR` a title to write there and `MIDGAR_HERO_SOUND` a
/// level and bands for a spectrum as `0.7:0.9,0.8,…`, `MIDGAR_HERO_GLINTS` a rain's glints as hex values joined by commas
/// and `MIDGAR_HERO_GLINT_SHARE` the share of its streams that fall in them:
/// `MIDGAR_SNAPSHOT_DIR=/tmp/hero MIDGAR_HERO_CARDS=covers swift test --filter MidgarHeroSnapshotTests`.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"] != nil))
struct MidgarHeroSnapshotTests {
    private let environment = ProcessInfo.processInfo.environment

    private func hex(_ text: String) -> UInt32? {
        UInt32(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: ""), radix: 16)
    }

    private var look: MidgarHeroLook {
        let parts = (environment["MIDGAR_HERO_LOOK"] ?? "glow,dust,spotlight").split(separator: ",").map(String.init)
        let atmospheres: [String: MidgarHeroLook.Atmosphere] = ["glow": .glow, "aurora": .aurora, "nebula": .nebula, "sun": .sun, "waves": .waves, "spectrum": .spectrum, "rain": .rain]
        let motes: [String: MidgarHeroLook.Motes] = ["none": .none, "dust": .dust, "stars": .stars, "embers": .embers, "snow": .snow]
        let arrangements: [String: MidgarHeroLook.Arrangement] = [
            "spotlight": .spotlight, "fan": .fan, "orbit": .orbit, "wall": .wall(columns: 3), "wall4": .wall(columns: 4),
        ]
        let palette = (environment["MIDGAR_HERO_PALETTE"] ?? "FFB000,FF5E3A,7A5CFF,2AC3DE").split(separator: ",").compactMap { hex(String($0)) }
        return MidgarHeroLook(
            atmosphere: atmospheres[parts.first ?? ""] ?? .glow,
            palette: palette.map(MidgarHeroColor.init(hex:)),
            motes: parts.count > 1 ? motes[parts[1]] ?? .dust : .dust,
            moteCount: Int(environment["MIDGAR_HERO_MOTES"] ?? "") ?? 60,
            arrangement: parts.count > 2 ? arrangements[parts[2]] ?? .spotlight : .spotlight,
            lightFollowsCards: environment["MIDGAR_HERO_FOLLOW"] == "1",
            cardHeight: Double(environment["MIDGAR_HERO_CARD_HEIGHT"] ?? "") ?? 0.66,
            glints: (environment["MIDGAR_HERO_GLINTS"] ?? "").split(separator: ",").compactMap { hex(String($0)) }.map(MidgarHeroColor.init(hex:)),
            glintShare: Double(environment["MIDGAR_HERO_GLINT_SHARE"] ?? "") ?? 0
        )
    }

    private func pictures(device: MTLDevice) -> [MidgarHeroPicture] {
        guard let folder = environment["MIDGAR_HERO_CARDS"] else { return [] }
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
        let corner = Double(environment["MIDGAR_HERO_CORNER"] ?? "") ?? 0.07
        let isCutout = environment["MIDGAR_HERO_CUTOUT"] == "1"
        return names.prefix(MidgarHeroLook.mostCards).compactMap { name in
            let url = URL(fileURLWithPath: folder).appendingPathComponent(name)
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { return nil }
            return MidgarHeroRenderer.picture(from: image, corner: corner, isCutout: isCutout, device: device)
        }
    }

    /// Writes a navigation bar's title where one would sit, to see how it reads over the light.
    private func draw(_ title: String, onDark: Bool, in page: CGContext, midY: Double, width: Double, scale: Double) {
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, 17 * scale, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, 17 * scale, nil)
        let colour = onDark ? CGColor(gray: 1, alpha: 1) : CGColor(gray: 0, alpha: 1)
        let text = NSAttributedString(string: title, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour,
        ])
        let line = CTLineCreateWithAttributedString(text)
        let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        page.textPosition = CGPoint(x: (width - bounds.width) / 2, y: midY - bounds.height / 2)
        CTLineDraw(line, page)
    }

    private var sound: MidgarHeroSound {
        guard let text = environment["MIDGAR_HERO_SOUND"] else { return .silence }
        let parts = text.split(separator: ":")
        let bands = parts.count > 1 ? parts[1].split(separator: ",").compactMap { Float($0) } : []
        return MidgarHeroSound(bands: bands, level: Double(parts.first ?? "") ?? 0)
    }

    @Test func writesTheHeroMomentByMoment() throws {
        let directory = URL(fileURLWithPath: try #require(environment["MIDGAR_SNAPSHOT_DIR"]))
        let device = try #require(MTLCreateSystemDefaultDevice())
        let renderer = try MidgarHeroRenderer(device: device)
        let pictures = pictures(device: device)
        let size = (environment["MIDGAR_HERO_SIZE"] ?? "390x230").split(separator: "x").compactMap { Double($0) }
        let frameWidth = size.first ?? 390
        let frameHeight = size.count > 1 ? size[1] : 230
        let bleeds = (environment["MIDGAR_HERO_BLEED"] ?? "28,24,44").split(separator: ",").compactMap { Double($0) }
        let bleed = (top: bleeds.first ?? 28, side: bleeds.count > 1 ? bleeds[1] : 24, bottom: bleeds.count > 2 ? bleeds[2] : 44)
        let rise = Double(environment["MIDGAR_HERO_RISE"] ?? "")
        let surfaceWidth = frameWidth + bleed.side * 2
        let surfaceHeight = frameHeight + bleed.top + bleed.bottom + (rise ?? 0)
        let scale = 3.0
        let placement = MidgarHeroPlacement.framed(
            width: frameWidth, height: frameHeight, bleedTop: bleed.top, bleedLeft: bleed.side, bleedBottom: bleed.bottom,
            bleedRight: bleed.side, rise: rise
        )
        let surface = hex(environment["MIDGAR_HERO_SURFACE"] ?? "0B0B10") ?? 0x0B0B10
        let red = CGFloat((surface >> 16) & 0xFF) / 255, green = CGFloat((surface >> 8) & 0xFF) / 255, blue = CGFloat(surface & 0xFF) / 255
        let onDark = 0.2126 * red + 0.7152 * green + 0.0722 * blue < 0.5
        let moments = (environment["MIDGAR_HERO_MOMENTS"] ?? "0.15,0.5,1.0,2.0,4.0,7.2").split(separator: ",").compactMap { Double($0) }
        let pulseAt = Double(environment["MIDGAR_HERO_PULSE_AT"] ?? "")
        let celebrateAt = Double(environment["MIDGAR_HERO_CELEBRATE_AT"] ?? "")
        let name = environment["MIDGAR_HERO_NAME"] ?? "hero"
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let width = Int(surfaceWidth * scale), height = Int(surfaceHeight * scale)
        let hidden = rise == nil ? 0 : Int(bleed.top * scale)
        let pageHeight = height - hidden + Int(120 * scale)
        for moment in moments {
            let frame = MidgarHeroDirector.frame(
                look: look,
                moment: MidgarHeroMoment(
                    time: moment, cardShapes: pictures.map(\.shape), cardsShownAt: pictures.isEmpty ? nil : 0.05,
                    pulsedAt: pulseAt, celebratedAt: celebrateAt, energy: sound.level, spectrum: sound.bands
                ),
                aspect: placement.aspect
            )
            let hero = try #require(renderer.snapshot(
                frame, look: look, pictures: pictures, placement: placement, onDark: onDark, pixelsPerPoint: scale,
                width: width, height: height
            ))
            let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let page = try #require(CGContext(
                data: nil, width: width, height: pageHeight, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            page.setFillColor(red: red, green: green, blue: blue, alpha: 1)
            page.fill(CGRect(x: 0, y: 0, width: width, height: pageHeight))
            page.draw(hero, in: CGRect(x: 0, y: pageHeight - height + hidden, width: width, height: height))
            if let bar = environment["MIDGAR_HERO_BAR"], let rise {
                draw(bar, onDark: onDark, in: page, midY: Double(pageHeight) - (rise - 22) * scale, width: Double(width), scale: scale)
            }
            let image = try #require(page.makeImage())
            let url = directory.appendingPathComponent(String(format: "%@-%05.2f.png", name, moment))
            let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            #expect(CGImageDestinationFinalize(destination))
        }
    }
}
#endif
