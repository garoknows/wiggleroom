import AppKit
import WiggleroomCore
import WiggleroomUI

/// The menu bar item's pictures (0.3.0): the squiggle beside one number, or two numbers with the
/// squiggle between them. Both are template images, so macOS colors them for light, dark and
/// tinted menu bars. Black and white only: there is no color in them to lose.
@MainActor
public enum MenuBarArt {
    /// The menu bar's own text font, so the digits in the picture match a menu bar title.
    public static var font: NSFont { NSFont.menuBarFont(ofSize: 0) }

    /// The squiggle sits beside the number like a letter: as tall as the digits plus a little.
    public static var squiggleHeight: CGFloat { (font.capHeight + 2.5).rounded() }

    /// Every picture is this tall: the font's line, well inside the menu bar (22 points at least).
    public static var height: CGFloat { max(16, (font.ascender - font.descender).rounded(.up)) }

    /// The clear space on each side of the squiggle between two numbers.
    public static let gap: CGFloat = 3

    public static func squiggleWidth(style: SquiggleStyle = .chosen) -> CGFloat {
        (squiggleHeight * style.aspect).rounded(.up)
    }

    /// The squiggle alone, for one number: the number is the button's title, right after it.
    public static func squiggle(style: SquiggleStyle = .chosen) -> NSImage {
        let size = NSSize(width: squiggleWidth(style: style) + 1, height: height)
        let image = NSImage(size: size, flipped: true) { rect in
            draw(style: style, in: rect)
            return true
        }
        image.isTemplate = true
        return image
    }

    /// The width of a number drawn in the menu bar font.
    public static func textWidth(_ text: String) -> CGFloat {
        NSAttributedString(string: text, attributes: [.font: font]).size().width.rounded(.up)
    }

    /// The size of the two-number picture: left number, gap, squiggle, gap, right number.
    public static func twoNumbersSize(left: String, right: String, style: SquiggleStyle = .chosen) -> NSSize {
        NSSize(width: textWidth(left) + gap + squiggleWidth(style: style) + gap + textWidth(right), height: height)
    }

