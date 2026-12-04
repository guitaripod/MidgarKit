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

    @Environment(\.midgarTheme) private var theme
    @State private var picture: Image?
    @State private var cards: [MidgarHeroCard] = []
    @State private var stageIsOutOfSight = false
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = MidgarPaywallPitch.baseIconWidth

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
            if !hero.features.isEmpty {
                features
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
            look: stage.look, cards: cards, pulse: pulse, celebration: celebration,
            bleed: EdgeInsets(top: theme.spacing.xl, leading: theme.spacing.l, bottom: 44, trailing: theme.spacing.l),
            isOutOfSight: stageIsOutOfSight
        )
        .frame(maxWidth: .infinity)
        .frame(height: Self.stageHeight(isCompact: isCompact, windowHeight: windowHeight))
        .modifier(MidgarSightWatch(isOutOfSight: $stageIsOutOfSight))
    }

    /// A quarter of the window in one column, so the plans keep their place on a short phone, and more beside
    /// the purchase, where the pitch has a column to itself.
    static func stageHeight(isCompact: Bool, windowHeight: CGFloat) -> CGFloat {
        #if os(tvOS)
        300
        #else
        isCompact ? min(max(windowHeight * 0.25, 140), 230) : min(max(windowHeight * 0.3, 200), 320)
        #endif
    }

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

    private static var baseIconWidth: CGFloat {
        #if os(tvOS)
        56
        #else
        34
        #endif
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: isCompact ? theme.spacing.s : theme.spacing.m) {
            ForEach(hero.features) { feature in
                HStack(alignment: .firstTextBaseline, spacing: theme.spacing.m) {
                    Image(systemName: feature.symbol)
                        .foregroundStyle(theme.accent.color)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: theme.spacing.xxs) {
                        Text(verbatim: feature.title)
                            .midgarFont(.body)
                            .foregroundStyle(theme.label.color)
                        if let detail = feature.detail {
                            Text(verbatim: detail)
                                .midgarFont(.subheadline)
                                .foregroundStyle(theme.secondaryLabel.color)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: Self.featuresWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private static var featuresWidth: CGFloat {
        #if os(tvOS)
        820
        #else
        480
        #endif
    }
}

/// Tells a view when it has scrolled out of sight, where the system can say so.
@available(iOS 17.0, macOS 14.0, tvOS 17.0, visionOS 1.0, *)
private struct MidgarSightWatch: ViewModifier {
    @Binding var isOutOfSight: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, macOS 15.0, tvOS 18.0, visionOS 2.0, *) {
            content.onScrollVisibilityChange(threshold: 0.02) { isVisible in
                isOutOfSight = !isVisible
            }
        } else {
            content
        }
    }
}
