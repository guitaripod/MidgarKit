import Foundation
import MidgarBoard
import MidgarCore
import MidgarUI

/// The bug board: where the people who use an app tell me what goes wrong, in their own words, and hear back. An app installs it once at launch and puts ``settingsRow()`` into its settings, and has everything else with it: the question after a screenshot, the Home Screen quick action, the item in the Mac's Help menu, and a banner when I answered.
///
/// ```swift
/// MidgarBugBoard.install(client: account, plan: { await store.purchaseSummary })
/// ```
///
/// An app that is not connected to Midgar's services, such as one under test, does not install it; every way in then leads to an email.
@MainActor
public enum MidgarBugBoard {
    /// Posted on the main thread whenever ``unread`` may have changed.
    public nonisolated static let didChange = Notification.Name("MidgarBugBoardDidChange")

    /// What the board knows, for a screen of the app's own. Nil until it is installed.
    public private(set) static var model: MidgarBoardModel?
    private(set) static var wording = MidgarBoardConfiguration.Wording.bug
    private(set) static var privacyPolicy: URL?

    /// Installs the board. Call it once at launch, after the app's Midgar ID is set up. Called on the main thread, as an app's launch is, the board is there when this returns.
    /// - Parameters:
    ///   - client: The app's client whose requests carry the Midgar ID, the one its account and purchases use.
    ///   - name: What the app calls itself, where the name under its icon is only short for it.
    ///   - audience: `.grownUps` for a Kids Category app, which opens the board only behind its parental gate. That board takes words only and never speaks up by itself.
    ///   - wording: What the board calls the thing people report.
    ///   - privacyPolicy: The app's privacy policy; the one on midgarcorp.cc unless another is given.
    ///   - plan: What the person bought, asked whenever the board opens: the store's `purchaseSummary`, or the app's own word for it.
    public nonisolated static func install(
        client: MidgarHTTPClient,
        name: String? = nil,
        audience: MidgarBoardConfiguration.Audience = .everyone,
        wording: MidgarBoardConfiguration.Wording = .bug,
        privacyPolicy: URL? = nil,
        plan: @escaping @MainActor @Sendable () async -> String? = { nil }
    ) {
        let configuration = MidgarBoardConfiguration(client: client, name: name, audience: audience, wording: wording, plan: plan)
        let policy = privacyPolicy ?? URL(string: "https://midgarcorp.cc/legal/\(client.appID)/privacy")
        guard Thread.isMainThread else {
            Task { @MainActor in install(MidgarBoardModel(configuration: configuration), privacyPolicy: policy) }
            return
        }
        MainActor.assumeIsolated {
            install(MidgarBoardModel(configuration: configuration), privacyPolicy: policy)
        }
    }

    static func install(_ model: MidgarBoardModel, privacyPolicy: URL?) {
        guard self.model == nil else {
            return
        }
        self.model = model
        self.privacyPolicy = privacyPolicy
        wording = model.configuration.wording
        model.start()
        model.observe(BoardAttendant.shared) {
            tellChange()
            BoardAttendant.shared.tellNews()
        }
        BoardAttendant.shared.attend(to: model)
        tellChange()
    }

    private static func tellChange() {
        NotificationCenter.default.post(name: didChange, object: nil)
        NotificationCenter.default.post(name: MidgarSettingsRow.detailDidChange, object: nil)
    }

    /// What the way in is called: Report a Bug, or Report a Problem.
    public static var title: String {
        BoardVoice.wayIn(wording)
    }

    /// The SF Symbol beside ``title``.
    public static var symbolName: String {
        BoardVoice.outline(wording)
    }

    /// A line about what the board is for, for a row with room under its ``title``.
    public static var invitation: String {
        BoardVoice.intro(model?.configuration.audience ?? .everyone, app: appName)
    }

    private static var appName: String {
        model?.configuration.appName ?? BoardVoice.nameUnderIcon
    }

    /// How many conversations have an answer the person has not seen.
    public static var unread: Int {
        model?.unread ?? 0
    }

    /// What stands beside ``title`` while there is an answer the person has not seen.
    public static var detail: String? {
        unread > 0 ? BoardStrings.answered : nil
    }

    #if !os(watchOS)
    /// The row for the app's settings, for its help or support section. It says so when there is an answer.
    public static func settingsRow() -> MidgarSettingsRow {
        MidgarSettingsRow(
            id: "midgar.board",
            title: title,
            systemImage: symbolName,
            kind: .action { open() },
            showsDisclosure: true,
            detailProvider: { detail ?? "" }
        )
    }
    #endif

    /// The email for when there is no board.
    static var letter: URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = MidgarSupport.address
        parts.queryItems = [URLQueryItem(name: "subject", value: appName)]
        return parts.url
    }
}
