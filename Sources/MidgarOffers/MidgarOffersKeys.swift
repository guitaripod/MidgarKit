import MidgarCore

/// The public keys that may sign offers. They are apart from the ones for the remote config, so neither service can speak for the other.
public enum MidgarOffersKeys {
    /// Copied from `services/offers/keys/public.jwk`. A test fails when the two drift apart.
    public static let production = MidgarConfigKey(
        kid: "off-2026-12-26-9ighxupc",
        x: "9igHxupcvQJeINGQUq2kEpczTwjG41Fhif3FFaQmnRQ",
        y: "zOdiYQEJv5ii2bW_PRRi2AHrQxOMv65VQS_I3dsXeBY"
    )

    /// Every key an app accepts. A new key ships here before the old one stops signing.
    public static let pinned: [MidgarConfigKey] = [production]
}
