import Foundation

/// Whose ring it is: one strand of light for its owner and one for each friend who kept the app.
public struct MidgarRingLook: Sendable, Hashable {
    /// As many strands as the ring can tell apart. Friends past it are told in words only.
    public static let mostStrands = 8

    /// The owner's strand, in their app's colour.
    public var own: MidgarHeroColor
    /// The friends' strands, in the order they came.
    public var friends: [MidgarHeroColor]
    /// Whether the ring shows a place for one more: a strand that has begun and waits.
    public var hasRoom: Bool

    public init(own: MidgarHeroColor, friends: [MidgarHeroColor] = [], hasRoom: Bool = false) {
        self.own = own
        self.friends = friends
        self.hasRoom = hasRoom
    }

    /// The colours of friends whose strand has none of its own yet, apart from each other and in this order.
    public static let friendColors: [MidgarHeroColor] = [0xFFB547, 0xFF5D8F, 0x4FD1FF, 0x9BE564, 0xC792FF, 0xFF8A4C, 0x5CF2C8].map(MidgarHeroColor.init(hex:))

    /// Every strand's colour, the ones not there yet included, so a strand that joins has one.
    var palette: [SIMD4<Float>] {
        let known = [own] + friends.prefix(Self.mostStrands - 1)
        let coming = Self.friendColors.suffix(max(0, Self.mostStrands - known.count))
        return (known + coming).map(\.linear)
    }

    var strands: Double {
        Double(min(1 + friends.count, Self.mostStrands))
    }
}

extension MidgarHeroColor {
    /// The colour as light adds up.
    var linear: SIMD4<Float> {
        SIMD4(Float(pow(red, 2.2)), Float(pow(green, 2.2)), Float(pow(blue, 2.2)), 1)
    }
}
