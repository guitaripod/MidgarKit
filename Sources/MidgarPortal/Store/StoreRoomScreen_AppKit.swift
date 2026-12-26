#if canImport(AppKit) && !canImport(UIKit)
import AppKit
import MidgarOffers
import MidgarStage
import SwiftUI

/// The store on the Mac: the owner's ring stands still at the side while the shelves scroll, or lies above them in a narrow window.
struct StoreRoomScreen: View {
    let room: StoreRoom
    let onWish: (StoreRoomWish) -> Void
    let onSeen: (StoreRoom.Card) -> Void

    private static let wide: CGFloat = 620
    private static let ringSide: CGFloat = 300

    var body: some View {
        GeometryReader { proxy in
            if let passes = room.passes, proxy.size.width >= Self.wide, !shelves.isEmpty {
                HStack(alignment: .top, spacing: 24) {
                    StorePassesPanel(passes: passes, height: min(320, proxy.size.height * 0.46), onWish: onWish)
                        .frame(width: Self.ringSide)
                    ScrollView { goods }
                }
                .padding(.leading, 20)
            } else {
                ScrollView {
                    VStack(spacing: 28) {
                        if let passes = room.passes {
                            StorePassesPanel(passes: passes, height: min(280, proxy.size.height * 0.4), onWish: onWish)
                                .padding(.trailing, 20)
                        }
                        goods
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, 20)
                }
            }
        }
    }

    private var shelves: [(title: String, cards: [StoreRoom.Card])] {
        [(StoreStrings.forYou, room.forYou), (StoreStrings.gifts, room.gifts), (StoreStrings.things, room.things)].filter { !$0.1.isEmpty }
    }

    private var goods: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(shelves, id: \.title) { shelf in
                Text(shelf.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, shelf.title == shelves.first?.title ? 0 : 16)
                ForEach(shelf.cards) { card in
                    StoreCard(card: card) {
                        switch card.goods {
                        case .offer(let offer): onWish(.offer(offer))
                        case .app(let app): onWish(.app(app))
                        }
                    }
                    .onAppear { onSeen(card) }
                }
            }
        }
        .padding(.top, 8)
        .padding(.trailing, 20)
        .padding(.bottom, 24)
    }
}

/// One thing on a shelf. All of it is one button.
private struct StoreCard: View {
    let card: StoreRoom.Card
    let action: () -> Void
    @State private var isHovered = false

    private static let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                picture
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 14) {
                        emblem
                        VStack(alignment: .leading, spacing: 4) {
                            Text(card.title)
                                .font(.system(size: 18, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                            Text(card.body)
                                .font(.system(size: 14, weight: .regular, design: .rounded))
                                .foregroundStyle(.white.opacity(0.76))
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(alignment: .center, spacing: 12) {
                        cost
                        Spacer(minLength: 0)
                        StorePillLabel(title: card.action, tint: card.tint)
                    }
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(card.tint.darkened(0.45).withAlpha(0.95)), Color(card.tint.darkened(0.78).withAlpha(0.95))], startPoint: .topLeading, endPoint: .bottomTrailing))
            .clipShape(Self.shape)
            .overlay(Self.shape.strokeBorder(Color(card.tint.lightened(0.3).withAlpha(isHovered ? 0.7 : 0.35)), lineWidth: 1))
            .contentShape(Self.shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(card.spoken)
        .accessibilityAction(.default, action)
    }

    @ViewBuilder
    private var emblem: some View {
        switch card.goods {
        case .app(let app):
            YourMidgarIcon(app: app, size: 52)
        case .offer(let offer):
            RoundedRectangle(cornerRadius: 52 * 0.225, style: .continuous)
                .fill(Color(card.tint))
                .frame(width: 52, height: 52)
                .overlay {
                    Image(systemName: NSImage(systemSymbolName: offer.look.symbol, accessibilityDescription: nil) == nil ? "sparkles" : offer.look.symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(card.tint.isPale ? Color(white: 0.05) : .white)
                }
        }
    }

    @ViewBuilder
    private var picture: some View {
        if case .offer(let offer) = card.goods, let url = offer.look.art.first {
            StorePicture(url: url)
        }
    }

    private var cost: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let price = card.price {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(price)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    if let regular = card.regular {
                        Text(regular)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .strikethrough()
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
            if let stars = card.stars {
                Label(stars, systemImage: "star.fill")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(PortalColor(r: 1, g: 0.8, b: 0.25)))
            }
            if let detail = card.detail {
                Text(detail)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .monospacedDigit()
    }
}

/// A campaign's own picture above its words, for a thing that has to be seen.
private struct StorePicture: View {
    let url: URL
    @State private var image: MidgarImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let image {
                Color.clear
                    .aspectRatio(2, contentMode: .fit)
                    .overlay(Image(midgar: image).resizable().scaledToFill())
                    .clipped()
            }
        }
        .task(id: url) { image = await midgarLoadImage(url, maxPixel: 560, scale: displayScale) }
    }
}

