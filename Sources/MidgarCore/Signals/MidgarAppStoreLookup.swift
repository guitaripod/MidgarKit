import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Asks the App Store which version of this app it offers and where the app's page is, through Apple's public lookup (`itunes.apple.com/lookup?bundleId=`). It sends the bundle id and the device's region, nothing of the person.
package struct MidgarAppStoreLookup: Sendable {
    package struct Listing: Sendable, Equatable {
        package let version: String
        package let page: URL

        package init(version: String, page: URL) {
            self.version = version
            self.page = page
        }
    }

    package let listing: @Sendable () async -> Listing?

    package static let live = MidgarAppStoreLookup {
        guard let bundleID = Bundle.main.bundleIdentifier else {
            return nil
        }
        let region = Locale.current.region?.identifier
        if let region, let found = await lookup(bundleID: bundleID, country: region) {
            return found
        }
        return await lookup(bundleID: bundleID, country: nil)
    }

    /// The App Store's listing of a bundle in one country's store (the US store without one), or nil when it has none or cannot be reached.
    private static func lookup(bundleID: String, country: String?) async -> Listing? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [URLQueryItem(name: "bundleId", value: bundleID)] + (country.map { [URLQueryItem(name: "country", value: $0)] } ?? []) + entity
        guard let url = components?.url else {
            return nil
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else {
            return nil
        }
        return listing(in: data)
    }

    /// A native Mac app is listed as Mac software; every other platform's as software, which is the lookup's default.
    private static var entity: [URLQueryItem] {
        #if os(macOS)
        [URLQueryItem(name: "entity", value: "macSoftware")]
        #else
        []
        #endif
    }

    /// The first result's version and page from a lookup answer.
    static func listing(in data: Data) -> Listing? {
        struct Answer: Decodable {
            struct Result: Decodable {
                var version: String?
                var trackViewUrl: String?
            }
            var results: [Result]
        }
        guard let first = (try? JSONDecoder().decode(Answer.self, from: data))?.results.first,
              let version = first.version, MidgarCrashReplies.isVersion(version),
              let page = first.trackViewUrl.flatMap(URL.init(string:)), page.scheme == "https"
        else {
            return nil
        }
        return Listing(version: version, page: page)
    }
}
