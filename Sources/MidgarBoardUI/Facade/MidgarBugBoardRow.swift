#if !os(watchOS)
import SwiftUI

/// The board's row for a settings list built with SwiftUI: it opens the board and says so when there is an answer. A UIKit or AppKit screen takes ``MidgarBugBoard/settingsRow()``.
public struct MidgarBugBoardRow: View {
    @State private var detail = MidgarBugBoard.detail

    public init() {}

    public var body: some View {
        Button {
            MidgarBugBoard.open()
        } label: {
            LabeledContent {
                if let detail {
                    Text(detail)
                }
            } label: {
                Label(MidgarBugBoard.title, systemImage: MidgarBugBoard.symbolName)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: MidgarBugBoard.didChange)) { _ in
            detail = MidgarBugBoard.detail
        }
    }
}
#endif
