# How Wiggleroom is built

A short map of the app as it is today, kept up to date at every build phase. This page describes 0.3.0, which adds Grok as a third tool (in the popover, the menu bar, the widgets and alerts) and lets you pick the menu bar's tool from the popover.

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
    P["Menu bar shows:<br/>Highest of my tools, or the tool you pick"] --> M
    M -- "click a tool's row" --> P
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
5. **The last good snapshot is kept.** A failed or empty read never replaces good numbers. Old numbers show an "As of" time that turns amber, then dims.
6. **The widgets' file is written.** One snapshot per connected tool (Claude Code, Codex, Grok), written atomically to the App Group folder. The app builds that list in one place, from a switch over every tool, and alerts use the same list, so a tool can't be in one and missing from the other.
   - **The widget's Tool setting:** Claude Code, Codex, Grok or All tools.
   - **All tools, medium size:** two tools get a row each with the reset time on its own line. Three tools get compact rows, with the reset time next to the tool's name, because three of the roomier rows don't fit the widget's 332 x 138 points. The reset text shortens before anything is cut off.
   - **An older widget** (0.2) skips a tool it doesn't know, so a downgrade keeps working.
7. **The screen updates.** The popover lists every connected tool, Grok included. The menu bar shows one percent:
   - **Which tool:** "Highest of my tools" by default, or one tool you pick ("pinned"). You pick it by clicking a tool's row in the popover (the row gets a checkmark), or in Settings under "Menu bar shows". The list is built from the app's tool list, so a tool added later joins it by itself. The choice is saved in the app's settings.
   - **The selection always wins:** a pinned tool that is waiting, has no numbers or isn't connected shows an empty gauge and a dash, and the tooltip says why. It never shows another tool's percent. Only "Highest of my tools" picks a tool by itself. One function (`MenuBarState`) works out the text, the gauge and the tooltip, so this rule is tested in one place.
   - **The popover's top row** is the menu bar's tool, even while that tool waits for numbers.
   - **No focus ring you didn't ask for:** with "Keyboard navigation" on, macOS gives the keyboard focus to a window's first control when it opens, which put a blue ring on the top row's mark. Right after showing the popover the app takes the focus off again (`PopoverFocus`). A mark keeps the keyboard focus only when a key press put it there, so a focus macOS hands out a moment later is given back too, and so is the focus after a click with the pointer. The Tab key still starts at the top mark, and VoiceOver's own cursor is not affected.
8. **Alerts.** At the thresholds the user sets, at most one per level, tool and window.

## Appendix A: Placement

| What | Where it lives | Why | Who can read it |
| --- | --- | --- | --- |
| Claude Code numbers | `~/Library/Application Support/<Wiggleroom folder>/usage.json`, 0600 | Written by the helper, read by the app | Your user account |
| Codex's last good numbers | `codex.json` in the same folder, 0600 | Survive a restart without re-reading Codex's log | Your user account |
| Widget data | The App Group container (`snapshots.json`, plus `snapshot.json` for 0.1) | Widgets can't read the app's private folder | The app and its widgets |
| Codex's log | `~/.codex/sessions/`, owned by Codex | Read-only, never changed, moved or locked | Codex, and Wiggleroom when connected |
| Grok's last good numbers | `grok.json` in the same folder, 0600 | Survive a restart without re-reading Grok Bot's cache | Your user account |
| Which tools are connected (Codex, Grok) | The app's user defaults | Connecting is an opt-in, remembered across relaunches | Your user account |
| Grok Bot's weekly-usage cache | Grok Bot's own folder under `~/Library/Application Support/`, owned by Grok Bot | Read-only, never changed, moved or locked. Only that one file is opened | Grok Bot, and Wiggleroom when connected |
| Settings and choices (alerts, menu bar on or off, which tool the menu bar shows) | The app's user defaults | Remembered across relaunches. The menu bar's tool is saved as one word (`highest` or the tool's id) | Your user account |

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
| "As of" turns amber | 30 minutes | `UsageDisplay.staleAfter` | If people find it too eager |
| "As of" dims | 6 hours | `UsageDisplay.veryStaleAfter` | Same |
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
| 7 | The pinned tool is waiting, has no numbers or isn't connected | An empty gauge and a dash in the menu bar, with the reason in the tooltip. Never another tool's percent | Its percent shows as soon as it has one, or pick another tool in the popover | `MenuBarChoiceTests.swift` (every tool, every way of having no number, every mix of the other tools) |
| 7 | macOS gives the keyboard focus to the popover's first control as it opens (Keyboard navigation on) | No focus ring until you press Tab | By design: the app clears the focus right after showing the popover, and a mark keeps it only after a key press | `PopoverFocusTests.swift` (which mark has the focus, in a window that is never shown). These tests only really run where there is no screen, so not on CI; the real ring is a real-Mac check |
| 6 | Three tools in the medium widget | Three compact rows, nothing cut off | The reset text shortens first | `WidgetTests.swift` (each row measured at 332 x 138, with the longest texts) |
| 6 | A widget set to a tool with no numbers | The tool's name and "No numbers yet", with where to look in Settings. Never another tool's numbers | Numbers appear once the tool is connected and has some | `WidgetTests.swift` |
| 7 | The saved choice names a tool this version doesn't have | "Highest of my tools" | By design | `MenuBarChoiceTests.swift` |
| 7 | Text wider than the popover or widget | Cut-off text | Shorter versions of the line | `WindowLayoutTests.swift`, `MenuBarPickTests.swift`, `WidgetTests.swift` |
| 8 | The same alert twice | One alert only | Per-window record | `AlertAndTimelineTests.swift` |

## How the windows are tested without showing them

The layout tests and the docs pictures build each window and the popover's content, lay them out at their real size and draw them into a picture. Nothing is ever put on the screen, the same way the widget pictures are made.

- **A guard in the tests** replaces every AppKit call that shows a window or takes focus. In a normal test run it blocks the call and fails the test that made it (`ScreenGuard.swift`, `NoVisibleWindowTests.swift`).
- **A scan** fails if test, render or shared window code names such a call outside the one opt-in part.
- **Opt-in only:** one test shows a real popover, far off screen, to check AppKit sizes it to its content. It runs only with `WIGGLEROOM_VISIBLE_WINDOW_TESTS=1`, which is never set by default or on CI.
