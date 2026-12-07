import Foundation
#if canImport(Darwin)
import Darwin
import MachO
#endif

/// The Objective-C exception that ended a run: its name when it is a plain identifier, the frames it was thrown from as `[binary, UUID, offset, in the app or not]`, and when it was thrown. Its message, format string and arguments are never read.
struct MidgarThrowSnapshot: Sendable, Equatable, Codable {
    var name: String?
    var frames: [MidgarCrashFrame]
    var at: Date
}

/// Keeps where an uncaught Objective-C exception was thrown, so the crash card made from the system's report in a later launch can say it.
///
/// MetricKit reports such a crash from the thread that aborted, after the runtime unwound it: when a framework catches the exception and throws it again (Auto Layout's engine does, around every constraint pass), the stack it reports starts at the rethrow and holds no frame of the code that threw. The exception itself still carries the addresses of its first throw, and the uncaught-exception handler reads them before the process ends.
enum MidgarThrow {
    static let maximumFrames = 64
    static let maximumAge: TimeInterval = 7 * 86_400

    /// Installs the uncaught-exception handler once, after whatever handler the app set before, which still runs. Signals call it at every app launch while usage counts are on; it does nothing where there is no Objective-C runtime.
    static func install(appBinaries: Set<String>) {
        #if canImport(ObjectiveC)
        MidgarThrowStore.shared.install(appBinaries: appBinaries)
        #endif
    }

    /// The throw the run before this one left, when it is younger than a week.
    static func previousRun(now: Date = Date()) -> MidgarThrowSnapshot? {
        MidgarThrowStore.shared.previous(now: now)
    }

    /// Removes the file once a crash card has taken the throw, or when usage counts are off.
    static func forget() {
        MidgarThrowStore.shared.clear()
    }

    /// The frames of a list of return addresses, nearest the throw first: each address's binary by name, the binary's UUID and the address's distance from the binary's header, which is what MetricKit calls the offset into its text segment. An address in no loaded image, or in an image without a UUID, is left out.
    static func frames(of addresses: [UInt], appBinaries: Set<String>) -> [MidgarCrashFrame] {
        #if canImport(Darwin)
        return addresses.prefix(maximumFrames).compactMap { frame(at: $0, appBinaries: appBinaries) }
        #else
        return []
        #endif
    }

    #if canImport(Darwin)
    private static func frame(at address: UInt, appBinaries: Set<String>) -> MidgarCrashFrame? {
        guard let pointer = UnsafeRawPointer(bitPattern: address) else {
            return nil
        }
        var info = Dl_info()
        guard dladdr(pointer, &info) != 0, let base = info.dli_fbase, let path = info.dli_fname,
              let uuid = imageUUID(base.assumingMemoryBound(to: mach_header.self))
        else {
            return nil
        }
        let offset = Int(address) - Int(bitPattern: base)
        guard offset >= 0, offset <= 1 << 40 else {
            return nil
        }
        let name = URL(fileURLWithPath: String(cString: path)).lastPathComponent
        return MidgarCrashFrame(binary: cleanBinary(name), uuid: uuid, offset: offset, inApp: appBinaries.contains(name))
    }

    /// The `LC_UUID` of a loaded 64-bit image, in the form MetricKit writes it.
    private static func imageUUID(_ header: UnsafePointer<mach_header>) -> String? {
        guard header.pointee.magic == MH_MAGIC_64 else {
            return nil
        }
        var command = UnsafeRawPointer(header).advanced(by: MemoryLayout<mach_header_64>.size)
        for _ in 0..<header.pointee.ncmds {
            let load = command.load(as: load_command.self)
            if load.cmd == UInt32(LC_UUID) {
                let bytes = command.load(as: uuid_command.self).uuid
                return UUID(uuid: bytes).uuidString
            }
            command = command.advanced(by: Int(load.cmdsize))
        }
        return nil
    }
    #endif

    /// A binary's name with only the characters the server takes, cut to 64, or `unknown`.
    private static func cleanBinary(_ name: String) -> String {
        let kept = String(name.unicodeScalars.filter { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || "_.+ -".unicodeScalars.contains($0)) }.prefix(64))
        return kept.isEmpty ? "unknown" : kept
    }

    /// An exception name that is a plain identifier, or nil.
    static func cleanName(_ name: String) -> String? {
        name.range(of: #"^[A-Za-z_][A-Za-z0-9_.]{0,79}$"#, options: .regularExpression) == nil ? nil : name
    }
}

/// The throw's file and the handler that writes it. The file is written only from the handler, as the process ends, and read once when this run starts, before anything can write it again. The lock guards the binaries the handler marks as the app's, which is what makes the unchecked conformance sound.
final class MidgarThrowStore: @unchecked Sendable {
    static let shared = MidgarThrowStore(fileURL: MidgarSignalsStore.defaultDirectory.appendingPathComponent("throw.json"))

    #if canImport(ObjectiveC)
    nonisolated(unsafe) private static var earlierHandler: (@convention(c) (NSException) -> Void)?
    #endif

    private let fileURL: URL
    private let lock = NSLock()
    private var appBinaries: Set<String> = []
    private var installed = false
    private let loaded: MidgarThrowSnapshot?

    init(fileURL: URL) {
        self.fileURL = fileURL
        loaded = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode(MidgarThrowSnapshot.self, from: $0) }
    }

    func previous(now: Date) -> MidgarThrowSnapshot? {
        guard let loaded, now.timeIntervalSince(loaded.at) <= MidgarThrow.maximumAge else {
            return nil
        }
        return loaded
    }

    func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }

    /// Writes the throw now, on the thread that is about to end the process, so nothing waits for a queue that will never run.
    func write(_ snapshot: MidgarThrowSnapshot) {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(snapshot).write(to: fileURL, options: .atomic)
    }

    #if canImport(ObjectiveC)
    func install(appBinaries binaries: Set<String>) {
        let first = lock.withLock {
            appBinaries = binaries
            defer { installed = true }
            return !installed
        }
        guard first else {
            return
        }
        Self.earlierHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            MidgarThrowStore.shared.record(exception)
            MidgarThrowStore.earlierHandler?(exception)
        }
    }

    /// Keeps the exception's name and first-throw frames while usage counts are on.
    func record(_ exception: NSException) {
        guard MidgarSignals.isEnabled else {
            return
        }
        let binaries = lock.withLock { appBinaries }
        let addresses = exception.callStackReturnAddresses.map(\.uintValue)
        let frames = MidgarThrow.frames(of: addresses, appBinaries: binaries)
        guard !frames.isEmpty else {
            return
        }
        write(MidgarThrowSnapshot(name: MidgarThrow.cleanName(exception.name.rawValue), frames: frames, at: Date()))
    }
    #endif
}
