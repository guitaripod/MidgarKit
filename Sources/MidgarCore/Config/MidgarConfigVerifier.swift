import Foundation

/// Checks a config document against the pinned keys and the app slug. Verification fails closed: anything unexpected throws.
struct MidgarConfigVerifier: Sendable {
    static let type = "midgar-config+jwt"

    let keys: [MidgarConfigKey]
    let slug: String

    /// The signature first (``MidgarSignedDocument``), then the payload, then the app slug.
    func verify(_ jws: String) throws(MidgarConfigError) -> MidgarConfigDocument {
        let payload = try MidgarSignedDocument(type: Self.type, keys: keys).open(jws)
        guard let document = try? JSONDecoder().decode(MidgarConfigDocument.self, from: payload) else {
            throw .malformed
        }
        guard document.app == slug else {
            throw .wrongApp
        }
        return document
    }
}
