// Renders Wiggleroom's widget and setup pictures offscreen to PNG files, for checking by eye and
// for the docs. Uses the same SwiftUI views the widget and the app use, with invented numbers.
// Usage: tools/render-docs.sh [output folder]   (default docs/images)

import AppKit
import WiggleroomCore
import WiggleroomUI
import WiggleroomWindows
import SwiftUI

let args = Array(CommandLine.arguments.dropFirst())

// `render-docs --iconset <folder>` writes the app icon PNGs that tools/make-icns.py packs.
if args.first == "--iconset", args.count == 2 {
    let dir = URL(fileURLWithPath: args[1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
        for base in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let px = CGFloat(base * scale)
                let r = ImageRenderer(content: WiggleroomMark(.icon).frame(width: px, height: px))
                r.scale = 1
                let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
                let data = NSBitmapImageRep(cgImage: r.cgImage!).representation(using: .png, properties: [:])!
                try! data.write(to: dir.appendingPathComponent(name))
            }
        }
    }
    print("wrote iconset to \(dir.path)")
    exit(0)
}

// MARK: The menu bar item, drawn the way the menu bar draws it

/// A template picture in one color, the way macOS tints it for a light or dark menu bar.
@MainActor func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
    NSImage(size: image.size, flipped: false) { rect in
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        return true
    }
}

/// A pretend strip of the menu bar's right end with Wiggleroom's item in it: the squiggle and
/// one number, or two numbers with the squiggle between them. Invented numbers.
@MainActor func menuBarStrip(style: SquiggleStyle, dark: Bool, left: String, right: String?, scale: CGFloat,
                             alignment: MenuBarArt.NumberAlignment = MenuBarArt.oneNumberAlignment) -> NSBitmapImageRep {
    // Wide enough for the widest item (two numbers at their fixed width) and the whole clock.
    let size = NSSize(width: 276, height: 24)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    (dark ? NSColor(white: 0.13, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
    NSRect(origin: .zero, size: size).fill()
    let ink = dark ? NSColor.white : NSColor(white: 0, alpha: 0.85)
    let font = MenuBarArt.font
    func text(_ s: String, at x: CGFloat) -> CGFloat {
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink])
        let w = a.size().width
        a.draw(at: NSPoint(x: x, y: (size.height - (font.ascender - font.descender)) / 2))
        return w
    }
    func picture(_ image: NSImage, at x: CGFloat) -> CGFloat {
        tinted(image, ink).draw(in: NSRect(x: x, y: (size.height - image.size.height) / 2, width: image.size.width, height: image.size.height))
        return image.size.width
    }
    // Neighbors, so the item is seen at its real size next to ordinary menu bar things.
    var x: CGFloat = 10
    if let wifi = NSImage(systemSymbolName: "wifi", accessibilityDescription: nil) { x += picture(wifi, at: x) + 14 }
    // The item as the app draws it since 0.3.1: one picture of a fixed width per mode.
    x += picture(MenuBarArt.item(left: left, right: right, style: style, alignment: alignment), at: x) + 14
    _ = text("Fri Dec 11  9:41 AM", at: x)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

/// Pictures side by side or stacked on one sheet, each under its caption, small ones magnified
/// without smoothing so single pixels can be seen.
@MainActor func sheet(_ rows: [[(caption: String, image: NSBitmapImageRep, zoom: CGFloat)]], background: NSColor = NSColor(white: 0.5, alpha: 1)) -> NSBitmapImageRep {
    let pad: CGFloat = 16, captionHeight: CGFloat = 16
    func cell(_ c: (caption: String, image: NSBitmapImageRep, zoom: CGFloat)) -> NSSize {
        NSSize(width: max(CGFloat(c.image.pixelsWide) * c.zoom, 90), height: CGFloat(c.image.pixelsHigh) * c.zoom + captionHeight)
    }
    let widths = rows.map { $0.map { cell($0).width + pad }.reduce(pad, +) }
    let heights = rows.map { ($0.map { cell($0).height }.max() ?? 0) + pad }
    let size = NSSize(width: widths.max() ?? 100, height: heights.reduce(pad, +))
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    context.imageInterpolation = .none
    NSGraphicsContext.current = context
    background.setFill()
    NSRect(origin: .zero, size: size).fill()
    var y = size.height - pad
    for (i, row) in rows.enumerated() {
        var x = pad
        for c in row {
            let s = cell(c)
            NSAttributedString(string: c.caption, attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.black])
                .draw(at: NSPoint(x: x, y: y - captionHeight + 2))
            let w = CGFloat(c.image.pixelsWide) * c.zoom, h = CGFloat(c.image.pixelsHigh) * c.zoom
            c.image.draw(in: NSRect(x: x, y: y - captionHeight - h, width: w, height: h), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: [.interpolation: NSImageInterpolation.none.rawValue])
            x += s.width + pad
        }
        y -= heights[i]
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// `render-docs --squiggle-variants <folder>` draws the three squiggle variants for picking one:
// each in the menu bar (light, dark, one number, two numbers) and as the app icon at 16, 32,
// 128 and 512 pixels, plus one sheet per variant with the small sizes magnified.
if args.first == "--squiggle-variants", args.count == 2 {
    let dir = URL(fileURLWithPath: args[1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
        func write(_ rep: NSBitmapImageRep, _ name: String) {
            try! rep.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name + ".png"))
            print("wrote \(name).png \(rep.pixelsWide)x\(rep.pixelsHigh)")
        }
        for style in SquiggleStyle.variants {
            let v = "variant-\(style.name)"
            var bars: [(caption: String, image: NSBitmapImageRep, zoom: CGFloat)] = []
            var zoomed: [(caption: String, image: NSBitmapImageRep, zoom: CGFloat)] = []
            for (dark, sname) in [(false, "light"), (true, "dark")] {
                for (two, tname, l, r) in [(false, "one-number", "64%", String?.none), (true, "two-numbers", "28%", "61%"), (true, "two-numbers-widest", "100%", "100%")] {
                    let rep = menuBarStrip(style: style, dark: dark, left: l, right: two ? r : nil, scale: 2)
                    write(rep, "\(v)-menu-bar-\(tname)-\(sname)")
                    bars.append(("\(tname) \(sname) (real size at 2x)", rep, 1))
                    if tname != "two-numbers-widest" { zoomed.append(("\(tname) \(sname), magnified 3x", rep, 3)) }
                }
            }
            var icons: [(caption: String, image: NSBitmapImageRep, zoom: CGFloat)] = []
            var small: [(caption: String, image: NSBitmapImageRep, zoom: CGFloat)] = []
            for px in [16, 32, 128, 512] {
                let r = ImageRenderer(content: WiggleroomMark(.icon, style: style).frame(width: CGFloat(px), height: CGFloat(px)))
                r.scale = 1
                let rep = NSBitmapImageRep(cgImage: r.cgImage!)
                write(rep, "\(v)-app-icon-\(px)")
                icons.append(("\(px) px", rep, 1))
                if px <= 32 { small.append(("\(px) px, magnified \(px == 16 ? 12 : 6)x", rep, px == 16 ? 12 : 6)) }
            }
            // In the app: the plain squiggle in the text color, light and dark.
            var plain: [(caption: String, image: NSBitmapImageRep, zoom: CGFloat)] = []
            for (scheme, sname) in [(ColorScheme.light, "light"), (.dark, "dark")] {
                let r = ImageRenderer(content: HStack(spacing: 8) {
                    WiggleroomMark(.plain, style: style).frame(height: 22)
                    Text("Wiggleroom").font(.system(size: 13, weight: .semibold))
                }.foregroundStyle(Palette(scheme).text).padding(12).background(Palette(scheme).card).environment(\.colorScheme, scheme))
                r.scale = 2
                plain.append(("in the app, \(sname)", NSBitmapImageRep(cgImage: r.cgImage!), 1))
            }
            write(sheet([Array(bars.prefix(3)), Array(bars.suffix(3)), Array(zoomed.prefix(2)), Array(zoomed.suffix(2)), small + plain, icons]), "\(v)-sheet")
        }
    }
    exit(0)
}

// `render-docs --contact-sheets <folder of PNGs> <output folder>` puts the pictures of a render
// folder on a few big sheets with their names, so every one of them can be looked at.
if args.first == "--contact-sheets", args.count == 3 {
    let from = URL(fileURLWithPath: args[1], isDirectory: true), to = URL(fileURLWithPath: args[2], isDirectory: true)
    try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: from.path)) ?? []).filter { $0.hasSuffix(".png") }.sorted()
        // Similar pictures share a sheet: grouped by the name's first two words.
        var groups: [(String, [String])] = []
        for name in names {
            let key = name.split(separator: "-").prefix(2).joined(separator: "-")
            if groups.last?.0 == key { groups[groups.count - 1].1.append(name) } else { groups.append((key, [name])) }
        }
        var n = 0
        for (key, files) in groups {
            for start in stride(from: 0, to: files.count, by: 12) {
                let chunk = Array(files[start..<min(start + 12, files.count)])
                var rows: [[(caption: String, image: NSBitmapImageRep, zoom: CGFloat)]] = []
                for rowStart in stride(from: 0, to: chunk.count, by: 4) {
                    rows.append(chunk[rowStart..<min(rowStart + 4, chunk.count)].compactMap { name in
                        guard let data = try? Data(contentsOf: from.appendingPathComponent(name)), let rep = NSBitmapImageRep(data: data) else { return nil }
                        // Each picture at most 520 pixels wide and 620 tall on the sheet.
                        let zoom = min(1, 520 / CGFloat(rep.pixelsWide), 620 / CGFloat(rep.pixelsHigh))
                        return (String(name.dropLast(4)), rep, zoom)
                    })
                }
                n += 1
                let out = sheet(rows, background: NSColor(white: 0.62, alpha: 1))
                let name = String(format: "sheet-%02d-%@", n, key)
                try! out.representation(using: .png, properties: [:])!.write(to: to.appendingPathComponent(name + ".png"))
                print("wrote \(name).png \(out.pixelsWide)x\(out.pixelsHigh) (\(chunk.count) pictures)")
            }
        }
    }
    exit(0)
}

