import Foundation

/// Lays boxes out in lines, like words, and begins a new line when one is full.
struct BoardFlow: Equatable {
    private(set) var frames: [CGRect] = []
    private(set) var height: CGFloat = 0

    /// - Parameters:
    ///   - isCentred: Whether each line stands in the middle, all of them about equally long; otherwise a line begins at the leading edge and takes what fits.
    ///   - isMirrored: Whether text runs from right to left.
    init(_ sizes: [CGSize], in width: CGFloat, spacing: CGFloat, isCentred: Bool, isMirrored: Bool) {
        for line in Self.lines(sizes, in: isCentred ? Self.balanced(sizes, in: width, spacing: spacing) : width, spacing: spacing) {
            let tallest = line.map(\.height).max() ?? 0
            let top = height == 0 ? 0 : height + spacing
            let used = line.reduce(-spacing) { $0 + $1.width + spacing }
            var x = isCentred ? (width - used) / 2 : 0
            for size in line {
                let left = isMirrored ? width - x - size.width : x
                frames.append(CGRect(x: left, y: top + (tallest - size.height) / 2, width: size.width, height: size.height))
                x += size.width + spacing
            }
            height = top + tallest
        }
    }

    /// The narrowest room that holds every box whole and needs no more lines than the full one, so that no box is left over for the last line.
    private static func balanced(_ sizes: [CGSize], in width: CGFloat, spacing: CGFloat) -> CGFloat {
        let widest = min(width, sizes.map(\.width).max() ?? 0)
        return max(widest, BoardBalance.width(in: width) { CGFloat(lines(sizes, in: max(widest, $0), spacing: spacing).count) })
    }

    private static func lines(_ sizes: [CGSize], in width: CGFloat, spacing: CGFloat) -> [[CGSize]] {
        var lines: [[CGSize]] = []
        var used: CGFloat = 0
        for size in sizes {
            let size = CGSize(width: min(size.width, width), height: size.height)
            if lines.isEmpty || used + spacing + size.width > width {
                lines.append([size])
                used = size.width
            } else {
                lines[lines.count - 1].append(size)
                used += spacing + size.width
            }
        }
        return lines
    }
}

/// Finds the width at which lines are about equally long, so that no single word is left over for the last one.
enum BoardBalance {
    /// The narrowest the lines can be without another one.
    /// - Parameter height: How tall they are at a width.
    static func width(in full: CGFloat, height: (CGFloat) -> CGFloat) -> CGFloat {
        let needed = height(full)
        var (tooNarrow, enough) = (full * 0.3, full)
        for _ in 0..<8 {
            let middle = (tooNarrow + enough) / 2
            if height(middle) <= needed {
                enough = middle
            } else {
                tooNarrow = middle
            }
        }
        return min(full, enough.rounded(.up))
    }
}
