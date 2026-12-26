#if !os(watchOS) && !os(tvOS)
import SwiftUI

/// SwiftUI form of ``MidgarFeedbackView``. Place it right under the Midgar portal's card at the top of a settings list.
public struct MidgarFeedbackCards {
    private let appStoreID: String
    private let openBoard: (@MainActor () -> Void)?
    private let openRating: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - appStoreID: The app's numeric App Store id.
    ///   - openBoard: What a tap on the board's card does instead of opening the board, for an app that asks a grown-up first.
    ///   - openRating: What a tap on the rating does instead of opening the App Store, for the same app.
    public init(appStoreID: String, openBoard: (@MainActor () -> Void)? = nil, openRating: (@MainActor () -> Void)? = nil) {
        self.appStoreID = appStoreID
        self.openBoard = openBoard
        self.openRating = openRating
    }

    @MainActor
    private func make() -> MidgarFeedbackView {
        MidgarFeedbackView(appStoreID: appStoreID, openBoard: openBoard, openRating: openRating)
    }

    @MainActor
    private func update(_ view: MidgarFeedbackView) {
        view.board.opensInstead = openBoard
        view.rating.opensInstead = openRating
    }
}

#if canImport(UIKit)
extension MidgarFeedbackCards: UIViewRepresentable {
    public func makeUIView(context: Context) -> MidgarFeedbackView {
        let view = make()
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    public func updateUIView(_ uiView: MidgarFeedbackView, context: Context) {
        update(uiView)
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: MidgarFeedbackView, context: Context) -> CGSize? {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: uiView.sizeThatFits(CGSize(width: width, height: 0)).height)
    }
}
#else
extension MidgarFeedbackCards: NSViewRepresentable {
    public func makeNSView(context: Context) -> MidgarFeedbackView {
        make()
    }

    public func updateNSView(_ nsView: MidgarFeedbackView, context: Context) {
        update(nsView)
    }

    public func sizeThatFits(_ proposal: ProposedViewSize, nsView: MidgarFeedbackView, context: Context) -> CGSize? {
        let width = proposal.width ?? 360
        return CGSize(width: width, height: nsView.height(in: width))
    }
}
#endif
#endif