/// The lit capsule that says what a tap does, in letters that can be read on its colour.
struct StorePillLabel: View {
    let title: String
    let tint: PortalColor
    var isWide = false

    var body: some View {
        Text(title)
            .font(.system(size: 14, weight: .heavy, design: .rounded))
            .foregroundStyle(tint.isPale ? Color(white: 0.05) : .white)
            .padding(.horizontal, 18)
            .padding(.vertical, isWide ? 12 : 9)
            .frame(maxWidth: isWide ? .infinity : nil)
            .background(Capsule().fill(Color(tint)))
            .contentShape(Capsule())
    }
}

/// The owner's ring with what it says in words, the apps a friend can earn them, and the button for what comes next.
private struct StorePassesPanel: View {
    let passes: StoreRoom.Passes
    let height: CGFloat
    let onWish: (StoreRoomWish) -> Void

    var body: some View {
        VStack(spacing: 6) {
            if #available(macOS 14.0, *) {
                PassRing(look: passes.ring)
                    .frame(height: height)
                    .contentShape(Rectangle())
                    .onTapGesture { onWish(.passes) }
                    .accessibilityHidden(true)
            }
            Text(passes.headline)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
            if let note = passes.note {
                Text(note)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.62))
            }
            BalancedLines {
                Text(passes.body)
                    .font(.system(size: 14, weight: .regular, design: .rounded))
                    .foregroundStyle(.white.opacity(0.74))
            }
            .padding(.top, 4)
            HStack(spacing: 8) {
                ForEach(passes.rewards.prefix(7)) { YourMidgarIcon(app: $0, size: 32) }
            }
            .padding(.top, 10)
            if let action = passes.action {
                Button {
                    onWish(.nextPass)
                } label: {
                    StorePillLabel(title: action, tint: PortalColor(r: passes.ring.own.red, g: passes.ring.own.green, b: passes.ring.own.blue), isWide: true)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// Gives a text the narrowest width that takes no more lines than the whole width does, so its last line is about as long as the others.
struct BalancedLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first, let most = proposal.width, most > 1, most < .infinity else {
            return subviews.first?.sizeThatFits(proposal) ?? .zero
        }
        let tallest = text.sizeThatFits(ProposedViewSize(width: most, height: nil)).height + 0.5
        var narrow = most / 2, wide = most
        while wide - narrow > 2 {
            let middle = (narrow + wide) / 2
            if text.sizeThatFits(ProposedViewSize(width: middle, height: nil)).height <= tallest { wide = middle } else { narrow = middle }
        }
        return text.sizeThatFits(ProposedViewSize(width: wide, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// The ring in a SwiftUI page of the Mac.
@available(macOS 14.0, *)
struct PassRing: NSViewRepresentable {
    let look: MidgarRingLook
    /// Goes up by one for every lap of light that is to run round.
    var laps = 0

    final class Coordinator {
        var laps = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MidgarRingView {
        context.coordinator.laps = laps
        return MidgarRingView(label: "Mac ring", look: look)
    }

    func updateNSView(_ view: MidgarRingView, context: Context) {
        if view.look != look { view.look = look }
        guard context.coordinator.laps != laps else { return }
        context.coordinator.laps = laps
        view.pulse()
    }
}
#endif