// `render-docs --before-after <before folder> <after folder> <output folder>` puts each picture
// that is in both folders next to its earlier version, a few pairs per sheet, for checking a
// layout change by eye. Pictures whose names contain one of the optional words only.
if args.first == "--before-after", args.count >= 4 {
    let before = URL(fileURLWithPath: args[1], isDirectory: true), after = URL(fileURLWithPath: args[2], isDirectory: true)
    let to = URL(fileURLWithPath: args[3], isDirectory: true)
    let words = Array(args.dropFirst(4))
    try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: after.path)) ?? []).filter { name in
            name.hasSuffix(".png") && FileManager.default.fileExists(atPath: before.appendingPathComponent(name).path)
                && (words.isEmpty || words.contains { name.contains($0) })
        }.sorted()
        func load(_ url: URL) -> NSBitmapImageRep? { (try? Data(contentsOf: url)).flatMap { NSBitmapImageRep(data: $0) } }
        var n = 0
        for start in stride(from: 0, to: names.count, by: 4) {
            var rows: [[(caption: String, image: NSBitmapImageRep, zoom: CGFloat)]] = []
            for pairStart in stride(from: start, to: min(start + 4, names.count), by: 2) {
                var row: [(caption: String, image: NSBitmapImageRep, zoom: CGFloat)] = []
                for name in names[pairStart..<min(pairStart + 2, names.count)] {
                    guard let b = load(before.appendingPathComponent(name)), let a = load(after.appendingPathComponent(name)) else { continue }
                    let zoom = min(1, 640 / CGFloat(max(a.pixelsWide, b.pixelsWide)), 1500 / CGFloat(max(a.pixelsHigh, b.pixelsHigh)))
                    row.append(("BEFORE " + String(name.dropLast(4)), b, zoom))
                    row.append(("AFTER " + String(name.dropLast(4)), a, zoom))
                }
                rows.append(row)
            }
            n += 1
            let out = sheet(rows, background: NSColor(white: 0.62, alpha: 1))
            let name = String(format: "before-after-%02d", n)
            try! out.representation(using: .png, properties: [:])!.write(to: to.appendingPathComponent(name + ".png"))
            print("wrote \(name).png \(out.pixelsWide)x\(out.pixelsHigh): \(names[start..<min(start + 4, names.count)].joined(separator: ", "))")
        }
    }
    exit(0)
}

