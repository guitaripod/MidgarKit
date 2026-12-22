import Foundation
#if canImport(OSLog)
import OSLog
#endif

/// The one file and os.Logger logger every Midgar app uses.
///
/// Call ``configure(subsystem:fileName:maxBytes:keepFiles:)`` once at launch. Each call goes to `os.Logger` and appends one line to `Library/Logs/<fileName>` in the app container (`Library/Caches/Logs/<fileName>` on tvOS, which allows no other writable Library folder), the path `devicectl device copy from` reads in the ios-device-logs workflow. File lines are written on a serial utility queue in call order, and ``flush()`` runs automatically when the app backgrounds or terminates.
public enum MidgarLog {
    private static let state = LogState()

    /// Sets the subsystem, log file and rotation policy. Call once at launch; a later call replaces the earlier configuration.
    public static func configure(
        subsystem: String = Bundle.main.bundleIdentifier ?? "app.midgar",
        fileName: String = "app.log",
        maxBytes: UInt64 = 2 * 1024 * 1024,
        keepFiles: Int = 3
    ) {
        install(LogConfiguration(
            subsystem: subsystem,
            directory: LogConfiguration.standardDirectory,
            fileName: fileName,
            maxBytes: maxBytes,
            keepFiles: keepFiles
        ))
    }

    /// Verbose detail for development. Written without an immediate disk sync.
    public static func debug(_ message: String, category: Category = .general) {
        record(.debug, message, category: category)
    }

    /// Routine progress worth keeping in a field log.
    public static func info(_ message: String, category: Category = .general) {
        record(.info, message, category: category)
    }

    /// A noteworthy event that is not a failure. ``AppLogger`` maps its warnings here.
    public static func notice(_ message: String, category: Category = .general) {
        record(.notice, message, category: category)
    }

    /// A failure the user or support may need to see.
    public static func error(_ message: String, category: Category = .general) {
        record(.error, message, category: category)
    }

    /// A failure the person ran into: written to the log as an error, noted as ``MidgarFriction`` so no review is asked while it stings, and counted once a day for this install as `error.hit`, by what failed and why, both from fixed lists. The message stays in the log on the device and is never sent.
    ///
    /// Pass `felt: false` for work nobody asked for that failed out of sight, such as a refresh the app makes by itself: it is written and counted all the same, but it soured nothing, so it holds no review ask back.
    public static func failure(
        _ domain: MidgarSignal.FaultDomain, _ code: MidgarSignal.FaultCode, _ message: String, category: Category = .general, felt: Bool = true
    ) {
        record(.error, "\(domain.rawValue) \(code.rawValue): \(message)", category: category)
        if felt {
            MidgarFriction.note(.failure, domain: domain)
        }
        Task {
            await MidgarSignals.shared?.send(.errorHit(domain: domain, code: code))
        }
    }

    /// An unrecoverable failure, written before the app is likely to stop.
    public static func fault(_ message: String, category: Category = .general) {
        record(.fault, message, category: category)
    }

    /// Waits until every line logged so far is written and synced to disk.
    public static func flush() {
        currentRuntime().writer.flush()
    }

    /// The log files that exist now, newest first: the current file, then its archives.
    public static var logFileURLs: [URL] {
        currentRuntime().writer.existingFileURLs()
    }

    /// Masks bearer tokens, email addresses, hex strings of 32 or more characters and base64 strings of 40 or more characters that contain a digit or a symbol. Every logged message passes through this before it is written.
    public static func redacting(_ text: String) -> String {
        LogRedactor.redact(text)
    }

    /// Replaces the process-wide runtime and flushes the one it replaces.
    static func install(_ configuration: LogConfiguration) {
        _ = lifecycleObservers
        state.replace(with: LogRuntime(configuration: configuration))?.writer.flush()
    }

    private static func currentRuntime() -> LogRuntime {
        _ = lifecycleObservers
        return state.current { LogRuntime(configuration: .standard) }
    }

    private static func record(_ level: Level, _ message: String, category: Category) {
        let runtime = currentRuntime()
        let safeMessage = redacting(message)
        emitToOSLog(level, safeMessage, subsystem: runtime.subsystem, category: category.rawValue)
        runtime.writer.append(LogRecord(
            date: Date(),
            level: level,
            category: category.rawValue,
            message: safeMessage
        ))
    }

    /// Sends the line to os.Logger with public privacy, because the redacted message is already safe to show.
    private static func emitToOSLog(_ level: Level, _ message: String, subsystem: String, category: String) {
        #if canImport(OSLog)
        Logger(subsystem: subsystem, category: category).log(level: level.osLogType, "\(message, privacy: .public)")
        #endif
    }

    /// Syncs the log when the app leaves the foreground and when it terminates. Leaving the foreground only queues the sync, since these notifications arrive on the main thread and a wait there behind a throttled write is a hang; termination waits, as the process ends right after.
    private static let lifecycleObservers: Void = {
        for name in backgroundNotifications {
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                currentRuntime().writer.flushWithoutWaiting()
            }
        }
        for name in terminationNotifications {
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                MidgarLog.flush()
            }
        }
    }()

    /// The notifications for leaving the foreground, named by their raw values so MidgarCore never imports a UI framework.
    private static var backgroundNotifications: [Notification.Name] {
        #if os(macOS)
        [Notification.Name("NSApplicationDidResignActiveNotification")]
        #elseif os(iOS) || os(tvOS) || os(visionOS)
        [Notification.Name("UIApplicationDidEnterBackgroundNotification")]
        #else
        []
        #endif
    }

    /// The termination notifications, named by their raw values so MidgarCore never imports a UI framework.
    private static var terminationNotifications: [Notification.Name] {
        #if os(macOS)
        [Notification.Name("NSApplicationWillTerminateNotification")]
        #elseif os(iOS) || os(tvOS) || os(visionOS)
        [Notification.Name("UIApplicationWillTerminateNotification")]
        #else
        []
        #endif
    }
}
