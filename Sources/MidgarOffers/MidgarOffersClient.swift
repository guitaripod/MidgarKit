import Foundation
import MidgarCore

/// Fetches an app's signed offers, opens them with the pinned keys and keeps the last good copy on disk, so the app decides what to show without waiting for the network.
///
/// The rules are those of ``MidgarConfigStore``: a document that does not verify, names another app or is older than the newest one seen is refused, and no answer at all changes nothing. Only an answer with a document in it counts as having heard from the service, since a misrouted 404 must not keep a stopped campaign alive.
actor MidgarOffersClient {
    static let documentType = "midgar-offers+jwt"
    static let shortestPause: TimeInterval = 15 * 60

    /// Published campaigns, or for a test install that asked for them the drafts as well.
    enum Channel: String, Sendable {
        case people, test
    }

    struct Answer: Sendable, Equatable {
        let document: MidgarOffersDocument?
        /// True when the service said this document is the current one.
        let isFresh: Bool
    }

    private struct Envelope: Decodable, Sendable {
        let offers: String
    }

    private let slug: String
    private let http: MidgarHTTPClient
    private let open: @Sendable (String) throws -> Data
    private let directory: URL
    private let floorDefaults: UserDefaults?
    private let now: @Sendable () -> Date
    private let logger: @Sendable (String) -> Void
    private var documents: [Channel: MidgarOffersDocument] = [:]
    private var answered: [Channel: Date] = [:]

    /// - Parameters:
    ///   - slug: The registry slug. A document for any other app is refused.
    ///   - http: The app's gateway client.
    ///   - open: Verifies a signed document and returns its payload.
    init(
        slug: String,
        http: MidgarHTTPClient,
        open: @escaping @Sendable (String) throws -> Data,
        directory: URL,
        floorDefaults: UserDefaults?,
        now: @escaping @Sendable () -> Date,
        logger: @escaping @Sendable (String) -> Void
    ) {
        self.slug = slug
        self.http = http
        self.open = open
        self.directory = directory
        self.floorDefaults = floorDefaults
        self.now = now
        self.logger = logger
    }

    /// The last good document of the channel, from disk the first time.
    func cached(_ channel: Channel) -> MidgarOffersDocument? {
        if let document = documents[channel] {
            return document
        }
        guard let jws = file(channel).read().flatMap({ String(data: $0, encoding: .utf8) }) else {
            return nil
        }
        do {
            documents[channel] = try read(jws, channel)
        } catch {
            logger("offers \(slug) cache ignored: \(Self.name(of: error))")
        }
        return documents[channel]
    }

    /// Asks the service, at most every ``shortestPause`` unless forced. Nil means it was not asked.
    func refresh(_ channel: Channel, force: Bool) async -> Answer? {
        if !force, let last = answered[channel], now().timeIntervalSince(last) < Self.shortestPause {
            return nil
        }
        let held = cached(channel)
        do throws(MidgarHTTPError) {
            let envelope: Envelope = try await http.send(MidgarRequest(
                service: "offers",
                path: channel == .test ? "\(slug)/test" : slug,
                headers: held.map { ["If-None-Match": "\"\($0.version)\""] } ?? [:]
            ))
            answered[channel] = now()
            let document = take(envelope.offers, channel)
            return Answer(document: document ?? held, isFresh: document != nil)
        } catch {
            if case .server(status: 304, _, _) = error {
                answered[channel] = now()
                return Answer(document: held, isFresh: held != nil)
            }
            if case .notFound = error {
                answered[channel] = now()
            }
            return Answer(document: held, isFresh: false)
        }
    }

    /// Accepts a document that arrived, or says why not and returns nil.
    private func take(_ jws: String, _ channel: Channel) -> MidgarOffersDocument? {
        do {
            let document = try read(jws, channel)
            documents[channel] = document
            floor(channel).raise(to: document.version)
            if !file(channel).write(Data(jws.utf8)) {
                logger("offers \(slug) cache write failed")
            }
            return document
        } catch {
            logger("offers \(slug) rejected: \(Self.name(of: error))")
            return nil
        }
    }

    private func read(_ jws: String, _ channel: Channel) throws -> MidgarOffersDocument {
        let payload = try open(jws)
        guard let document = try? JSONDecoder().decode(MidgarOffersDocument.self, from: payload) else {
            throw MidgarConfigError.malformed
        }
        guard document.app == slug else {
            throw MidgarConfigError.wrongApp
        }
        let newest = floor(channel).version
        guard document.version >= newest else {
            throw MidgarConfigError.rolledBack(version: document.version, lastGood: newest)
        }
        return document
    }

    private func file(_ channel: Channel) -> MidgarStateFile {
        let name = channel == .test ? "offers-test-\(slug)" : "offers-\(slug)"
        return MidgarStateFile(directory.appendingPathComponent("\(MidgarStateFile.safeName(name)).jws"))
    }

    private func floor(_ channel: Channel) -> MidgarConfigFloor {
        MidgarConfigFloor(defaults: floorDefaults, slug: "offers.\(channel.rawValue).\(slug)")
    }

    private static func name(of error: any Error) -> String {
        (error as? MidgarConfigError)?.logName ?? "unreadable"
    }
}
