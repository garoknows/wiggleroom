import AppKit
import SwiftUI
import Testing
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows

/// 0.3.0 polish (the Dec 10 addendum): Tab switches the menu bar from the popover, the rows hold
/// still while it is open, the squiggle mark is black and white, two numbers fit the menu bar,
/// and the support and updates lines live in Settings only.
@MainActor
@Suite(.serialized, .noVisibleWindows) struct PolishTests {
    nonisolated static let schemes = [false, true]   // light, dark

    // MARK: The squiggle

    /// Every pixel of a picture as (red, green, blue, alpha), 0 to 255.
    func pixels(_ rep: NSBitmapImageRep) -> [(Int, Int, Int, Int)] {
        var out: [(Int, Int, Int, Int)] = []
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                guard let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                out.append((Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()), Int((c.alphaComponent * 255).rounded())))
            }
        }
        return out
    }

    func render<V: View>(_ view: V, dark: Bool = false) -> NSBitmapImageRep? {
        let r = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light))
        r.scale = 1
        return r.cgImage.map { NSBitmapImageRep(cgImage: $0) }
    }

    /// Black and white only: no pixel of the mark has any color in it.
    @Test func theMarkIsBlackAndWhiteOnly() throws {
        for style in SquiggleStyle.variants {
            for (name, view, size) in [("icon", AnyView(WiggleroomMark(.icon, style: style).frame(width: 256, height: 256)), 256),
                                       ("tile", AnyView(WiggleroomMark(.tile, style: style).frame(width: 128, height: 128)), 128)] {
                let rep = try #require(render(view), "the \(name) didn't render")
                #expect(rep.pixelsWide == size && rep.pixelsHigh == size)
                let all = pixels(rep).filter { $0.3 > 0 }
                let colored = all.filter { abs($0.0 - $0.1) > 3 || abs($0.1 - $0.2) > 3 || abs($0.0 - $0.2) > 3 }
                #expect(colored.isEmpty, "\(colored.count) pixels of the \(name) (\(style.name)) have color, such as \(colored.prefix(3))")
                // A white squiggle on a black tile: both are really there.
                let white = all.filter { $0.0 > 240 && $0.3 > 240 }.count, black = all.filter { $0.0 < 15 && $0.3 > 240 }.count
                #expect(white > all.count / 50, "the \(name) (\(style.name)) has almost no white: \(white) of \(all.count)")
                #expect(black > all.count / 3, "the \(name) (\(style.name)) has too little black: \(black) of \(all.count)")
                #expect(black > white * 2, "the squiggle should be a line on the tile, not most of it")
            }
        }
        // Inside the app the squiggle takes the text color: dark in light mode, light in dark mode.
        for dark in [false, true] {
            let rep = try #require(render(WiggleroomMark().frame(height: 44).foregroundStyle(dark ? Color.white : Color.black), dark: dark))
            let ink = pixels(rep).filter { $0.3 > 200 }
            #expect(ink.count > 40, "the plain mark drew almost nothing")
            #expect(ink.allSatisfy { dark ? $0.0 > 235 && $0.1 > 235 && $0.2 > 235 : $0.0 < 20 && $0.1 < 20 && $0.2 < 20 }, "the plain mark isn't \(dark ? "white" : "black")")
            // Taller than wide: a soft S standing up.
            #expect(rep.pixelsHigh == 44 && rep.pixelsWide < 30 && rep.pixelsWide >= 12, "the plain mark is \(rep.pixelsWide) x \(rep.pixelsHigh)")
        }
    }

    /// Compact: one line with exactly two gentle bends, the upper one to the left and the lower
    /// one to the right, and round ends inside its box.
    @Test func theSquiggleHasTwoGentleBends() {
        for style in SquiggleStyle.variants {
            let box = CGRect(x: 10, y: 20, width: 100 * style.aspect, height: 100)
            let p = Squiggle.points(in: box, style: style)
            #expect(p.count == 7)
            let width = Squiggle.lineWidth(in: box, style: style)
            #expect(abs(width - style.weight * 100) < 0.001)
            // It starts and ends on the center line, half a stroke inside the box, and crosses it once in the middle.
            #expect(abs(p[0].x - box.midX) < 0.001 && abs(p[6].x - box.midX) < 0.001 && abs(p[3].x - box.midX) < 0.001)
            #expect(abs(p[0].y - (box.minY + width / 2)) < 0.001 && abs(p[6].y - (box.maxY - width / 2)) < 0.001)
            #expect(abs(p[3].y - box.midY) < 0.001)
            // Sampled along the line: left of center all the way down the top half, right of it
            // all the way down the bottom half, and the stroke stays inside the box.
            func point(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ t: CGFloat) -> CGPoint {
                let u = 1 - t
                return CGPoint(x: u * u * u * a.x + 3 * u * u * t * b.x + 3 * u * t * t * c.x + t * t * t * d.x,
                               y: u * u * u * a.y + 3 * u * u * t * b.y + 3 * u * t * t * c.y + t * t * t * d.y)
            }
            var farLeft = box.midX, farRight = box.midX, lastY = p[0].y
            for i in 1..<50 {
                let t = CGFloat(i) / 50
                let upper = point(p[0], p[1], p[2], p[3], t), lower = point(p[3], p[4], p[5], p[6], t)
                #expect(upper.x < box.midX && lower.x > box.midX, "style \(style.name) has more than two bends")
                #expect(upper.y > lastY, "the line doubles back")
                lastY = upper.y
                farLeft = min(farLeft, upper.x); farRight = max(farRight, lower.x)
            }
            // Each bend swings out by the style's bend, and the whole stroke fits the box's width.
            #expect(abs((box.midX - farLeft) - style.bend * 100) < 0.5 && abs((farRight - box.midX) - style.bend * 100) < 0.5)
            #expect(farLeft - width / 2 >= box.minX - 0.5 && farRight + width / 2 <= box.maxX + 0.5)
            // Gentle and bold: the bends are shallow next to the height, and the stroke is thick.
            #expect(style.bend <= 0.25 && style.bend >= 0.08 && style.weight >= 0.12 && style.weight <= 0.22)
        }
        // The three variants differ only in weight and bend, and one of them is the one built.
        #expect(SquiggleStyle.variants.map(\.name) == ["A", "B", "C"])
        #expect(Set(SquiggleStyle.variants.map(\.weight)).count == 3 && Set(SquiggleStyle.variants.map(\.bend)).count == 3)
        #expect(SquiggleStyle.variants.contains(SquiggleStyle.chosen))
    }

    /// The site's icon is written from the same numbers, in black and white, with no blue left.
    @Test func theSiteIconIsTheSameSquiggle() throws {
        let svg = try String(contentsOf: NoWindowCodeTests.repoRoot.appendingPathComponent("site/icon.svg"), encoding: .utf8)
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        let box = tile.insetBy(dx: 0, dy: tile.height * (1 - WiggleroomMark.heightInTile) / 2)
        #expect(svg.contains(Squiggle.svg(in: box, style: .chosen, color: "#FFFFFF")), "site/icon.svg doesn't hold the built squiggle: \(Squiggle.svg(in: box, style: .chosen, color: "#FFFFFF"))")
        #expect(svg.contains("<rect x=\"100\" y=\"100\" width=\"824\" height=\"824\" rx=\"185.4\" fill=\"#000000\"/>"))
        // Every color in the file is black or white.
        let colors = svg.components(separatedBy: "#").dropFirst().map { String($0.prefix(6)).uppercased() }
        #expect(!colors.isEmpty && colors.allSatisfy { $0 == "000000" || $0 == "FFFFFF" }, "site/icon.svg has the colors \(colors)")
        #expect(!svg.lowercased().contains("3b82f6") && !svg.contains("rgb(") && !svg.contains("gradient"))
    }

    // MARK: The menu bar pictures

    @Test func theMenuBarPicturesAreTemplatesInBlackOnly() throws {
        let images = [("squiggle", MenuBarArt.squiggle()), ("two numbers", MenuBarArt.twoNumbers(left: "28%", right: "61%"))]
            + SquiggleStyle.variants.map { ("squiggle \($0.name)", MenuBarArt.squiggle(style: $0)) }
        for (name, image) in images {
            // A template image: macOS colors it for light, dark and tinted menu bars.
            #expect(image.isTemplate, "the \(name) picture isn't a template image")
            let rep = try #require(MenuBarArt.bitmap(of: image), "the \(name) picture didn't draw")
            let ink = pixels(rep).filter { $0.3 > 0 }
            #expect(ink.count > 20, "the \(name) picture is empty")
            #expect(ink.allSatisfy { $0.0 <= 2 && $0.1 <= 2 && $0.2 <= 2 }, "the \(name) picture has something other than black in it")
        }
    }

    // MARK: The app's wiring and the docs

}
