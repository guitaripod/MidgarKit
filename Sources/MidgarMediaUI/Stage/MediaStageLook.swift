#if os(iOS)
import MidgarMedia
import MidgarUI
import UIKit

/// The colours and letters a stage and what stands on it are drawn in. As it comes they are the app's Midgar theme.
@MainActor
public struct MediaStageLook {
    public var ground: UIColor
    public var accent: UIColor
    public var label: UIColor
    public var secondaryLabel: UIColor
    public var warning: UIColor
    public var danger: UIColor
    public var surface: UIColor
    /// The line about what is on the stage, a stronger one for what is happening, and the smaller one under it.
    public var headline: () -> UIFont
    public var strong: () -> UIFont
    public var detail: () -> UIFont

    public init(theme: MidgarTheme = .current) {
        ground = theme.uiBackground
        accent = theme.uiAccent
        label = theme.uiLabel
        secondaryLabel = theme.uiSecondaryLabel
        warning = theme.uiWarning
        danger = theme.uiDestructive
        surface = theme.uiSurface
        headline = { theme.uiFont(.subheadline) }
        strong = { theme.uiFont(.headline) }
        detail = { theme.uiFont(.footnote) }
    }

    /// The smaller words on a stage, and on a chip with a tint of its own. A room lit by a picture can be any brightness,
    /// and on a middle one a grey that suits the app's own ground cannot be read, so they are the first colour let through
    /// a little.
    public var quiet: UIColor { label.withAlphaComponent(UIAccessibility.isDarkerSystemColorsEnabled ? 1 : 0.76) }

    func ink(_ color: UIColor, _ traits: UITraitCollection) -> MediaInk {
        var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return MediaInk(red: Double(red), green: Double(green), blue: Double(blue))
    }

    static func written(_ words: String?, in font: UIFont, color: UIColor) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakStrategy = .pushOut
        return NSAttributedString(
            string: words ?? "", attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
    }
}

extension UIFont {
    /// The same letters with figures that are all as wide as each other, for a line that counts.
    var withEvenDigits: UIFont {
        let settings: [[UIFontDescriptor.FeatureKey: Int]] = [[.type: kNumberSpacingType, .selector: kMonospacedNumbersSelector]]
        return UIFont(descriptor: fontDescriptor.addingAttributes([.featureSettings: settings]), size: 0)
    }
}

extension MediaRect {
    init(_ rect: CGRect) {
        self.init(x: Double(rect.minX), y: Double(rect.minY), width: Double(rect.width), height: Double(rect.height))
    }
}

extension CGRect {
    init(_ rect: MediaRect) {
        self.init(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
    }
}

extension UIView {
    /// Goes to a rectangle at its full size from the start, so words on the way there are never seen cut.
    func stand(in rect: CGRect) {
        UIView.performWithoutAnimation { bounds.size = rect.size }
        center = CGPoint(x: rect.midX, y: rect.midY)
    }

    /// Takes a place without disturbing a transform it is being dragged by.
    func setFrameKeepingTransform(_ rect: CGRect) {
        bounds = CGRect(origin: bounds.origin, size: rect.size)
        center = CGPoint(x: rect.midX, y: rect.midY)
    }
}
#endif
