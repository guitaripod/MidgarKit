import Foundation

/// Something that just soured the person's time in the app: a failure they ran into, or a day the app crashed or froze on them.
///
/// It is posted on a `NotificationCenter`, so the review policy in MidgarCommerce hears it without wiring and never asks
/// for stars while the person is still annoyed. ``MidgarLog/failure(_:_:_:category:)`` and the MetricKit crash reports post
/// it by themselves; an app calls ``note(_:domain:center:)`` for friction it sees elsewhere, such as a picture that would not
/// load, a refused permission or a wait the person gave up on.
public enum MidgarFriction {
    /// Posted each time friction is noted. `userInfo` holds the ``Kind`` under ``kindKey`` and, for a failure with a known
    /// fault domain, the domain's raw value under ``domainKey``.
    public static let noted = Notification.Name("cc.midgarcorp.friction")
    public static let kindKey = "kind"
    public static let domainKey = "domain"

    /// What went wrong, which decides how long it holds a review ask.
    public enum Kind: String, Sendable, CaseIterable {
        /// A failure the person saw just now: an error, a load that failed, a refused permission, a wait they gave up on.
        case failure
        /// The app crashed, froze or was ended by the system on a recent day. MetricKit reports it a day or so later.
        case crash
    }

    /// Posts friction of `kind`, with the fault domain when one is known.
    public static func note(_ kind: Kind, domain: MidgarSignal.FaultDomain? = nil, center: NotificationCenter = .default) {
        var info: [String: String] = [kindKey: kind.rawValue]
        if let domain {
            info[domainKey] = domain.rawValue
        }
        center.post(name: noted, object: nil, userInfo: info)
    }

    /// The kind a friction notification carries, or nil for any other notification.
    public static func kind(of notification: Notification) -> Kind? {
        (notification.userInfo?[kindKey] as? String).flatMap(Kind.init(rawValue:))
    }

    /// The fault domain a friction notification carries, or nil when it has none.
    public static func domain(of notification: Notification) -> MidgarSignal.FaultDomain? {
        (notification.userInfo?[domainKey] as? String).flatMap(MidgarSignal.FaultDomain.init(rawValue:))
    }
}