/// The windows and the popover as the app opens them (WindowFactory), at their real size, drawn
/// by AppKit. Lesson 26: each picture is checked by eye; the layout tests check the numbers.
@MainActor func renderWindows(to dir: URL, all: Bool, popoversOnly: Bool = false, settingsToo: Bool = false) {
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    func write(_ rep: NSBitmapImageRep?, _ name: String) {
        guard let data = WindowHarness.png(rep) else { print("FAILED \(name)"); return }
        try! data.write(to: dir.appendingPathComponent(name + ".png"))
        print("wrote \(name).png \(rep!.pixelsWide)x\(rep!.pixelsHigh)")
    }
    let models = PreviewStates.models()
    for (dark, sname) in [(false, "light"), (true, "dark")] {
        // The docs show the first-run setup window; the check renders show every state.
        for (state, model) in popoversOnly ? [] : (all ? models : [models[0]]) {
            let r = WindowHarness.window(SetupView(model: model, sample: PreviewStates.bothLimits, done: {}), title: "Set Up Wiggleroom", dark: dark)
            write(r.image, all ? "window-setup-\(state)-\(sname)" : "window-setup-\(sname)")
            if all { write(r.fullImage, "window-setup-\(state)-\(sname)-full") }
        }
        guard all else { continue }
        // 0.3: Settings with three tools, and "Menu bar shows" on a tool that isn't connected.
        let settingsThree = PreviewStates.threeTools()
        let settingsPinned = PreviewStates.threeTools(); settingsPinned.menuBarChoice = .tool(.grok)
        let settingsGone = PreviewStates.threeTools(); settingsGone.grokConnected = false
        settingsGone.grokStatusText = "Not connected"; settingsGone.menuBarChoice = .tool(.grok)
        // 0.3.0: two numbers, with a Left and a Right list (the longest titles when nothing is connected).
        let settingsTwo = PreviewStates.threeTools(); settingsTwo.menuBarChoice = .tool(.claudeCode); settingsTwo.menuBarRight = .tool(.grok)
        let settingsTwoNone = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
        settingsTwoNone.menuBarChoice = .tool(.claudeCode); settingsTwoNone.menuBarRight = .tool(.grok)
        let settingsStates = models + [("three-tools", settingsThree), ("three-tools-grok-pinned", settingsPinned), ("grok-pinned-not-connected", settingsGone),
                                       ("two-numbers", settingsTwo), ("two-numbers-nothing-connected", settingsTwoNone)]
        for (state, model) in popoversOnly && !settingsToo ? [] : settingsStates {
            let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), title: "Wiggleroom Settings", dark: dark)
            write(r.image, "window-settings-\(state)-\(sname)")
            write(r.fullImage, "window-settings-\(state)-\(sname)-full")
        }
        if !popoversOnly {
            let legacy = WindowHarness.window(SettingsView(model: models[1].1, openSetup: {}), title: "Wiggleroom Settings", dark: dark, legacyScrollers: true)
            write(legacy.image, "window-settings-connected-\(sname)-scrollbars-always")
            let legacySetup = WindowHarness.window(SetupView(model: models[0].1, sample: PreviewStates.bothLimits, done: {}), title: "Set Up Wiggleroom", dark: dark, legacyScrollers: true)
            write(legacySetup.image, "window-setup-first-run-\(sname)-scrollbars-always")
        }
        // The popover's session countdown ticks from the real clock, so these use invented
        // numbers around the real time instead of the fixed January 2027 moment.
        let realNow = Date()
        let liveBoth = UsageFormatter.display(SampleData.snapshot(now: realNow, age: 4 * 60), context: DisplayContext(now: realNow))
        var weekOnly = SampleData.snapshot(now: realNow, age: 3 * 60); weekOnly.limits.removeFirst()
        let liveWeekly = UsageFormatter.display(weekOnly, context: DisplayContext(now: realNow))
        var codexNow = PreviewStates.codexUsage
        codexNow.updatedAt = realNow.addingTimeInterval(-2 * 60)
        for i in codexNow.limits.indices { codexNow.limits[i].resetsAt = codexNow.limits[i].id == "five_hour" ? realNow.addingTimeInterval(2 * 3600 + 15 * 60) : liveBoth.row("seven_day").flatMap { if case .upcoming(let d) = $0.reset { d } else { nil } } }
        let liveCodex = UsageFormatter.display(codexNow, context: DisplayContext(now: realNow))
        let two = PreviewWindowModel(display: liveBoth); two.codexConnected = true; two.codexDisplay = liveCodex
        let waiting = PreviewWindowModel(display: liveWeekly); waiting.codexConnected = true
        // 0.2.1: the compact two-tool popover. Codex's 5-hour limit at 82% adds its row (amber).
        var codexWarn = codexNow; codexWarn.limits[0].usedPercent = 82
        let twoWarning = PreviewWindowModel(display: liveBoth); twoWarning.codexConnected = true
        twoWarning.codexDisplay = UsageFormatter.display(codexWarn, context: DisplayContext(now: realNow))
        // Menu bar pinned to Claude Code: Claude Code is the top row although Codex's weekly is higher.
        let pinned = PreviewWindowModel(display: liveBoth); pinned.codexConnected = true; pinned.codexDisplay = liveCodex
        pinned.menuBarChoice = .tool(.claudeCode)
        // Codex connected but not watched: the footer gets a line for it.
        let notWatched = PreviewWindowModel(display: liveBoth); notWatched.codexConnected = true; notWatched.codexDisplay = liveCodex
        notWatched.codexWatching = false
        // A fresh Codex week (resets exactly 7 days from now, on today's weekday) next to a
        // weekly-only Claude Code plan: the reset shows its date.
        let freshWeek = UsageSnapshot(updatedAt: realNow, limits: [
            LimitWindow(id: LimitKind.session, usedPercent: 0, resetsAt: realNow.addingTimeInterval(5 * 3600), label: "5-hour", windowMinutes: 300),
            LimitWindow(id: LimitKind.weekly, usedPercent: 0, resetsAt: realNow.addingTimeInterval(7 * 86400), label: "This week", windowMinutes: 10080),
        ])
        // 0.2.2: Codex's numbers 70 minutes old next to fresh Claude Code numbers.
        var codexOldNow = codexNow; codexOldNow.updatedAt = realNow.addingTimeInterval(-70 * 60)
        let codexOld = PreviewWindowModel(display: liveBoth); codexOld.codexConnected = true
        codexOld.codexDisplay = UsageFormatter.display(codexOldNow, context: DisplayContext(now: realNow))
        let fresh = PreviewWindowModel(display: liveWeekly); fresh.codexConnected = true
        fresh.codexDisplay = UsageFormatter.display(freshWeek, context: DisplayContext(now: realNow))
        // 0.3: Grok as the third tool. One weekly row, like the real cache (27%, read 6 minutes ago).
        var grokNow = PreviewStates.grokUsage
        grokNow.updatedAt = realNow.addingTimeInterval(-6 * 60)
        grokNow.limits[0].resetsAt = realNow.addingTimeInterval(3 * 86400 + 5 * 3600)
        func grokDisplay(_ change: (inout UsageSnapshot) -> Void = { _ in }) -> UsageDisplay {
            var s = grokNow
            change(&s)
            return UsageFormatter.display(s, context: DisplayContext(now: realNow))
        }
        func three(codex: UsageDisplay, grok: UsageDisplay?) -> PreviewWindowModel {
            let m = PreviewWindowModel(display: liveBoth)
            m.codexConnected = true; m.codexDisplay = codex
            m.grokConnected = true; m.grokDisplay = grok
            return m
        }
        let threeTools = three(codex: liveCodex, grok: grokDisplay())
        // Grok has the highest weekly percent, so it is the top row and the menu bar's tool.
        let grokHighest = three(codex: liveCodex, grok: grokDisplay { $0.limits[0].usedPercent = 91.2 })
        let grokOld = three(codex: liveCodex, grok: grokDisplay { $0.updatedAt = realNow.addingTimeInterval(-70 * 60) })
        let grokWaiting = three(codex: liveCodex, grok: nil)
        // The tallest three-tool popover: Codex's 5-hour limit at 82% adds its row.
        let threeWarning = three(codex: UsageFormatter.display(codexWarn, context: DisplayContext(now: realNow)), grok: grokDisplay())
        let grokNotWatched = three(codex: liveCodex, grok: grokDisplay()); grokNotWatched.grokWatching = false
        let grokOnly = PreviewWindowModel(display: nil); grokOnly.grokConnected = true; grokOnly.grokDisplay = grokDisplay()
        // 0.3, the menu bar choice: each tool pinned, a pinned tool that is waiting (top row),
        // a pinned tool that isn't connected, and one tool pinned on its own.
        func pinnedTo(_ tool: Tool, _ m: PreviewWindowModel) -> PreviewWindowModel { m.menuBarChoice = .tool(tool); return m }
        let pinGrok = pinnedTo(.grok, three(codex: liveCodex, grok: grokDisplay()))
        let pinClaude = pinnedTo(.claudeCode, three(codex: liveCodex, grok: grokDisplay()))
        let pinCodexWarning = pinnedTo(.codex, three(codex: UsageFormatter.display(codexWarn, context: DisplayContext(now: realNow)), grok: grokDisplay()))
        let pinGrokWaiting = pinnedTo(.grok, three(codex: liveCodex, grok: nil))
        let pinGrokOld = pinnedTo(.grok, three(codex: liveCodex, grok: grokDisplay { $0.updatedAt = realNow.addingTimeInterval(-70 * 60) }))
        let pinGone = pinnedTo(.grok, three(codex: liveCodex, grok: nil)); pinGone.grokConnected = false
        let pinOne = pinnedTo(.claudeCode, PreviewWindowModel(display: liveBoth))
        let pinWaitingOnly = pinnedTo(.grok, PreviewWindowModel(display: liveBoth)); pinWaitingOnly.grokConnected = true
        let pinNothing = pinnedTo(.codex, PreviewWindowModel(display: nil))
        // 0.3.0: Tab moved the pick to Grok while the popover is open (the rows hold still, in
        // the Highest order they opened with), and two numbers with the L and R marks.
        let heldStill = pinnedTo(.grok, three(codex: liveCodex, grok: grokDisplay())); heldStill.popoverOrder = .highest
        func sides(_ l: MenuBarChoice, _ r: MenuBarChoice, _ m: PreviewWindowModel) -> PreviewWindowModel { m.menuBarChoice = l; m.menuBarRight = r; m.popoverOrder = l; return m }
        let twoNumbers = sides(.tool(.claudeCode), .tool(.grok), three(codex: liveCodex, grok: grokDisplay()))
        let twoHighest = sides(.highest, .tool(.claudeCode), three(codex: liveCodex, grok: grokDisplay()))
        let twoRightWaiting = sides(.tool(.codex), .tool(.grok), three(codex: liveCodex, grok: nil))
        let twoRightGone = sides(.tool(.claudeCode), .tool(.grok), three(codex: liveCodex, grok: nil)); twoRightGone.grokConnected = false
        let twoOneTool = sides(.highest, .tool(.claudeCode), PreviewWindowModel(display: liveBoth))
        for (state, model) in [("weekly-only", PreviewWindowModel(display: liveWeekly)), ("both-limits", PreviewWindowModel(display: liveBoth)),
                               ("two-tools", two), ("two-tools-warning", twoWarning), ("two-tools-pinned-claude-code", pinned),
                               ("two-tools-codex-not-watched", notWatched), ("two-tools-codex-old", codexOld), ("two-tools-fresh-codex-week", fresh), ("codex-waiting", waiting),
                               ("three-tools", threeTools), ("three-tools-grok-highest", grokHighest), ("three-tools-grok-old", grokOld),
                               ("three-tools-grok-waiting", grokWaiting), ("three-tools-warning", threeWarning),
                               ("three-tools-grok-not-watched", grokNotWatched), ("grok-only", grokOnly),
                               ("pinned-grok", pinGrok), ("pinned-claude-code", pinClaude), ("pinned-codex-warning", pinCodexWarning),
                               ("pinned-grok-waiting", pinGrokWaiting), ("pinned-grok-old", pinGrokOld), ("pinned-grok-not-connected", pinGone),
                               ("pinned-one-tool", pinOne), ("pinned-grok-waiting-one-other", pinWaitingOnly), ("pinned-codex-nothing-connected", pinNothing),
                               ("tab-moved-pick-rows-held", heldStill), ("two-numbers-claude-code-grok", twoNumbers), ("two-numbers-highest-claude-code", twoHighest),
                               ("two-numbers-right-waiting", twoRightWaiting), ("two-numbers-right-not-connected", twoRightGone), ("two-numbers-one-tool", twoOneTool)] {
            let r = WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
            write(r.image, "popover-\(state)-\(sname)")
        }
        // 0.2.3: the widget's All tools "As of" line with an older tool (D186, D187), small and medium.
        let scheme: ColorScheme = dark ? .dark : .light
        for (state, content) in popoversOnly ? [] : oldToolWidgetStates() {
            for (layout, lname) in [(CardLayout.small, "small"), (.medium, "medium")] {
                let r = ImageRenderer(content: widget(content, layout, scheme).environment(\.colorScheme, scheme))
                r.scale = 2
                write(r.cgImage.map { NSBitmapImageRep(cgImage: $0) }, "widget-\(lname)-\(state)-\(sname)")
            }
            if case .all(let tools) = content, state == "all-tools-longest-dates" {
                for level in 0..<WidgetAsOfLine.levels {
                    let r = ImageRenderer(content: AllToolsAsOfLine(tools: tools, level: level).padding(8)
                        .background(Palette(scheme).card).environment(\.colorScheme, scheme))
                    r.scale = 2
                    write(r.cgImage.map { NSBitmapImageRep(cgImage: $0) }, "asof-line-longest-level\(level)-\(sname)")
                }
            }
        }
    }
}