    /// "28% ⌇ 61%" as one picture: the left pick, the squiggle, the right pick. No tool names
    /// and no extra spaces.
    public static func twoNumbers(left: String, right: String, style: SquiggleStyle = .chosen) -> NSImage {
        let size = twoNumbersSize(left: left, right: right, style: style)
        let leftWidth = textWidth(left)
        let squiggleWidth = squiggleWidth(style: style)
        let image = NSImage(size: size, flipped: true) { rect in
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
            // The digits' cap height is centered on the picture, like the squiggle.
            let capMiddle = font.ascender - font.capHeight / 2
            let y = rect.midY - capMiddle
            NSAttributedString(string: left, attributes: attributes).draw(at: NSPoint(x: 0, y: y))
            draw(style: style, in: NSRect(x: leftWidth + gap, y: 0, width: squiggleWidth, height: rect.height))
            NSAttributedString(string: right, attributes: attributes).draw(at: NSPoint(x: leftWidth + gap + squiggleWidth + gap, y: y))
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: The menu bar item at a fixed width (0.3.1)
    //
    // Until 0.3.1 the item was as wide as its text, so it changed width as Tab went through
    // the tools ("47%", "100%", "–"), and the icons beside it and the popover's arrow jumped.
    // Now the whole item is one picture whose width depends only on the mode: one number or
    // two. Each number has room for the widest value, "100%", in digits of one width.

    /// The menu bar's font with digits of one width, so "11%" and "88%" take the same room.
    public static var digitFont: NSFont { NSFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular) }

    /// The width of a number drawn in the item.
    public static func numberWidth(_ text: String) -> CGFloat {
        NSAttributedString(string: text, attributes: [.font: digitFont]).size().width.rounded(.up)
    }

    /// The room every number gets: the widest value's width.
    public static var slotWidth: CGFloat { numberWidth("100%") }

    /// Where a number sits in its room.
    public enum NumberAlignment: Sendable { case leading, center, trailing }

    /// One number: against the right end of its room, so the percent sign and the item's right
    /// edge never move and only the digits grow toward the squiggle.
    public static let oneNumberAlignment = NumberAlignment.trailing

    /// The clear space between the squiggle and one number: about the space a menu bar title
    /// had after its picture, so "100%" doesn't crowd the squiggle.
    public static let oneNumberGap: CGFloat = 5

    /// The item's size for a mode. Nothing else changes it: not the value, not a dash.
    public static func itemSize(two: Bool, style: SquiggleStyle = .chosen) -> NSSize {
        let squiggle = squiggleWidth(style: style)
        let width = two ? slotWidth + gap + squiggle + gap + slotWidth : (squiggle + 1) + oneNumberGap + slotWidth
        return NSSize(width: width, height: height)
    }

    /// The whole menu bar item as one template picture.
    /// - One number (`right` nil): the squiggle, then the number in its room.
    /// - Two numbers: the left number, the squiggle, the right number. Each number sits against
    ///   the squiggle, so the pair stays centered on it and the squiggle never moves.
    /// - No number yet (`left` empty): the squiggle alone, in the middle of the same width.
    public static func item(left: String, right: String?, style: SquiggleStyle = .chosen, alignment: NumberAlignment = oneNumberAlignment) -> NSImage {
        let size = itemSize(two: right != nil, style: style)
        let squiggle = squiggleWidth(style: style), slot = slotWidth, gap = gap, oneGap = oneNumberGap
        // Everything the drawing needs is worked out here: the drawing itself may run later.
        let digits = digitFont
        let leftWidth = numberWidth(left), rightWidth = right.map(numberWidth) ?? 0
        let image = NSImage(size: size, flipped: true) { rect in
            let attributes: [NSAttributedString.Key: Any] = [.font: digits, .foregroundColor: NSColor.black]
            // The digits' cap height is centered on the picture, like the squiggle.
            let y = rect.midY - (digits.ascender - digits.capHeight / 2)
            func number(_ text: String, width: CGFloat, from start: CGFloat, _ alignment: NumberAlignment) {
                let x: CGFloat
                switch alignment {
                case .leading: x = start
                case .center: x = start + ((slot - width) / 2).rounded()
                case .trailing: x = start + slot - width
                }
                NSAttributedString(string: text, attributes: attributes).draw(at: NSPoint(x: x, y: y))
            }
            if let right {
                number(left, width: leftWidth, from: 0, .trailing)
                draw(style: style, in: NSRect(x: slot + gap, y: 0, width: squiggle, height: rect.height))
                number(right, width: rightWidth, from: slot + gap + squiggle + gap, .leading)
            } else if left.isEmpty {
                draw(style: style, in: rect)
            } else {
                draw(style: style, in: NSRect(x: 0, y: 0, width: squiggle + 1, height: rect.height))
                number(left, width: leftWidth, from: squiggle + 1 + oneGap, alignment)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Strokes the squiggle, centered in `rect`, in black. The context is flipped (y grows
    /// downward), the way `Squiggle` gives its points.
    static func draw(style: SquiggleStyle, in rect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let box = CGRect(x: rect.minX, y: rect.midY - squiggleHeight / 2, width: rect.width, height: squiggleHeight)
        context.saveGState()
        context.setStrokeColor(NSColor.black.cgColor)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.setLineWidth(Squiggle.lineWidth(in: box, style: style))
        context.addPath(Squiggle.centerLine(in: box, style: style))
        context.strokePath()
        context.restoreGState()
    }

    /// A picture drawn into a bitmap at 2x, in black on clear, for the tests and the renders.
    public static func bitmap(of image: NSImage, scale: CGFloat = 2) -> NSBitmapImageRep? {
        let w = Int((image.size.width * scale).rounded(.up)), h = Int((image.size.height * scale).rounded(.up))
        guard w > 0, h > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
                                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = image.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: image.size), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
}
