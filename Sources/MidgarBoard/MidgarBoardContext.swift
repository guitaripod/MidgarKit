import Foundation

/// The facts about the app and the device that go along with a report, so that nobody has to be asked for them. The person can read every one of them before sending, and the conversation shows what went along.
///
/// A fact the device does not have is left out. Nothing here names the person or the device: the model is the kind of device, not the one.
public struct MidgarBoardContext: Codable, Sendable, Hashable {
    public var version: String?
    public var build: String?
    public var channel: MidgarBoardChannel?
    public var system: String?
    public var device: String?
    /// The language the app speaks to the person.
    public var language: String?
    public var textSize: String?
    /// The accessibility features in use, such as `voiceover`.
    public var assists: [String]?
    public var connection: String?
    public var lowPower: Bool?
    /// What the person bought, in the app's own word for it.
    public var plan: String?
    /// The fingerprint of the crash the person came from.
    public var crash: String?
    public var starter: MidgarBoardStarter?
    public var from: MidgarBoardDoor?

    public init(
        version: String? = nil,
        build: String? = nil,
        channel: MidgarBoardChannel? = nil,
        system: String? = nil,
        device: String? = nil,
        language: String? = nil,
        textSize: String? = nil,
        assists: [String]? = nil,
        connection: String? = nil,
        lowPower: Bool? = nil,
        plan: String? = nil,
        crash: String? = nil,
        starter: MidgarBoardStarter? = nil,
        from: MidgarBoardDoor? = nil
    ) {
        self.version = version
        self.build = build
        self.channel = channel
        self.system = system
        self.device = device
        self.language = language
        self.textSize = textSize
        self.assists = assists
        self.connection = connection
        self.lowPower = lowPower
        self.plan = plan
        self.crash = crash
        self.starter = starter
        self.from = from
    }

    /// What a Kids app sends: the app's version and the system it runs on, and nothing else.
    var forKids: MidgarBoardContext {
        MidgarBoardContext(version: version, build: build, channel: channel, system: system)
    }
}