/// 0.2.3: All tools with a tool whose numbers are older, at fixed moments.
@MainActor func oldToolWidgetStates() -> [(String, WidgetContent)] {
    let tz = PreviewStates.timeZone
    var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
    func all(now: Date, claudeMinutes: Double, codexMinutes: Double) -> WidgetContent {
        let ctx = DisplayContext(now: now, timeZone: tz, clock: .twelveHour)
        let c = SampleData.snapshot(now: now, timeZone: tz, age: claudeMinutes * 60)
        let x = UsageSnapshot(updatedAt: now.addingTimeInterval(-codexMinutes * 60), limits: [
            LimitWindow(id: LimitKind.session, usedPercent: 12, resetsAt: now.addingTimeInterval(2 * 3600), label: "5-hour", windowMinutes: 300),
            LimitWindow(id: LimitKind.weekly, usedPercent: 64, resetsAt: now.addingTimeInterval(4 * 86400), label: "This week", windowMinutes: 10080),
        ])
        return WidgetContent.make(choice: .all, tools: [ToolSnapshot(tool: .claudeCode, usage: c), ToolSnapshot(tool: .codex, usage: x)],
                                  groupAvailable: true, context: ctx)
    }
    let afterMidnight = cal.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 0, minute: 30))!
    // 0.3.0: three tools in the compact rows. One weekly limit for Grok, like the real cache.
    func week(_ now: Date, _ percent: Double, resets: TimeInterval, minutes: Double, over: Bool = false) -> UsageSnapshot {
        UsageSnapshot(updatedAt: now.addingTimeInterval(-minutes * 60), limits: [
            LimitWindow(id: LimitKind.weekly, usedPercent: percent, outOfRange: over, resetsAt: now.addingTimeInterval(resets), label: "This week", windowMinutes: 10080),
        ])
    }
    func three(now: Date, claude: UsageSnapshot? = nil, codex: UsageSnapshot? = nil, grok: UsageSnapshot? = nil) -> WidgetContent {
        let ctx = DisplayContext(now: now, timeZone: tz, clock: .twelveHour)
        return WidgetContent.make(choice: .all, tools: [
            ToolSnapshot(tool: .claudeCode, usage: claude ?? SampleData.snapshot(now: now, timeZone: tz, age: 4 * 60)),
            ToolSnapshot(tool: .codex, usage: codex ?? week(now, 64, resets: 4 * 86400, minutes: 2)),
            ToolSnapshot(tool: .grok, usage: grok ?? week(now, 27, resets: 3 * 86400 + 5 * 3600, minutes: 6)),
        ], groupAvailable: true, context: ctx)
    }
    let n = PreviewStates.now
    return [
        ("all-tools-three", three(now: n)),
        ("all-tools-three-grok-highest", three(now: n, grok: week(n, 91.2, resets: 3 * 86400 + 5 * 3600, minutes: 6))),
        ("all-tools-three-grok-70min", three(now: n, grok: week(n, 27, resets: 3 * 86400 + 5 * 3600, minutes: 70))),
        ("all-tools-three-two-old", three(now: n, codex: week(n, 64, resets: 4 * 86400, minutes: 70), grok: week(n, 27, resets: 3 * 86400, minutes: 3 * 1440 + 30))),
        ("all-tools-three-reset-passed", three(now: n, grok: week(n, 88, resets: -3 * 3600, minutes: 200))),
        ("all-tools-three-over-100-week-away", three(now: n, claude: week(n, 140, resets: 7 * 86400, minutes: 2, over: true),
                                                     codex: week(n, 130, resets: 7 * 86400, minutes: 2, over: true), grok: week(n, 120, resets: 7 * 86400, minutes: 2, over: true))),
        ("all-tools-three-longest-dates", three(now: afterMidnight, claude: SampleData.snapshot(now: afterMidnight, timeZone: tz, age: 32 * 60),
                                                codex: week(afterMidnight, 64, resets: 4 * 86400, minutes: 8 * 1440 + 32), grok: week(afterMidnight, 27, resets: 2 * 86400, minutes: 9 * 1440 + 47))),
        ("all-tools-both-fresh", all(now: PreviewStates.now, claudeMinutes: 4, codexMinutes: 2)),
        ("all-tools-codex-70min", all(now: PreviewStates.now, claudeMinutes: 2, codexMinutes: 70)),
        ("all-tools-codex-3days", all(now: PreviewStates.now, claudeMinutes: 2, codexMinutes: 3 * 1440 + 30)),
        ("all-tools-both-stale", all(now: PreviewStates.now, claudeMinutes: 120, codexMinutes: 180)),
        ("all-tools-longest-dates", all(now: afterMidnight, claudeMinutes: 32, codexMinutes: 8 * 1440 + 32)),
    ]
}

