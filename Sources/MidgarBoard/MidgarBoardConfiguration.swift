import Foundation
import MidgarCore

/// What an app tells the bug board about itself, once.
public struct MidgarBoardConfiguration: Sendable {
    /// Who writes on this board.
    public enum Audience: Sendable {
        case everyone
        /// A Kids Category app: its board is for the grown-up behind the parental gate. It takes words only, sends nothing but the app's version and the system, never speaks up by itself, and no model reads it.
        case grownUps
    }

    /// What the board calls the thing people report.
    public enum Wording: Sendable {
        case bug
        /// For an app in which a bug is an insect.
        case problem
    }

    public let client: MidgarHTTPClient
    /// What the app calls itself; nil where that is the name under its icon.
    public let name: String?
    public let audience: Audience
    public let wording: Wording
    /// What the person bought, in the app's own words, such as `pro`; `lapsed` when it has ended. It goes along with a report, because many reports are about it.
    public let plan: @MainActor @Sendable () async -> String?

    /// - Parameters:
    ///   - client: The app's client whose requests carry the Midgar ID, the one its account and purchases use.
    ///   - plan: Asked when a report is sent.
    public init(
        client: MidgarHTTPClient,
        name: String? = nil,
        audience: Audience = .everyone,
        wording: Wording = .bug,
        plan: @escaping @MainActor @Sendable () async -> String? = { nil }
    ) {
        self.client = client
        self.name = name
        self.audience = audience
        self.wording = wording
        self.plan = plan
    }
}

/// What the board needs from the world around it, so that tests can stand in for the device, the App Store and the clock.
struct MidgarBoardSurroundings: Sendable {
    /// The facts of this device and app right now, without how the person came or what they bought.
    var facts: @MainActor @Sendable () async -> MidgarBoardContext
    /// The language the app speaks to the person.
    var language: String?
    /// The version of the app that runs.
    var version: String?
    /// Reads a report on the device, or answers nil where no model may or can.
    var read: @Sendable (_ text: String) async -> MidgarBoardFacts?
    /// Puts a text into another language on the device, or answers nil when it is in that language already or cannot be.
    var translate: @Sendable (_ text: String, _ language: String) async -> String?
    /// Makes a picture small enough to send and takes out where and when it was taken.
    var prepare: @Sendable (Data) async -> MidgarBoardPreparedPicture?
    /// The version the App Store offers and its page.
    var listing: @Sendable () async -> MidgarAppStoreLookup.Listing?
    var isOnline: @Sendable () -> Bool
    /// Yields each time the device gets a connection back.
    var connections: @Sendable () -> AsyncStream<Void>
    /// Yields each time the names of days change.
    var days: @Sendable () -> AsyncStream<Void>
    var now: @Sendable () -> Date = { Date() }
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
}

/// A picture ready to be sent.
struct MidgarBoardPreparedPicture: Sendable, Equatable {
    let data: Data
    let width: Int
    let height: Int
}
