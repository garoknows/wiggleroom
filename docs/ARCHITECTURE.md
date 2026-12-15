# How Wiggleroom is built

A short map of the app as it is today, kept up to date at every build phase. This page describes 1.0.1. It is 1.0.0 with one change: the widgets' "As of" time follows the list's rule (orange only without current numbers; the 30-minute amber rule is gone). 1.0.0 is 0.3.0 plus the compact one-click list and Settings, the name "Claude" for the first tool, and the fixes from 0.3.0's real-Mac check. (Before 1.0.0 was numbered, this work was 0.3.1: 0.3.0 plus the fixes from its real-Mac check: no keyboard focus in Settings until a key is pressed there, no reset time that has passed, the same state in Settings as in the popover, Tab skipping tools without current numbers, and a menu bar item of one width per mode.) 0.3.0 adds Grok as a third tool (in the popover, the menu bar, the widgets and alerts), lets you pick the menu bar's tool from the popover with a click or the Tab key, can show two numbers in the menu bar, and has the squiggle as its mark.

## Overview

```mermaid
flowchart LR
  subgraph Mac["Your Mac (no network code anywhere)"]
    CC["Claude Code"] -- "status line JSON (stdin)" --> H["wiggleroom-statusline helper"]
    H -- "numbers only, 0600" --> U["usage.json<br/>(Wiggleroom's folder)"]
    CX["Codex"] -- "writes its session log" --> R["~/.codex/sessions/…/rollout-*.jsonl"]
    GK["Grok Bot"] -- "keeps a small weekly-usage cache for itself" --> GL["Grok Bot's cache folder<br/>(one small file)"]
    U --> A["Wiggleroom app"]
    R -- "tail read, usage events only" --> A
    GL -- "that one file only: percent, reset, time of reading" --> A
    A -- "one snapshot per connected tool" --> G["App Group: snapshots.json<br/>(+ snapshot.json for 0.1)"]
    G --> W["Widgets"]
    A --> M["Menu bar item + popover"]
    P["Menu Bar pills:<br/>Auto (the highest of the tools), or one or two tools<br/>(one number, or two in list order)"] --> M
    M -- "click a tool's row, or press Tab" --> P
  end
```

## Workflow: a reply turns into numbers on screen

```mermaid
flowchart TD
  S1["1. A tool replies"] --> S2["2. Its numbers are written on the Mac"]
  S2 --> S3["3. A watcher notices the change"]
  S3 --> S4["4. A reader copies out only the numbers"]
  S4 --> S5["5. The app keeps the last good snapshot per tool"]
  S5 --> S6["6. The App Group file is written for the widgets"]
  S6 --> S7["7. The menu bar shows the chosen tool, the popover shows all"]
  S7 --> S8["8. Alerts fire once per threshold, tool and window"]
```

1. **A tool replies.** Claude Code or Codex finishes a turn, or Grok Bot refreshes its own view of your weekly usage.
2. **Numbers are written.** Claude Code pipes its status line JSON to Wiggleroom's helper, which keeps only `rate_limits` and the time. Codex writes a `token_count` event into its own session log. Grok Bot rewrites its weekly-usage cache: a small file with the percent used, the reset time and the time of the reading. That number is the one weekly pool that Grok Bot, Grok Build and the Grok apps share, so the row is named "Grok".
3. **A watcher notices.** File system events, no polling loop. Each watcher checks its own health every minute and after sleep, wake and user switching, and re-arms itself. The Grok watcher asks only "did this folder change", never which file.
4. **A reader copies out numbers.**
   - **Codex:** its log is opened read-only, only the last 256 KB is read, and only the matching event lines are parsed.
   - **Grok:** the cache sits next to Grok Bot's cached conversations, and its file name holds the account's sign-in ID. So the reader finds it by matching names in code, keeps no name, opens only that one file (read-only, at most 64 KB), and decodes only three numbers and one yes or no (whether the plan has an included limit). The file is internal to Grok Bot and not documented by xAI, so its version number is checked: a version or shape Wiggleroom doesn't know shows "format changed", never a guessed number.
   - Nothing else from those files is kept, logged or shown.
