import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import MidgarCore
@testable import MidgarOffers

let testDay = "2026-12-26"
/// Noon of ``testDay`` in the zone the tests live in.
let testNow = Date(timeIntervalSince1970: 1_798_279_200)

/// The products of the pretend app.
enum Goods {
    static let shelf = "cc.midgarcorp.flaccy.shelf.pro.winter"
    static let regular = "cc.midgarcorp.flaccy.pro.lifetime"
    static let gift = "cc.midgarcorp.flaccy.gift.pro"

    static func quote(_ product: String, _ price: Decimal, currency: String = "EUR") -> MidgarOfferQuote {
        MidgarOfferQuote(productID: product, price: price, displayPrice: "€\(price)", currencyCode: currency)
    }

    static let prices = [shelf: quote(shelf, 2), regular: quote(regular, 3), gift: quote(gift, 1)]
}

/// A campaign as the service would sign it, with the given parts replaced.
func campaignJSON(_ id: String = "winter", _ changes: [String: Any] = [:]) -> [String: Any] {
    var campaign: [String: Any] = [
        "id": id,
        "who": ["tiers": ["free", "lapsed"], "ownsAny": [], "ownsNone": [], "installedBefore": NSNull(), "countries": [], "languages": [], "platforms": [], "share": 1],
        "until": NSNull(), "minVersion": NSNull(), "order": 100,
        "deal": ["kind": "shelf", "product": Goods.shelf, "insteadOf": Goods.regular],
        "where": ["crown", "ribbon", "paywall", "store"],
        "look": ["tint": "#F59E0B", "symbol": "sparkles", "atmosphere": "aurora", "art": []],
        "words": ["en": ["title": "{app} for {price}", "body": "It was {was}.", "action": "Have a look", "detail": ""]],
        "pace": ["perDay": 1, "inAll": 3]
    ]
    campaign.merge(changes) { _, new in new }
    return campaign
}

func campaign(_ id: String = "winter", _ changes: [String: Any] = [:]) throws -> MidgarCampaign {
    try JSONDecoder().decode(MidgarCampaign.self, from: JSONSerialization.data(withJSONObject: campaignJSON(id, changes)))
}

func who(_ changes: [String: Any]) -> [String: Any] {
    ["who": ["tiers": ["free", "lapsed"]].merging(changes) { _, new in new }]
}

let testDevice = MidgarOfferDevice(
    languages: ["en"],
    platform: "ios",
    version: "2.7.0",
    installedAt: testNow.addingTimeInterval(-40 * 86_400),
    appName: "Flaccy",
    locale: Locale(identifier: "en_US"),
    timeZone: TimeZone(identifier: "Europe/Helsinki")!
)

func memoryInTouch(_ change: (inout MidgarOffersMemory) -> Void = { _ in }) -> MidgarOffersMemory {
    var memory = MidgarOffersMemory()
    memory.seed = "seed"
    memory.runs = 5
    memory.heardAt = testNow.addingTimeInterval(-3600)
    change(&memory)
    return memory
}

func resolver(
    _ person: MidgarOfferPerson = MidgarOfferPerson(tier: .free, isKnown: true, country: "FI"),
    device: MidgarOfferDevice = testDevice,
    quotes: [String: MidgarOfferQuote]? = Goods.prices,
    memory: MidgarOffersMemory = memoryInTouch(),
    isFirstRun: Bool = false,
    hadRibbon: Bool = false
) -> MidgarOffersResolver {
    MidgarOffersResolver(app: "flaccy", person: person, device: device, quotes: quotes, memory: memory, isFirstRun: isFirstRun, hadRibbon: hadRibbon, now: testNow)
}

/// A store whose person and prices a test sets.
final class FakeShop: MidgarOffersShop, @unchecked Sendable {
    private let lock = NSLock()
    private var currentPerson: MidgarOfferPerson
    private var currentQuotes: [String: MidgarOfferQuote]? = Goods.prices
    private let stream: AsyncStream<MidgarOffersShopEvent>
    private let continuation: AsyncStream<MidgarOffersShopEvent>.Continuation

    init(_ person: MidgarOfferPerson = MidgarOfferPerson(tier: .free, isKnown: true, country: "FI")) {
        currentPerson = person
        (stream, continuation) = AsyncStream.makeStream(of: MidgarOffersShopEvent.self)
    }

    func become(_ person: MidgarOfferPerson) {
        lock.withLock { currentPerson = person }
        continuation.yield(.changed)
    }

    func price(_ quotes: [String: MidgarOfferQuote]?) {
        lock.withLock { currentQuotes = quotes }
        continuation.yield(.changed)
    }

    func say(_ event: MidgarOffersShopEvent) {
        continuation.yield(event)
    }

    func offerPerson() async -> MidgarOfferPerson { lock.withLock { currentPerson } }
    func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? {
        lock.withLock { currentQuotes?.filter { productIDs.contains($0.key) } }
    }
    func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> { stream }
}

/// The app's store as the routes need it: calls to a server that answers what the test says.
final class Till: MidgarPassesShop, @unchecked Sendable {
    let http: MidgarHTTPClient
    let sandbox: Bool

    init(host: String, sandbox: Bool = false) {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [OffersStub.self]
        http = MidgarHTTPClient(configuration: MidgarHTTPConfiguration(
            baseURL: URL(string: "https://\(host)")!, appID: "flaccy", session: URLSession(configuration: session), userAgent: "Test", testInstall: { false }
        ))
        self.sandbox = sandbox
    }

