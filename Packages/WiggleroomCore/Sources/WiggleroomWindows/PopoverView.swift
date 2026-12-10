import WiggleroomCore
import WiggleroomUI
import SwiftUI

/// The menu bar item's popover: the connected tools (the one the menu bar shows first; compact
/// when two have numbers), one footer line per watcher state, Settings… and Quit.
public struct PopoverView<Model: WindowModel>: View {
    @ObservedObject var model: Model
    let openSettings: () -> Void
    @Environment(\.colorScheme) private var scheme

    public init(model: Model, openSettings: @escaping () -> Void) {
        self.model = model
        self.openSettings = openSettings
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PopoverCards(model: model)
                .layoutProbe("popover: card")
            Divider()
            ForEach(model.watcherLines, id: \.text) { line in
                Label(line.text, systemImage: line.ok ? "dot.radiowaves.left.and.right" : "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Settings…", action: openSettings)
                Spacer()
                Button("Quit Wiggleroom") { model.quit() }
            }
        }
        .padding(16)
        .frame(width: WindowSizes.popoverWidth)
        // As tall as the content, never taller: one row and no gap for a weekly-only plan.
        .fixedSize(horizontal: false, vertical: true)
        .layoutProbe("popover: content")
        .background(Palette(scheme).card)
    }
}

/// The popover's cards: every connected tool, the menu bar's tool first, and (with two or more
/// tools, or a pinned one) the marks that pick the menu bar's tool. The layout tests measure
/// this same view on its own to check the popover doesn't stretch it.
public struct PopoverCards<Model: WindowModel>: View {
    @ObservedObject var model: Model
    /// Which mark has the keyboard focus. Only the Tab key should put it on one (0.3.0).
    @FocusState private var markFocus: MenuBarChoice?
    @Environment(\.layoutRecorder) private var recorder
    @State private var anchor = WindowAnchor()

    public init(model: Model) {
        self.model = model
    }

    /// Connected tools that have no numbers yet.
    var waitingTools: [Tool] {
        model.connectedTools.filter { t in !model.toolDisplays.contains { $0.tool == t } }
    }

    /// Picking from the popover sets the model's choice, which the menu bar item follows.
    public var picker: MenuBarPicker {
        MenuBarPicker(choice: model.menuBarChoice, select: { choice in
            model.menuBarChoice = choice
            // A click with the pointer never leaves a focus ring behind. A pick from the
            // keyboard keeps the focus where it is, so the next key press still works.
            if PopoverFocus.isPointer(PopoverFocus.currentEvent()), !PopoverFocus.giveBack(in: anchor.window) { markFocus = nil }
        }, focus: $markFocus)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.toolDisplays.isEmpty && model.connectedTools.isEmpty {
                UsageCard(content: model.cardContent, layout: .popover, live: true)
                // A pinned tool with nothing connected: the pin can still be undone here.
                if model.menuBarChoice != .highest { HighestOfMyToolsRow(picker: picker) }
            } else {
                let plan = model.menuBarChoice.popoverPlan(tools: model.toolDisplays, waiting: waitingTools)
                ToolBlocks(plan: plan, live: true, picker: plan.showsPicker ? picker : nil)
            }
            // The pinned tool isn't connected, so no row has the checkmark: say why the menu bar shows a dash.
            if let note = model.menuBarChoice.notConnectedNote(connected: model.connectedTools) {
                Label(note, systemImage: "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutProbe("popover: not connected note")
            }
        }
        .background(WindowAnchorView(anchor: anchor).frame(width: 0, height: 0).accessibilityHidden(true))
        .onChange(of: markFocus) { _, now in
            // Only the keyboard may put the focus (and its ring) on a mark. macOS hands it to the
            // first control by itself when the popover opens, sometimes a moment later: give it back.
            if now != nil, !PopoverFocus.isKeyboard(PopoverFocus.currentEvent()) {
                // (Through the window when it is known, so Tab keeps its starting place.)
                if !PopoverFocus.giveBack(in: anchor.window) { markFocus = nil }
                recorder?.recordFocus(nil)
            } else {
                recorder?.recordFocus(now?.rawValue)
            }
        }
    }
}