5. **The last good snapshot is kept.** A failed or empty read never replaces good numbers. Old numbers keep their "As of" time in grey, and their bars dim after 6 hours. Orange is only for a tool without current numbers (waiting, or its limit has reset since it last reported); the list and the widgets ask one shared rule for that, `NumbersWarning`.
6. **The widgets' file is written.** One snapshot per connected tool (Claude, Codex, Grok), written atomically to the App Group folder. The app builds that list in one place, from a switch over every tool, and alerts use the same list, so a tool can't be in one and missing from the other.
   - **The widget's Tool setting:** Claude, Codex, Grok or All tools.
   - **All tools, medium size:** two tools get a row each with the reset time on its own line. Three tools get compact rows, with the reset time next to the tool's name, because three of the roomier rows don't fit the widget's 332 x 138 points. The reset text shortens before anything is cut off.
   - **An older widget** (0.2) skips a tool it doesn't know, so a downgrade keeps working.
7. **The screen updates.** The popover lists every connected tool, Grok included. The menu bar shows Wiggleroom's squiggle and one percent, or two percents with the squiggle between them:
   - **Which tool: the pills.** Every choice is one click (the UI spec of Dec 12, 2026): each tool's row in the popover has a checkbox on the right, with one more for **Auto: Highest** in its footer, and Settings > Menu Bar > Show has the same choices as pills: Claude, Codex, Grok, Auto and **Off**. One tool on is one number, two are two numbers in list order, and a third turns off the one turned on longest ago. Turning off the last tool switches to Auto (the highest of the tools), and Auto can't be turned off by itself. Off takes the item out of the menu bar, for people who only use the widget; Settings then shows a Quit row, since there is no list to quit from. The rules are one value, `MenuBarPills`, so both places always agree, and settings saved by 0.3.0 carry over through it (a picked tool is its pill, two numbers are two pills, "Highest of my tools" is Auto). There are no dropdowns anywhere; a test fails if one appears.
   - **The keys:** with the popover open, Tab moves the one-number pick to the next choice that has a number to show, and Shift-Tab goes back. The order is fixed (Auto, Claude, Codex, Grok) and wraps. It skips tools that aren't connected and every choice that would show a dash: a tool waiting for its first numbers, or one whose numbers are older than its last reset (`ToolDisplay.hasCurrentNumbers`). The arrow keys move a row cursor, and Space or Return checks or unchecks that row, so two numbers can be set from the keyboard. Each change is saved and announced to VoiceOver. A table of keys (`PopoverKeys`) decides what a key does. Settings (Command-comma), Check Again (Command-R), Quit (Command-Q) and Escape have keys of their own.
   - **The list never reorders:** the popover lists the connected tools in one fixed order, Claude, Codex, Grok, whatever is picked and whatever the percents are.
   - **The menu bar item** is one picture (`MenuBarArt.item`) with a fixed width per mode: the squiggle, a 3-point gap and room for "100%" in digits of one width, with the number against the squiggle; or two numbers with the squiggle between them, each against it. The width changes only between one number and two, so the icons beside it and the popover's arrow hold still.
   - **The selection always wins:** a pinned tool that is waiting, has no numbers or isn't connected shows a dash, and the tooltip says why. It never shows another tool's percent. Only "Highest of my tools" picks a tool by itself. One function (`MenuBarState`) works out the text and the tooltip, so this rule is tested in one place. With two numbers each side follows the rule by itself.
   - **A tool that is behind the others** (its reading is older than the footer's "As Of" covers) starts its second line with its own time, "As Of 11:26 AM · Resets Tue 11:10 AM", in grey like the rest. Orange is only for a tool without current numbers. A row's second line follows one Title Case pattern and never names the limit ("Resets Tomorrow 1:00 AM").
   - **No focus ring you didn't ask for:** nothing in the popover takes the keyboard focus (its buttons and checkboxes are kept out of it, and its keys go through the table), so nothing there can show a ring as it opens.
   - **The same in Settings and the setup window (0.3.1):** both are a `QuietFocusWindow`. A control there may take the keyboard focus only because of a key press or a click made in that window within the last second. Opening the window is neither, so nothing has the focus and no button has a ring (in 0.3.0, Claude's "Disconnect…" had it). Tab still walks the controls, and with VoiceOver on the window lets the focus follow VoiceOver's cursor. What the tests prove is the window's rule; that macOS hands out the opening focus through this rule on a real Mac is a real-Mac check.
   - **A stale tool (0.3.1):** when a tool's numbers are older than its last reset, its row says "No new numbers since Nov 12" and shows no percent. (When Claude Code has dropped a limit after its reset but keeps replying about the other one, the time of that limit's last reading isn't kept, so the row says "No new numbers since the reset".) A reset time that has passed is never shown. Settings > Tools shows the same state from one rule (`ToolStatusLine.row`): no green checkmark and the same words in orange, also for a tool waiting for its first numbers.
   - **The mark:** one squiggle, a bold line with two gentle bends, in black and white only. The same numbers (`Squiggle`) draw the app icon (white on a black rounded square), the menu bar picture (a template image, so macOS colors it for light, dark and tinted bars), the mark inside the app (in the text color) and `site/icon.svg`.
   - **Links:** Settings has the only links (Releases, Sponsor, Help, and Details, which opens the privacy page). Each is a fixed github.com address that opens in the browser. The app itself still has no network code.
8. **Alerts.** At the thresholds the user sets, at most one per level, tool and window.

## Appendix A: Placement

| What | Where it lives | Why | Who can read it |
| --- | --- | --- | --- |
| Claude numbers | `~/Library/Application Support/<Wiggleroom folder>/usage.json`, 0600 | Written by the helper, read by the app | Your user account |
| Codex's last good numbers | `codex.json` in the same folder, 0600 | Survive a restart without re-reading Codex's log | Your user account |
| Widget data | The App Group container (`snapshots.json`, plus `snapshot.json` for 0.1) | Widgets can't read the app's private folder | The app and its widgets |
| Codex's log | `~/.codex/sessions/`, owned by Codex | Read-only, never changed, moved or locked | Codex, and Wiggleroom when connected |
| Grok's last good numbers | `grok.json` in the same folder, 0600 | Survive a restart without re-reading Grok Bot's cache | Your user account |
| Which tools are connected (Codex, Grok) | The app's user defaults | Connecting is an opt-in, remembered across relaunches | Your user account |
| Grok Bot's weekly-usage cache | Grok Bot's own folder under `~/Library/Application Support/`, owned by Grok Bot | Read-only, never changed, moved or locked. Only that one file is opened | Grok Bot, and Wiggleroom when connected |
| Settings and choices (alerts, menu bar on or off, which tool or two tools the menu bar shows) | The app's user defaults | Remembered across relaunches. Each pick is saved as one word (`highest` or the tool's id). The right pick is saved only while two numbers are shown | Your user account |

Nothing goes to a server: the app, helper and widgets contain no network or Keychain code, and CI checks that.

## Appendix B: Limits and thresholds

| Number | Value | Where in the code | When to change it |
| --- | --- | --- | --- |
| Tail read of a tool log | 256 KB | `CodexReader.tailBytes` | If a tool logs so much between usage events that the newest one is often further back |
| Look-back for log files | 7 days | `CodexReader.lookBack` | If a tool keeps one session file open longer |
| Most files opened per read | 24 | `CodexReader.maxFiles` | Many Codex windows at once |
| Biggest Grok cache file read | 64 KB (the real file is under 1 KB) | `GrokBotCacheReader.maxBytes` | If Grok Bot's cache grows, which would also mean a new format |
| Grok cache version understood | 3 | `GrokBotCacheReader.acceptedSchemaVersions` | When Grok Bot changes the file and the new shape has been checked |
| Oldest Grok reading used | 7 days | `GrokBotCacheReader.lookBack` | With Codex's look-back |
| Furthest Grok reset from its reading | 8 days | `GrokBotCacheReader.longestWeek` | If Grok's pool stops being weekly |
| A tool gets its own "As of" time next to fresher tools | 30 minutes | `Freshness.staleAfter` | If people find it too eager |
| Bars dim | 6 hours | `Freshness.veryStaleAfter` | Same |
| Passed resets kept | 7 days | `SnapshotPolicy.keepPassedFor` | Same |
| Bar color | amber from 75%, red from 90% | `UsageDisplay` | Only with a design change |
| Default alert | 90% | `AlertSettings.default` | Users set their own |
| Medium widget's content area | 332 x 138 points | `WidgetTests.medium` (the fit tests) | Only if Apple changes the widget sizes |
| Rows in the medium widget's All tools view | up to 3; compact rows from 3 | `AllToolsRows.widgetBody` | When a fourth tool is added: three is all that fits |
| Widget timeline step | 15 minutes | `TimelinePlan.step` | WidgetKit budget changes |
| Watcher health check | 60 seconds | `UsageWatcher`, `CodexWatcher`, `GrokWatcher` | If recovery should be faster |

## Appendix C: Failure modes

| Step | What can go wrong | What you see | How it recovers | Covered by |
| --- | --- | --- | --- | --- |
| 1-2 | The tool isn't installed, or hasn't replied yet | "not found" or "waiting" in Settings, no numbers | Numbers appear after the next reply | `CodexReaderTests.swift`, `GrokBotCacheReaderTests.swift`, `ConnectionTests.swift` |
| 2 | The tool changes its log or cache format | Last good numbers, "As of" going stale, "needs an update" in Settings | An app update | `CodexReaderTests.swift`, `GrokBotCacheReaderTests.swift` |
| 2 | Signed in without plan limits (API key, or no included limit) | A plain sentence, never 0% | None needed | `CodexReaderTests.swift`, `GrokBotCacheReaderTests.swift` |
| 2 | Grok's cache has a reading but no percent | "needs an update", never 0% | An app update | `GrokBotCacheReaderTests.swift` |
| 2 | Grok says the account has no included limit, after showing numbers | The old percent is dropped, and Settings says so | Numbers return with the next reading that has a limit | `GrokBotCacheReaderTests.swift` (`GrokPolicyTests`) |
| 2 | Grok Bot hasn't run for over a week | Last good numbers, dimmed | Numbers return when Grok Bot next updates | `GrokBotCacheReaderTests.swift` |
| 3 | A watcher dies (sleep, a deleted folder) | The popover footer says what isn't watched | Self-check every minute and on wake | `PopoverTests.swift` (footer lines); the restart itself is a real-Mac check |
| 4 | A half-written or huge log line | Nothing changes | Skipped, the next read tries again | `CodexReaderTests.swift` |
| 4 | A log full of private text | Only numbers ever leave the reader | By design | `CodexReaderTests.swift` (fake-secrets test) |
| 4 | Grok's cache file name holds the account ID, and its neighbours are conversations | No name and no other file ever leaves the reader or gets opened | By design | `GrokBotCacheReaderTests.swift` (fake account ID and conversation files, and a record of every file the reader asks to open) |
| 4 | A link, a folder or an oversized file where Grok's cache should be | Nothing is read | The next good cache is read | `GrokBotCacheReaderTests.swift` |
| 5 | Implausible numbers or times | Ignored | The last good snapshot stays | `PolicyTests.swift` |
| 6 | No App Group (unsigned build) | Widgets show no numbers | A signed build | `ConnectionTests.swift` |
| 7 | The pinned tool is waiting, has no numbers or isn't connected | A dash in the menu bar, with the reason in the tooltip. Never another tool's percent. With two numbers, a dash on that side only | Its percent shows as soon as it has one, or pick another tool in the popover | `MenuBarChoiceTests.swift` (every tool, every way of having no number, every mix of the other tools), `MenuBarSidesTests.swift` (every pair of picks) |
| 7 | Tab is pressed with one connected tool, or with nowhere else that has a number | Nothing changes | By design | `MenuBarSidesTests.swift`, `StaleNumbersTests.swift`, `UISpecTests.swift` |
| 7 | A connected tool has no current numbers (waiting, or not heard from since its limit reset) | Tab skips it; its checkbox still works with a click and the menu bar shows a dash | It is a stop again as soon as it has a percent | `StaleNumbersTests.swift`, `UISpecTests.swift` |
| 7 | A tool's limit has reset since its last reading | "No new numbers since <day>", no percent, never the old reset time; in the popover the same in orange ("No New Numbers Since <day>"); in Settings no checkmark and a short orange "Since <day>" | The tool's next reply | `StaleNumbersTests.swift`, `Fixes031Tests.swift`, `DisplayTests.swift` |
| 7 | The menu bar's value changes ("0%", "47%", "100%", a dash) | The item keeps its width; only switching between one and two numbers changes it | By design | `Fixes031Tests.swift` (every value and pair measured, the squiggle in the same pixels) |
| 7 | macOS gives the keyboard focus to a control as Settings or the setup window opens (Keyboard navigation on) | The window refuses: nothing has the focus or a ring | By design: only a key press or a click in the window may move the focus | `Fixes031Tests.swift` (in a window that is never shown; the real ring is a real-Mac check) |
| 7 | Settings saved by 0.3.0 hold "Highest" on one side and a tool on the other, or an unknown right pick | One pill for the tool that is there (or Auto with none): never Auto and a tool together | By design | `PillsTests.swift` |
| 7 | Two numbers at their widest (`100% ⌇ 100%`) | Both numbers and the squiggle, nothing cut off, in the item's fixed two-number width | By design | `UISpecTests.swift` (every pair is drawn and its ink checked) |
| 7 | macOS gives the keyboard focus to the popover's first control as it opens (Keyboard navigation on) | No focus ring: no control in the popover can take the focus | By design | `UISpecTests.swift` (reads the views: every button and checkbox there is kept out of the focus). The real ring is a real-Mac check |
| 6 | Three tools in the medium widget | Three compact rows, nothing cut off | The reset text shortens first | `WidgetTests.swift` (each row measured at 332 x 138, with the longest texts) |
| 6 | A widget set to a tool with no numbers | The tool's name and "No numbers yet", with where to look in Settings. Never another tool's numbers | Numbers appear once the tool is connected and has some | `WidgetTests.swift` |
| 7 | The saved choice names a tool this version doesn't have | "Highest of my tools" | By design | `MenuBarChoiceTests.swift` |
| 7 | Text wider than the popover, Settings or a widget | Cut-off text | Shorter versions of the line; a button as wide as its title needs | `UISpecTests.swift` (every row and button measured in every state), `WidgetTests.swift` |
| 8 | The same alert twice | One alert only | Per-window record | `AlertAndTimelineTests.swift` |

## How the windows are tested without showing them

The layout tests and the docs pictures build each window and the popover's content, lay them out at their real size and draw them into a picture. Nothing is ever put on the screen, the same way the widget pictures are made.

- **A guard in the tests** replaces every AppKit call that shows a window or takes focus. In a normal test run it blocks the call and fails the test that made it (`ScreenGuard.swift`, `NoVisibleWindowTests.swift`).
- **A scan** fails if test, render or shared window code names such a call outside the one opt-in part.
- **Settings is compact (the UI spec of Dec 12, 2026):** 340 points wide, as tall as its content and never more than 560, with no scroll view, no grouped Form and no dropdown. Plain sections with small headers; every row is 24 points tall. `UISpecTests.swift` measures every state in light and dark. The popover is 280 points wide.
- **Alignment is measured too:** every label starts 16 points in, every row's last control ends on the right edge with any others right beside it, every control is centered on its row, every button on the right of a section has one width (Show How… exactly spans Reveal and Delete…), no button is narrower than its title, and every title comes from one list that a test checks for Title Case (`UIText`; sentences are in `UICaptions`).
- **Opt-in only:** one test shows a real popover, far off screen, to check AppKit sizes it to its content. It runs only with `WIGGLEROOM_VISIBLE_WINDOW_TESTS=1`, which is never set by default or on CI.
