import MidgarCore

/// The board's lines in the app's log. They say what happened, never what a person wrote.
enum MidgarBoardLog {
    static let category = MidgarLog.Category("board")

    static func info(_ message: @autoclosure () -> String) {
        MidgarLog.info(message(), category: category)
    }

    static func error(_ message: @autoclosure () -> String) {
        MidgarLog.error(message(), category: category)
    }
}