// `render-docs --widgets <folder>` renders every widget state, light and dark, for checking by eye.
if args.first == "--widgets", args.count == 2 {
    let dir = URL(fileURLWithPath: args[1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
        for (scheme, sname) in [(ColorScheme.light, "light"), (.dark, "dark")] {
            for (state, content) in oldToolWidgetStates() {
                for (layout, lname) in [(CardLayout.small, "small"), (.medium, "medium")] {
                    let r = ImageRenderer(content: widget(content, layout, scheme).environment(\.colorScheme, scheme))
                    r.scale = 2
                    guard let cg = r.cgImage, let data = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { print("FAILED \(state)"); continue }
                    try! data.write(to: dir.appendingPathComponent("widget-\(lname)-\(state)-\(sname).png"))
                    print("wrote widget-\(lname)-\(state)-\(sname).png")
                }
            }
        }
    }
    exit(0)
}

// `render-docs --fixes-031 <folder>` renders what 0.3.1 changed: the menu bar item at every value
// in both modes (the neighbors must not move from one strip to the next), Settings and the
// popover with a tool that has no current numbers.
if args.first == "--fixes-031", args.count == 2 {
    let dir = URL(fileURLWithPath: args[1], isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    MainActor.assumeIsolated {
        func write(_ rep: NSBitmapImageRep?, _ name: String) {
            guard let rep, let data = rep.representation(using: .png, properties: [:]) else { print("FAILED \(name)"); return }
            try! data.write(to: dir.appendingPathComponent(name + ".png"))
            print("wrote \(name).png \(rep.pixelsWide)x\(rep.pixelsHigh)")
        }
        let dash = MenuBarState.sideDash
        for (dark, sname) in [(false, "light"), (true, "dark")] {
            // The menu bar item: one strip per value, stacked, so a neighbor that moved would show.
            var one: [[(caption: String, image: NSBitmapImageRep, zoom: CGFloat)]] = []
            for (aname, alignment) in [("against the squiggle (built)", MenuBarArt.NumberAlignment.leading)] {
                for v in ["0%", "47%", "100%", dash] {
                    one.append([("one number, \(aname): \(v)", menuBarStrip(style: .chosen, dark: dark, left: v, right: nil, scale: 2, alignment: alignment), 2)])
                }
            }
            one.append([("one number, nothing connected yet", menuBarStrip(style: .chosen, dark: dark, left: "", right: nil, scale: 2), 2)])
            write(sheet(one), "menu-bar-one-number-widths-\(sname)")
            var two: [[(caption: String, image: NSBitmapImageRep, zoom: CGFloat)]] = []
            for (l, r) in [("0%", "47%"), ("47%", "100%"), ("100%", "100%"), ("100%", dash), (dash, "0%"), (dash, dash), ("28%", "61%")] {
                two.append([("two numbers: \(l) and \(r)", menuBarStrip(style: .chosen, dark: dark, left: l, right: r, scale: 2), 2)])
            }
            write(sheet(two), "menu-bar-two-numbers-widths-\(sname)")

            // Settings: Codex not heard from since its limit reset; Grok waiting; Claude Code waiting.
            let stale = PreviewStates.threeTools(); stale.codexDisplay = PreviewStates.codexStale
            let waiting = PreviewStates.threeTools(grok: nil)
            let claude = ClaudeSettingsEditor.Status.connected(StatuslineCommand(executablePath: "/Applications/Wiggleroom.app/Contents/MacOS/wiggleroom-statusline", previous: nil))
            let first = PreviewWindowModel(connection: claude, display: nil)
            let twoPills = PreviewStates.threeTools(); twoPills.menuBarPills = MenuBarPills.autoOnly.toggling(.claudeCode).toggling(.grok)
            let hiddenBar = PreviewStates.threeTools(); hiddenBar.menuBarPills = .hidden
            let movedApp = PreviewStates.threeTools(); movedApp.connectedElsewhere = true
            let notWatched = PreviewStates.threeTools(); notWatched.codexWatching = false; notWatched.codexStatusText = "Connected, but not watching. Click Check Again."
            let unsignedCopy = PreviewStates.models().first { $0.0 == "unsigned-alerts-off" }!.1
            let nothing = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
            for (state, model) in [("codex-stale", stale), ("grok-waiting", waiting), ("claude-code-waiting", first), ("three-tools", PreviewStates.threeTools()),
                                   ("two-pills", twoPills), ("menu-bar-hidden", hiddenBar), ("app-moved", movedApp), ("codex-not-watched", notWatched), ("unsigned-alerts-off", unsignedCopy), ("nothing-connected", nothing)] {
                let r = WindowHarness.window(SettingsView(model: model, openSetup: {}), title: "Wiggleroom Settings", dark: dark)
                write(r.image, "window-settings-\(state)-\(sname)")
                write(r.fullImage, "window-settings-\(state)-\(sname)-full")
            }

            // The popover, around the real time (its countdown ticks from the real clock).
            let now = Date()
            let ctx = DisplayContext(now: now)
            let live = UsageFormatter.display(SampleData.snapshot(now: now, age: 4 * 60), context: ctx)
            let read = now.addingTimeInterval(-30 * 86400)
            let codexStale = UsageFormatter.display(UsageSnapshot(updatedAt: read, limits: [
                LimitWindow(id: LimitKind.weekly, usedPercent: 64, resetsAt: read.addingTimeInterval(7 * 86400), label: "This week", windowMinutes: 10080)]), context: ctx)
            var g = PreviewStates.grokUsage
            g.updatedAt = now.addingTimeInterval(-6 * 60); g.limits[0].resetsAt = now.addingTimeInterval(3 * 86400 + 5 * 3600)
            let grok = UsageFormatter.display(g, context: ctx)
            @MainActor func three() -> PreviewWindowModel {
                let m = PreviewWindowModel(display: live)
                m.codexConnected = true; m.codexDisplay = codexStale; m.codexStatusText = "Connected"
                m.grokConnected = true; m.grokDisplay = grok; m.grokStatusText = "Connected"
                return m
            }
            let pinned = three(); pinned.menuBarChoice = .tool(.codex)
            let twoTools = PreviewWindowModel(display: live); twoTools.codexConnected = true; twoTools.codexDisplay = codexStale
            let only = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil); only.codexConnected = true; only.codexDisplay = codexStale
            let twoOn = three(); twoOn.menuBarPills = MenuBarPills.autoOnly.toggling(.claudeCode).toggling(.grok)
            let oneTool = PreviewWindowModel(display: live)
            let none = PreviewWindowModel(connection: .notConnected(hasOtherStatusLine: false), display: nil)
            let withCursor = three(); withCursor.menuBarPills = MenuBarPills.autoOnly.toggling(.grok)
            // One tool read 70 minutes ago, the others just now: its own time leads its second line, in grey.
            var behindUsage = PreviewStates.codexUsage
            behindUsage.updatedAt = now.addingTimeInterval(-70 * 60)
            for i in behindUsage.limits.indices { behindUsage.limits[i].resetsAt = now.addingTimeInterval(i == 0 ? 2 * 3600 : 2 * 86400 + 3 * 3600) }
            let oneBehind = three(); oneBehind.codexDisplay = UsageFormatter.display(behindUsage, context: ctx)
            for (state, model) in [("three-tools-codex-stale", three()), ("three-tools-codex-stale-picked", pinned), ("two-tools-codex-stale", twoTools), ("codex-stale-only", only),
                                   ("three-tools-two-pills", twoOn), ("one-tool", oneTool), ("nothing-connected", none), ("three-tools-cursor-on-codex", withCursor), ("three-tools-codex-behind", oneBehind)] {
                model.popoverWillOpen()
                if state.hasSuffix("cursor-on-codex") { model.popoverCursor = .tool(.codex) }
                let r = WindowHarness.popover(PopoverView(model: model, openSettings: {}), dark: dark)
                write(r.image, "popover-\(state)-\(sname)")
            }
            // The widgets show the same row text.
            let scheme: ColorScheme = dark ? .dark : .light
            let content = WidgetContent.tool(ToolDisplay(tool: .codex, display: PreviewStates.codexStale))
            for (layout, lname) in [(CardLayout.small, "small"), (.medium, "medium")] {
                let r = ImageRenderer(content: widget(content, layout, scheme).environment(\.colorScheme, scheme))
                r.scale = 2
                write(r.cgImage.map { NSBitmapImageRep(cgImage: $0) }, "widget-\(lname)-codex-stale-\(sname)")
            }
            // All tools with three tools, one of them stale: the compact rows.
            let all = WidgetContent.all([ToolDisplay(tool: .claudeCode, display: PreviewStates.bothLimits),
                                         ToolDisplay(tool: .codex, display: PreviewStates.codexStale), ToolDisplay(tool: .grok, display: PreviewStates.grok)])
            let pair = WidgetContent.all([ToolDisplay(tool: .claudeCode, display: PreviewStates.bothLimits), ToolDisplay(tool: .codex, display: PreviewStates.codexStale)])
            for (name, c) in [("three-tools-codex-stale", all), ("two-tools-codex-stale", pair)] {
                let r = ImageRenderer(content: widget(c, .medium, scheme).environment(\.colorScheme, scheme))
                r.scale = 2
                write(r.cgImage.map { NSBitmapImageRep(cgImage: $0) }, "widget-medium-\(name)-\(sname)")
            }
        }
    }
    exit(0)
}

// `render-docs --popovers <folder>` renders only the popover states, light and dark.
if args.first == "--popovers", args.count == 2 {
    MainActor.assumeIsolated { renderWindows(to: URL(fileURLWithPath: args[1], isDirectory: true), all: true, popoversOnly: true) }
    exit(0)
}

// `render-docs --popovers-and-settings <folder>` renders the popover and Settings states only.
if args.first == "--popovers-and-settings", args.count == 2 {
    MainActor.assumeIsolated { renderWindows(to: URL(fileURLWithPath: args[1], isDirectory: true), all: true, popoversOnly: true, settingsToo: true) }
    exit(0)
}

// `render-docs --windows <folder>` renders every window state, for checking by eye.
if args.first == "--windows", args.count == 2 {
    MainActor.assumeIsolated { renderWindows(to: URL(fileURLWithPath: args[1], isDirectory: true), all: true) }
    exit(0)
}

let out = URL(fileURLWithPath: args.first ?? "docs/images", isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

// A fixed moment and place, so the pictures are the same on every run:
// Thursday Jan 14, 2027, 2:45 PM in Las Vegas (Pacific time), 12-hour clock.
let tz = TimeZone(identifier: "America/Los_Angeles")!
var cal = Calendar(identifier: .gregorian); cal.timeZone = tz
let now = cal.date(from: DateComponents(year: 2027, month: 1, day: 14, hour: 14, minute: 45))!
let ctx = DisplayContext(now: now, timeZone: tz, clock: .twelveHour)

func display(_ s: UsageSnapshot) -> UsageDisplay { UsageFormatter.display(s, context: ctx) }

let normal = display(SampleData.snapshot(now: now, timeZone: tz, age: 4 * 60))
let stale = display(SampleData.snapshot(now: now, timeZone: tz, age: 47 * 60))
let veryStale = display(SampleData.snapshot(now: now, timeZone: tz, age: 7 * 3600))
let warning = display(SampleData.snapshot(now: now, timeZone: tz, session: 64, week: 82, age: 2 * 60))
let critical = display(SampleData.snapshot(now: now, timeZone: tz, session: 97, week: 93, age: 60))
let resetPassed: UsageDisplay = {
    var s = SampleData.snapshot(now: now, timeZone: tz, age: 75 * 60)
    s.limits[0].resetsAt = now.addingTimeInterval(-20 * 60)   // the 5-hour window reset 20 minutes ago
    return display(s)
}()
let weeklyOnly: UsageDisplay = {
    var s = SampleData.snapshot(now: now, timeZone: tz, age: 3 * 60)
    s.limits.removeFirst()
    return display(s)
}()

@MainActor func save<V: View>(_ view: V, _ name: String, scheme: ColorScheme) {
    let r = ImageRenderer(content: view.environment(\.colorScheme, scheme))
    r.scale = 2
    guard let cg = r.cgImage else { print("FAILED \(name)"); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    // PNGs carry no title, author or software text (lesson 4).
    guard let data = rep.representation(using: .png, properties: [:]) else { print("FAILED \(name)"); return }
    try! data.write(to: out.appendingPathComponent(name + ".png"))
    print("wrote \(name).png \(cg.width)x\(cg.height)")
}

/// The widget as Notification Center shows it: the card on its own rounded background.
@MainActor func widget(_ content: WidgetContent, _ layout: CardLayout, _ scheme: ColorScheme) -> some View {
    let size = layout == .small ? CGSize(width: 170, height: 170) : CGSize(width: 364, height: 170)
    return WidgetCard(content: content, layout: layout, live: false)
        .padding(16)
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Palette(scheme).card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.gray.opacity(0.18), lineWidth: 0.5))
        .padding(12)
}

func claude(_ d: UsageDisplay) -> WidgetContent { .tool(ToolDisplay(tool: .claudeCode, display: d)) }
let codexTool = ToolDisplay(tool: .codex, display: display(PreviewStates.codexUsage))
let grokTool = ToolDisplay(tool: .grok, display: display(PreviewStates.grokUsage))
let states: [(String, WidgetContent)] = [
    ("normal", claude(normal)), ("stale", claude(stale)), ("very-stale", claude(veryStale)),
    ("reset-passed", claude(resetPassed)), ("warning", claude(warning)), ("critical", claude(critical)),
    ("weekly-only", claude(weeklyOnly)), ("empty", .waiting(.claudeCode)), ("unavailable", .unavailable),
    // 0.2: Codex, and All tools (Codex at 64% is closest to a limit, so it comes first).
    ("codex", .tool(codexTool)), ("codex-waiting", .waiting(.codex)),
    ("all-tools", .all(ToolDisplay.closestFirst([ToolDisplay(tool: .claudeCode, display: normal), codexTool]))),
    // 0.3: Grok, and All tools with three tools (compact rows).
    ("grok", .tool(grokTool)), ("grok-waiting", .waiting(.grok)),
    ("all-tools-three", .all(ToolDisplay.closestFirst([ToolDisplay(tool: .claudeCode, display: normal), codexTool, grokTool]))),
]

MainActor.assumeIsolated {
    for (scheme, sname) in [(ColorScheme.light, "light"), (.dark, "dark")] {
        for (state, content) in states {
            save(widget(content, .small, scheme), "widget-small-\(sname)-\(state)", scheme: scheme)
            save(widget(content, .medium, scheme), "widget-medium-\(sname)-\(state)", scheme: scheme)
        }
        save(MenuBarPicture().padding(16), "setup-1-menu-bar-\(sname)", scheme: scheme)
        save(NotificationCenterPicture().padding(16), "setup-2-notification-center-\(sname)", scheme: scheme)
        save(WidgetGalleryPicture(sample: normal).padding(16), "setup-3-widget-gallery-\(sname)", scheme: scheme)
    }
    save(WiggleroomMark(.icon).frame(width: 512, height: 512), "icon", scheme: .light)
    // 0.3.0: the menu bar item with one number and with two, as the menu bar draws it.
    for (dark, sname) in [(false, "light"), (true, "dark")] {
        for (name, l, r) in [("one-number", "64%", String?.none), ("two-numbers", "28%", "61%")] {
            let rep = menuBarStrip(style: .chosen, dark: dark, left: l, right: r, scale: 2)
            try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("menu-bar-\(name)-\(sname).png"))
            print("wrote menu-bar-\(name)-\(sname).png")
        }
    }
    renderWindows(to: out, all: false)
}
