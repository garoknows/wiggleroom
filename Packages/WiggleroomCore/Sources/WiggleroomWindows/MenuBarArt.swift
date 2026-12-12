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
