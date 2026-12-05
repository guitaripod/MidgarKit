import MidgarStage
import MidgarUI
import SwiftUI

/// The top of a plan paywall: the picture, the headline, the subtitle and the benefit rows the app supplies.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
struct MidgarPaywallPitch: View {
    let hero: MidgarPaywallHero
    let isCompact: Bool
    /// Draws a symbol beside the title instead of above it, to save a row of height. Pictures stay above.
    var inlinesSymbol = false
    /// A stage hero pulses when this changes, and celebrates when `celebration` does.
    var pulse: AnyHashable?
    var celebration: AnyHashable?
    /// The height of the window the pitch is laid out in, which a stage hero takes its own height from.
    var windowHeight: CGFloat = 800
    /// The card in front of a stage hero that tours the benefits. The hero writes it and brings what is written.
    var front: Binding<String?>?
    /// Shows the one line that names the card in front in place of the benefit rows, which then follow the plans.
    var captionsTour = false
    /// Shows the benefits as their titles, two to a row, to leave room under them on a television.
    var gridsFeatures = false

    @Environment(\.midgarTheme) private var theme
    @State private var picture: Image?
    @State private var cards: [MidgarHeroCard] = []

    var body: some View {
        VStack(spacing: isCompact ? theme.spacing.m : theme.spacing.l) {
            VStack(spacing: theme.spacing.s) {
                if inlinesSymbol, hero.artwork?.isSymbolOnly == true {
                    HStack(spacing: theme.spacing.l) {
                        artwork
                        titleText
                    }
                } else {
                    artwork
                    titleText
                }
                if let subtitle = hero.subtitle {
                    Text(verbatim: subtitle)
                        .midgarFont(isCompact ? .headline : .title3)
                        .foregroundStyle(theme.secondaryLabel.color)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            if captionsTour, let front {
                MidgarPaywallTourCaption(features: hero.tourStops, front: front)
            } else if gridsFeatures, !hero.features.isEmpty {
                MidgarPaywallFeatureGrid(features: hero.features)
            } else if !hero.features.isEmpty {
                MidgarPaywallFeatureRows(
                    features: hero.features, isCompact: isCompact, front: front?.wrappedValue,
                    pick: front.map { front in { front.wrappedValue = $0.card } }
                )
            }
        }
        .frame(maxWidth: .infinity)
        .task {
            switch hero.artwork {
            case .picture(_, let load):
                picture = await load()
            case .stage(let stage):
                cards = await stage.cards()
            case .symbol, .image, nil:
                break
            }
        }
    }

    private var titleText: some View {
        Text(verbatim: hero.title)
            .midgarFont(isCompact ? .title : .largeTitle)
            .foregroundStyle(theme.label.color)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.7)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var artwork: some View {
        switch hero.artwork {
        case .symbol(let name):
            symbolArtwork(name)
        case .picture(let name, _):
            if let picture {
                pictureArtwork(picture, symbol: name)
            } else {
                symbolArtwork(name)
            }
        case .image(let image):
            image
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: isCompact ? 132 : 180)
                .clipShape(RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous))
                .accessibilityHidden(true)
        case .stage(let stage):
            stageArtwork(stage)
        case nil:
            EmptyView()
        }
    }

    /// The moving hero. Its light reaches up and out to the edges of the page and down behind the headline, and it
    /// stops drawing while it is scrolled away.
    private func stageArtwork(_ stage: MidgarPaywallStage) -> some View {
        MidgarHero(
            look: stage.look, cards: cards, pulse: pulse, celebration: celebration, front: front,
            bleed: EdgeInsets(top: theme.spacing.xl, leading: theme.spacing.l, bottom: 44, trailing: theme.spacing.l)
        )
        .frame(maxWidth: .infinity)
        .frame(height: Self.stageHeight(isCompact: isCompact, windowHeight: windowHeight, captionsTour: captionsTour, sharesTheColumn: gridsFeatures))
    }

    /// A quarter of the window in one column, so the plans keep their place on a short phone, and more beside
    /// the purchase, where the pitch has a column to itself. A tour that names its cards in one line has given up
    /// its rows above the plans, and its cards are what is read, so its hero takes some of the room they left,
    /// except in a window as short as an iPhone SE's, where that room is what keeps the prices in sight.
    /// On a television the hero gives up some height when the pitch shares its column with more than the benefits,
    /// such as the code to buy on a phone, so a two-line headline and a three-line subtitle still leave it on screen.
    static func stageHeight(isCompact: Bool, windowHeight: CGFloat, captionsTour: Bool = false, sharesTheColumn: Bool = false) -> CGFloat {
        #if os(tvOS)
        sharesTheColumn ? 192 : 300
        #else
        if isCompact, captionsTour, windowHeight >= shortestWindowForATallTour {
            return min(windowHeight * 0.3, 270)
        }
        return isCompact ? min(max(windowHeight * 0.25, 140), 230) : min(max(windowHeight * 0.3, 200), 320)
        #endif
    }

    private static let shortestWindowForATallTour: CGFloat = 700

    private func symbolArtwork(_ name: String, color: Color? = nil) -> some View {
        Image(systemName: name)
            .font(.system(size: isCompact ? 44 : 64, weight: .light))
            .foregroundStyle(color ?? theme.accent.color)
            .accessibilityHidden(true)
    }

    /// The picture the customer was stopped at, lightly blurred, with the symbol over it.
    private func pictureArtwork(_ image: Image, symbol: String) -> some View {
        ZStack {
            image
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: isCompact ? 96 : 148)
                .clipped()
            Rectangle()
                .fill(.ultraThinMaterial)
                .opacity(0.55)
            symbolArtwork(symbol, color: .white)
        }
        .frame(maxWidth: .infinity)
        .frame(height: isCompact ? 96 : 148)
        .clipShape(RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous))
        .accessibilityHidden(true)
    }
}
