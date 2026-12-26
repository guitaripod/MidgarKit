import Foundation

/// What became of one campaign on this install, in words for whoever tests it.
public struct MidgarOfferReport: Sendable, Equatable, Identifiable {
    public let id: String
    public let isDraft: Bool
    /// The headline as this person would read it, or nil when nobody could put it together.
    public let title: String?
    /// `fits`, or the reason it is held back by the name Lifestream counts it under.
    public let verdict: String
    /// Where it shows right now.
    public let places: [String]
    /// Where the campaign asked to be.
    public let asked: [String]
    public let price: String?
    public let regular: String?
    /// How often the ribbon came out, and whether it is done.
    public let ribbon: String
}

/// The offers as they stand on this install, for the inspector. A TestFlight or a development build counts nothing, so this is where a preview can be seen to work.
extension MidgarOffers {
    /// True on a TestFlight or a development install once the offers have started.
    public var isInspectable: Bool {
        isTestInstall
    }

    /// Every campaign that reached this install, the one that wins a place first.
    public var reports: [MidgarOfferReport] {
        (document?.campaigns ?? []).sorted { ($0.order, $0.id) < ($1.order, $1.id) }.map { campaign in
            let offer = resolution.standing[campaign.id]
            let record = memory.record(campaign.id)
            return MidgarOfferReport(
                id: campaign.id,
                isDraft: campaign.isDraft,
                title: offer?.title,
                verdict: resolution.verdicts[campaign.id].map(Self.name) ?? "deciding",
                places: MidgarOfferPlace.allCases.filter { resolution.shown[$0]?.id == campaign.id }.map(\.rawValue),
                asked: MidgarOfferPlace.allCases.filter(campaign.places.contains).map(\.rawValue),
                price: offer?.price?.displayPrice,
                regular: offer?.regular?.displayPrice,
                ribbon: "\(record?.ribbonDays.count ?? 0) of \(campaign.pace.inAll)\(record?.isRibbonOver == true ? ", done" : "")"
            )
        }
    }

    /// The document's version and when the service last answered.
    public var standing: (version: Int?, heardAt: Date?) {
        (document?.version, memory.heardAt)
    }

    /// Starts over as if nothing had been shown here, so a ribbon can be looked at again without waiting for tomorrow. It does nothing outside a test install.
    public func forgetWhatWasShown() async {
        guard isTestInstall else {
            return
        }
        startOver()
        await evaluate()
    }

    private static func name(_ verdict: MidgarOfferVerdict) -> String {
        switch verdict {
        case .fits: "fits"
        case .held(let reason): reason.rawValue
        case .over: "over"
        case .waiting: "waiting"
        }
    }
}
