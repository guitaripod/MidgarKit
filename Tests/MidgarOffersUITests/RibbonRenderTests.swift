#if os(iOS)
import Foundation
import MidgarStage
import MidgarUI
import Testing
import UIKit
@testable import MidgarOffers
@testable import MidgarOffersUI

/// Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects: "nothing is cut" is not all there is to see. A layer render draws no Liquid Glass, so the ribbon stands on a flat ground here.
@Suite(.serialized) @MainActor struct RibbonRenderTests {
    private static func offer(_ title: String, body: String = "Every picture since 1995, on all your devices.", price: String = "€4.99", regular: String? = "€9.99", action: String = "See Premium", tint: String = "#F59E0B", art: [String] = []) throws -> MidgarOffer {
        let deal: [String: Any] = regular == nil ? ["kind": "gift", "product": Goods.gift] : ["kind": "shelf", "product": Goods.shelf, "insteadOf": Goods.regular]
        let words = ["en": ["title": title, "body": body, "action": action, "detail": "Once, yours for good"]]
        let campaign = try campaign("winter", ["deal": deal, "words": words, "look": ["tint": tint, "symbol": "sparkles", "atmosphere": "aurora", "art": art]])
        return try #require(MidgarOffer(
            campaign,
            words: campaign.words["en"]!,
            price: MidgarOfferQuote(productID: Goods.shelf, price: 4.99, displayPrice: price, currencyCode: "EUR"),
            regular: regular.map { MidgarOfferQuote(productID: Goods.regular, price: 9.99, displayPrice: $0, currencyCode: "EUR") },
            device: testDevice
        ))
    }

    private struct Shot {
        var name: String
        var offer: MidgarOffer
        var width: CGFloat = 393
        var category: UIContentSizeCategory = .large
        var isRightToLeft = false
    }

    /// The longest headline a campaign may have, in the script and with the price that take the most room.
    @Test func nothingIsCutOnTheSmallestPhone() throws {
        let long = String("Solar Beam Premium für dich und deine ganze Familie, zum halben Preis".prefix(60))
        let shots = try [
            Shot(name: "winter", offer: Self.offer("Solar Beam Premium, half price")),
            Shot(name: "narrow", offer: Self.offer(long, price: "249.000 ₫", regular: "499.000 ₫"), width: 320),
            Shot(name: "gift", offer: Self.offer("Give Flaccy to a friend", body: "They get Pro for good, you pay less than you did.", regular: nil, tint: "#7C3AED")),
            Shot(name: "sentence", offer: Self.offer("The winter sky is open", body: "Every picture since 1995 and the whole Planetarium, on every screen.", price: "Take a look", regular: nil)),
            Shot(name: "accessibility", offer: Self.offer("Solar Beam Premium, half price"), category: .accessibilityLarge),
            Shot(name: "ipad", offer: Self.offer("Solar Beam Premium, half price", tint: "#0A84FF"), width: 834),
            Shot(name: "right-to-left", offer: Self.offer("بريميوم بنصف السعر", action: "عرض"), isRightToLeft: true)
        ]
        for shot in shots {
            for isDark in [false, true] {
                let cut = try render(shot, isDark: isDark)
                #expect(cut.isEmpty, "\(shot.name): \(cut)")
            }
        }
    }

    @Test func voiceOverHearsOneButtonWithBothPrices() throws {
        let view = MidgarOfferRibbonView(offer: try Self.offer("Half price"), theme: .standard) { _ in }
        let speaker = try #require(view.accessibilityElements?.first as? UIAccessibilityElement)
        #expect(speaker.accessibilityLabel == "Half price. Regular price €9.99. €4.99")
        #expect(speaker.accessibilityHint == "See Premium")
        #expect((view.accessibilityElements?.last as? UIView)?.accessibilityLabel == MidgarUIStrings.close)
    }

    @Test func madeReadyInStepsItIsTheSameRibbon() async throws {
        let offer = try Self.offer("Half price")
        let whole = MidgarOfferRibbonView(offer: offer, theme: .standard)
        let stepped = await MidgarOfferRibbonView.prepared(for: offer, theme: .standard, width: 360)
        let sizes = [whole, stepped].map { ribbon in
            ribbon.fit(width: 360)
            return ribbon.systemLayoutSizeFitting(CGSize(width: 360, height: 0), withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
        }
        #expect(sizes[0] == sizes[1] && sizes[0].height > 44)
        #expect(stepped.accessibilityElements?.count == whole.accessibilityElements?.count)
    }

    @Test func aTapOpensAndTheCloseButtonCloses() throws {
        var ends: [String] = []
        for press in ["surface", "close"] {
            let view = MidgarOfferRibbonView(offer: try Self.offer("Half price"), theme: .standard) { ends.append("\($0)") }
            view.frame = CGRect(x: 0, y: 0, width: 360, height: 70)
            view.layoutIfNeeded()
            let spot = press == "close" ? CGPoint(x: 340, y: 35) : CGPoint(x: 120, y: 35)
            let met = try #require(view.hitTest(spot, with: nil) as? UIControl)
            met.sendActions(for: .touchUpInside)
            if press == "close" { met.sendActions(for: .primaryActionTriggered) }
            view.leave(.faded)
        }
        #expect(ends == ["acted", "closed"])
    }

    @Test func theCrownWearsTheCampaignAndKeepsTheAppsNameAndCards() throws {
        let tier = MidgarSidebarPremium(
            name: "Solar Beam Premium", symbol: "sun.max", title: "All of it", body: "Everything", action: "See Premium",
            look: MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFFFFFF)], arrangement: .fan),
            cards: [.init(MidgarSidebarArt("nebula"), caption: "Every Picture of the Day")], tint: MidgarColor(hex: 0xFFC740)
        )
        let worn = tier.wearing(try Self.offer("Half price"))
        #expect(worn.name == tier.name && worn.title == "Half price" && worn.price == .init(now: "€4.99", regular: "€9.99"))
        #expect(worn.cards.map(\.art) == tier.cards.map(\.art) && !worn.tours)
        #expect(worn.look.arrangement == .fan && worn.look.atmosphere == .aurora)
        #expect(worn.campaign == "winter" && worn != tier)
        #expect(worn.spokenValue == "Half price. Every picture since 1995, on all your devices.. Regular price €9.99. €4.99. Once, yours for good")
        let pictured = tier.wearing(try Self.offer("Half price", art: ["https://midgarcorp.cc/offers/winter.jpg"]))
        #expect(pictured.cards.map(\.art.key) == ["midgar-offer:https://midgarcorp.cc/offers/winter.jpg"])
        let content = MidgarSidebarContent(sections: [MidgarSidebarSection(id: "cards", items: [MidgarSidebarItem(id: "premium", kind: .premium(tier))])])
        #expect(content.wearingOffer() == content)
    }

    @available(iOS 17.0, *)
    @Test(arguments: ["ribbon", "crown"]) func aStillStandsAtTheHeightItAsksFor(_ place: String) throws {
        for width in [320.0, 393, 640] {
            let still = MidgarOfferStill(try Self.offer("Solar Beam Premium, half price"), in: place == "ribbon" ? .ribbon : .crown(tier: "Solar Beam Premium"), theme: .standard)
            let size = still.sizeThatFits(CGSize(width: width, height: 0))
            #expect(size.width == width && (48...420).contains(size.height), "\(place) at \(width): \(size)")
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: size.height + 40))
            window.rootViewController = UIViewController()
            window.isHidden = false
            defer { window.isHidden = true }
            still.frame = CGRect(x: 0, y: 20, width: size.width, height: size.height)
            window.rootViewController?.view.addSubview(still)
            window.rootViewController?.view.backgroundColor = UIColor(white: 0.12, alpha: 1)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            let image = UIGraphicsImageRenderer(size: window.bounds.size).image { window.layer.render(in: $0.cgContext) }
            if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
                try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
                try #require(image.pngData()).write(to: URL(fileURLWithPath: path).appendingPathComponent("still-\(place)-\(Int(width)).png"))
            }
        }
    }

    private func render(_ shot: Shot, isDark: Bool) throws -> [String] {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: shot.width, height: 260))
        window.overrideUserInterfaceStyle = isDark ? .dark : .light
        window.backgroundColor = isDark ? .black : UIColor(white: 0.93, alpha: 1)
        let host = UIViewController()
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        if #available(iOS 17.0, *) {
            host.traitOverrides.preferredContentSizeCategory = shot.category
            host.traitOverrides.layoutDirection = shot.isRightToLeft ? .rightToLeft : .leftToRight
        }
        let ribbon = MidgarOfferRibbonView(offer: shot.offer, theme: .standard, effect: UIBlurEffect(style: .systemThinMaterial)) { _ in }
        ribbon.translatesAutoresizingMaskIntoConstraints = false
        host.view.addSubview(ribbon)
        let width = ribbon.widthAnchor.constraint(equalToConstant: min(560, shot.width - 24))
        NSLayoutConstraint.activate([ribbon.topAnchor.constraint(equalTo: host.view.topAnchor, constant: 40), ribbon.centerXAnchor.constraint(equalTo: host.view.centerXAnchor), width])
        ribbon.fit(width: min(560, shot.width - 24))
        ribbon.rest()
        ribbon.subviews.compactMap { $0 as? UIVisualEffectView }.first?.backgroundColor = isDark ? UIColor(white: 0.17, alpha: 1) : .white
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        host.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(size: window.bounds.size).image { window.layer.render(in: $0.cgContext) }
        if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            try #require(image.pngData()).write(to: URL(fileURLWithPath: path).appendingPathComponent("ribbon-\(shot.name)-\(isDark ? "dark" : "light").png"))
        }
        return Self.labels(in: ribbon).filter { label in
            let room = CGRect(x: 0, y: 0, width: label.bounds.width, height: .greatestFiniteMagnitude)
            return label.textRect(forBounds: room, limitedToNumberOfLines: 0).height > label.bounds.height + 1 || label.bounds.width < 1
        }.compactMap(\.text)
    }

    private static func labels(in view: UIView) -> [UILabel] {
        view.subviews.flatMap { [$0 as? UILabel].compactMap { $0 } + labels(in: $0) }
    }
}
#endif

