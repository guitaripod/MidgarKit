#if canImport(UIKit) && os(iOS)
import ImageIO
import MidgarOffers
import MidgarUI
import UIKit

extension MidgarSidebarPremium {
    /// The tier in the words and the light of the offer that has the crown right now, or the tier as it is when none has.
    ///
    /// The tier's name, its cards and what a tap opens stay the app's. Make the sidebar's content again on each of `MidgarOffers.shared.changes()`; the crown itself says when it was seen and opened.
    @MainActor
    public func wearingOffer() -> MidgarSidebarPremium {
        guard let offers = MidgarOffers.shared, let offer = offers.offer(at: .crown) else {
            return self
        }
        MidgarOfferCrown.connect()
        MidgarOfferCrown.worn[offer.id] = offer
        return wearing(offer)
    }

    @MainActor
    func wearing(_ offer: MidgarOffer) -> MidgarSidebarPremium {
        let art = offer.look.art.map { Card(MidgarSidebarArt(MidgarSidebarOffers.artPrefix + $0.absoluteString, shape: .wide)) }
        let hung = art.isEmpty ? cards.map { Card($0.art, isCutout: $0.isCutout) } : art
        let cost = offer.price.map { Price(now: $0.displayPrice, regular: offer.regular?.displayPrice) }
        let spoken = [
            offer.title,
            offer.body,
            offer.regular.map { MidgarOffersUIStrings.regularPrice($0.displayPrice) },
            offer.price?.displayPrice,
            offer.detail
        ]
        var premium = MidgarSidebarPremium(
            name: name,
            symbol: offer.look.symbol,
            title: offer.title,
            body: offer.body,
            action: offer.action,
            detail: offer.detail,
            look: offer.look.hero(hanging: look),
            cards: hung,
            tint: offer.look.color,
            spokenValue: spoken.compactMap { $0 }.joined(separator: ". ")
        )
        premium.price = cost
        premium.campaign = offer.id
        return premium
    }
}

/// Answers what the sidebar asks about the campaign its crown wears.
@MainActor
enum MidgarOfferCrown {
    /// The offers a crown has worn in this run, by campaign. One on screen can outlive its place, so a tap still finds it here.
    static var worn: [String: MidgarOffer] = [:]
    private static var isConnected = false

    static func connect() {
        guard !isConnected else {
            return
        }
        isConnected = true
        MidgarSidebarOffers.shown = { id in
            worn[id].map { MidgarOffers.shared?.didShow($0, at: .crown) }
        }
        MidgarSidebarOffers.opened = { id in
            guard let offer = worn[id] else {
                return false
            }
            MidgarOffers.shared?.didOpen(offer, at: .crown)
            return MidgarOfferDoor.opens(offer)
        }
        MidgarSidebarOffers.picture = { address in
            await MidgarOfferPicture.load(address)
        }
    }
}

/// Fetches a campaign's picture. It is kept in memory only, by the sidebar, for as long as the crown wears the campaign.
enum MidgarOfferPicture {
    /// The longest side in pixels a crown can use.
    static let longestSide = 1_024
    private static let session = URLSession(configuration: .ephemeral)

    static func load(_ address: String) async -> UIImage? {
        guard let url = URL(string: address), url.scheme == "https", let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 else {
            return nil
        }
        return shrunk(data)
    }

    /// Decodes no more pixels than the crown shows, so a picture too large for its place costs no memory.
    static func shrunk(_ data: Data) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: image)
    }
}
#endif