    func passHTTP() async -> MidgarHTTPClient { http }
    func isSandbox() async -> Bool { sandbox }
    func refresh() async {}
    func buyGift(_ productID: String) async -> MidgarGiftPayment { .failed }
    func offerPerson() async -> MidgarOfferPerson { MidgarOfferPerson(tier: .owner, isKnown: true, owns: ["pro"]) }
    func offerQuotes(for productIDs: Set<String>) async -> [String: MidgarOfferQuote]? { nil }
    func offerEvents() async -> AsyncStream<MidgarOffersShopEvent> { AsyncStream { $0.finish() } }
}

/// Everything one test app stands on: a server that answers what the test says, a clock, and a list of what was counted.
final class World: @unchecked Sendable {
    let host = "w\(UUID().uuidString.lowercased().prefix(8)).offers-stub.test"
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("midgar-offers-\(UUID().uuidString)")
    let suite = "midgar-offers-\(UUID().uuidString)"
    let shop: FakeShop
    private let lock = NSLock()
    private var clock = testNow
    private var counted: [MidgarSignal] = []
    private var sleepers: [CheckedContinuation<Void, Never>] = []
    private var isAwake = false
    var isTestInstall = false
    var device = testDevice
    /// Takes every signal as well, when a test wants to see what leaves the phone.
    var counter: MidgarSignals?

    init(shop: FakeShop = FakeShop()) {
        self.shop = shop
    }

    deinit {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: directory)
    }

    var now: Date { lock.withLock { clock } }
    var signals: [MidgarSignal] { lock.withLock { counted } }

    func pass(_ seconds: TimeInterval) {
        lock.withLock { clock.addTimeInterval(seconds) }
    }

    func count(_ signal: MidgarSignal) {
        lock.withLock { counted.append(signal) }
    }

    /// Lets the wait after launch end.
    func settle() {
        let waiting = lock.withLock {
            isAwake = true
            defer { sleepers = [] }
            return sleepers
        }
        waiting.forEach { $0.resume() }
    }

    private func sleep() async {
        await withCheckedContinuation { continuation in
            let isDone = lock.withLock {
                if !isAwake { sleepers.append(continuation) }
                return isAwake
            }
            if isDone { continuation.resume() }
        }
    }

    /// Puts a document on the server. The signature is left to ``MidgarSignedDocument``, so what goes over the wire here is the payload itself.
    func serve(_ campaigns: [[String: Any]], version: Int = 1, app: String = "flaccy", off: [String] = [], path: String = "flaccy") {
        let document: [String: Any] = ["app": app, "version": version, "issuedAt": version, "campaigns": campaigns, "passes": NSNull(), "off": off]
        let text = try! JSONSerialization.data(withJSONObject: document).base64EncodedString()
        OffersStub.answers.set("\(host)/v1/offers/\(path)") { request in
            request.value(forHTTPHeaderField: "If-None-Match") == "\"\(version)\"" ? (304, "") : (200, "{\"offers\":\"\(text)\"}")
        }
    }

    func goSilent(_ status: Int = 503, path: String = "flaccy") {
        OffersStub.answers.set("\(host)/v1/offers/\(path)") { _ in (status, "{\"error\":{\"code\":\"x\",\"message\":\"m\"}}") }
    }

    @MainActor
    func app() -> MidgarOffers {
        let session = URLSessionConfiguration.ephemeral
        session.protocolClasses = [OffersStub.self]
        let http = MidgarHTTPClient(configuration: MidgarHTTPConfiguration(
            baseURL: URL(string: "https://\(host)")!, appID: "flaccy", session: URLSession(configuration: session), userAgent: "Test", testInstall: { false }
        ))
        var around = MidgarOffers.Surroundings()
        around.device = { [unowned self] in device }
        around.now = { [unowned self] in now }
        around.sleep = { [unowned self] _ in await sleep() }
        around.signal = { [unowned self] signal in
            lock.withLock { counted.append(signal) }
            await counter?.send(signal)
        }
        around.isTestInstall = { [unowned self] in isTestInstall }
        around.open = { Data(base64Encoded: $0) ?? Data() }
        around.directory = directory
        around.suite = suite
        around.logger = { _ in }
        around.followsForeground = false
        let offers = MidgarOffers(slug: "flaccy", http: http, shop: shop, surroundings: around)
        offers.start()
        return offers
    }
}

/// Answers requests by address.
final class OffersStub: URLProtocol {
    final class Answers: @unchecked Sendable {
        typealias Answer = @Sendable (URLRequest) -> (Int, String)
        private let lock = NSLock()
        private var known: [String: Answer] = [:]

        func set(_ address: String, _ answer: @escaping Answer) { lock.withLock { known[address] = answer } }
        func answer(_ request: URLRequest) -> (Int, String) {
            let address = "\(request.url?.host ?? "")\(request.url?.path ?? "")"
            return lock.withLock { known[address] }?(request) ?? (404, "{\"error\":{\"code\":\"no_offers\",\"message\":\"m\"}}")
        }
    }

    static let answers = Answers()

    static func body(of request: URLRequest) -> Data? {
        guard request.httpBody == nil, let stream = request.httpBodyStream else {
            return request.httpBody
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 {
            data.append(buffer, count: count)
        }
        return data
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host?.hasSuffix(".offers-stub.test") ?? false }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let (status, body) = Self.answers.answer(request)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Waits until something holds, for at most five seconds.
@MainActor
func eventually(_ holds: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if holds() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return holds()
}
