#if !os(watchOS)
import SwiftUI

/// SwiftUI form of ``MidgarBugBoardEntryView``, for a sidebar, a page that wants it alone, and Apple TV, whose App Store takes no ratings. At the top of a settings list ``MidgarFeedbackCards`` has it beside the app's rating.
public struct MidgarBugBoardEntryCard {
    private let style: MidgarBugBoardEntryView.Style
    private let open: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - style: What the card stands on: green on a page, glass over a sidebar's list.
    ///   - open: What a tap does instead of opening the board, for an app that asks a grown-up first.
    public init(style: MidgarBugBoardEntryView.Style = .card, open: (@MainActor () -> Void)? = nil) {
        self.style = style
        self.open = open
    }
}

#if canImport(UIKit)
extension MidgarBugBoardEntryCard: UIViewRepresentable {
    public func makeUIView(context: Context) -> MidgarBugBoardEntryView {
        let view = MidgarBugBoardEntryView(style: style, open: open)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    public func updateUIView(_ uiView: MidgarBugBoardEntryView, context: Context) {
        uiView.opensInstead = open
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: MidgarBugBoardEntryView, context: Context) -> CGSize? {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: 0)).height)
    }
}
#else
extension MidgarBugBoardEntryCard: NSViewRepresentable {
    public func makeNSView(context: Context) -> MidgarBugBoardEntryView {
        MidgarBugBoardEntryView(style: style, open: open)
    }

    public func updateNSView(_ nsView: MidgarBugBoardEntryView, context: Context) {
        nsView.opensInstead = open
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: MidgarBugBoardEntryView, context: Context) -> CGSize? {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: nsView.height(in: width))
    }
}
#endif
#endif