#if os(macOS)
import AppKit
import Foundation
import MidgarUI
import Testing
@testable import MidgarOffers
@testable import MidgarOffersUI

/// Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects. A cached display draws no glass, so the ribbon stands on the window's plain ground here.
@Suite(.serialized) @MainActor struct RibbonMacRenderTests {
    private static func quote(_ price: String) -> MidgarOfferQuote {
        MidgarOfferQuote(productID: price, price: 1, displayPrice: price, currencyCode: "EUR")
    }

    private func ribbon(_ onEnd: @escaping @MainActor (MidgarBanner.End) -> Void = { _ in }) throws -> MidgarOfferRibbonNSView {
        let campaign = try campaign("winter", ["words": ["en": ["title": "Solar Beam Premium, half price", "body": "Every picture since 1995.", "action": "See Premium"]]])
        let offer = try #require(MidgarOffer(campaign, words: campaign.words["en"]!, price: Self.quote("€4.99"), regular: Self.quote("€9.99"), device: testDevice))
        return MidgarOfferRibbonNSView(offer: offer, theme: .standard, onEnd: onEnd)
    }

    @Test func rendersInBothAppearances() throws {
        for isDark in [false, true] {
            for width in [360.0, 520.0] {
                let view = try ribbon()
                let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 90), styleMask: [.borderless], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
                let host = NSView(frame: CGRect(x: 0, y: 0, width: width, height: 90))
                window.contentView = host
                view.translatesAutoresizingMaskIntoConstraints = false
                host.addSubview(view)
                NSLayoutConstraint.activate([view.leadingAnchor.constraint(equalTo: host.leadingAnchor), view.trailingAnchor.constraint(equalTo: host.trailingAnchor), view.centerYAnchor.constraint(equalTo: host.centerYAnchor)])
                host.layoutSubtreeIfNeeded()
                #expect(view.frame.height > 44 && view.frame.height <= 90, "\(view.frame)")
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let data = try #require(bitmap.representation(using: .png, properties: [:]))
                if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
                    try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
                    try data.write(to: URL(fileURLWithPath: path).appendingPathComponent("ribbon-mac-\(Int(width))-\(isDark ? "dark" : "light").png"))
                }
            }
        }
    }

    @Test func aPressOpensOnceAndVoiceOverHearsBothPrices() throws {
        var ends: [String] = []
        let view = try ribbon { ends.append("\($0)") }
        #expect(view.accessibilityLabel() == "Solar Beam Premium, half price. Regular price €9.99. €4.99")
        #expect(view.accessibilityPerformPress())
        view.leave(.faded)
        #expect(ends == ["acted"])
    }
}
#endif
