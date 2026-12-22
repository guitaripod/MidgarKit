import Foundation

extension MidgarSignals {
    /// The instance ``configure(configuration:config:directory:appVersion:)`` made, or nil until the host app configures signals. Code that records events on the host's behalf, such as the portal, does nothing while this is nil.
    public static var shared: MidgarSignals? {
        MidgarSignalsRegistry.current
    }

    /// The registry slug of the app, as given to ``configure(configuration:config:directory:appVersion:)``, or nil until the host app configures signals. A screen that shows what this app sends or its public numbers reads it.
    public static var appID: String? {
        shared?.appID
    }

    /// Whether usage counts are sent, for the app's settings screen: the choice of the ``shared`` instance, on until the person turns it off, and on while signals are not configured. Setting it does nothing until they are. See ``isEnabled``.
    public static var isEnabled: Bool {
        get { shared?.isEnabled ?? true }
        set { shared?.setEnabled(newValue) }
    }

    /// Creates the app's signals client and makes it ``shared``. Call it once at launch, before the app is in front (in `didFinishLaunching` or the app's `init`); a later call replaces the earlier instance, whose saved events the new one reads from the same file. From then on it follows the app by itself: it counts the install active each time the app comes to the front and sends what is queued when it leaves (``followForeground()``).
    @discardableResult
    public static func configure(
        configuration: MidgarHTTPConfiguration,
        config: @escaping @Sendable () -> MidgarConfig = { MidgarConfig() },
        directory: URL? = nil,
        appVersion: String? = nil
    ) -> MidgarSignals {
        let signals = MidgarSignals(
            configuration: configuration,
            config: config,
            directory: directory,
            appVersion: appVersion
        )
        MidgarSignalsRegistry.install(signals)
        signals.followForeground()
        Task { await signals.startDiagnostics() }
        return signals
    }
}

/// The process-wide instance. The lock guards the one field, which is what makes the unchecked conformance sound.
final class MidgarSignalsRegistry: @unchecked Sendable {
    private static let shared = MidgarSignalsRegistry()

    private let lock = NSLock()
    private var instance: MidgarSignals?

    static var current: MidgarSignals? {
        shared.lock.withLock { shared.instance }
    }

    static func install(_ signals: MidgarSignals?) {
        shared.lock.withLock { shared.instance = signals }
    }
}
