# How Wiggleroom is built

A short map of the app as it is today (0.2.3), kept up to date at every build phase. 0.3.0 adds Grok as a third reader and lets you pick the menu bar's tool from the popover. Parts marked *planned* aren't built yet.

## Overview

```mermaid
flowchart LR
  subgraph Mac["Your Mac (no network code anywhere)"]
    CC["Claude Code"] -- "status line JSON (stdin)" --> H["wiggleroom-statusline helper"]
    H -- "numbers only, 0600" --> U["usage.json<br/>(Wiggleroom's folder)"]
    CX["Codex"] -- "writes its session log" --> R["~/.codex/sessions/…/rollout-*.jsonl"]
    GK["Grok Build (planned)"] -- "writes its log" --> GL["~/.grok/logs/unified.jsonl"]
    U --> A["Wiggleroom app"]
    R -- "tail read, usage events only" --> A
    GL -. "planned: tail read, billing event only" .-> A
    A -- "one snapshot per tool" --> G["App Group: snapshots.json<br/>(+ snapshot.json for 0.1)"]
    G --> W["Widgets"]
    A --> M["Menu bar item + popover"]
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

1. **A tool replies.** Claude Code, Codex (and, planned, Grok Build) finish a turn.
2. **Numbers are written.** Claude Code pipes its status line JSON to Wiggleroom's helper, which keeps only `rate_limits` and the time. Codex writes a `token_count` event into its own session log. Grok Build writes a "billing: fetched credits config" line into its own log (planned).
3. **A watcher notices.** File system events, no polling loop. Each watcher checks its own health every minute and after sleep, wake and user switching, and re-arms itself.
4. **A reader copies out numbers.** Tool logs are opened read-only, only their last 256 KB is read, and only the matching event lines are parsed. Nothing else from those files is kept, logged or shown.
5. **The last good snapshot is kept.** A failed or empty read never replaces good numbers. Old numbers show an "As of" time that turns amber, then dims.
6. **The widgets' file is written.** One snapshot per connected tool, written atomically to the App Group folder.
7. **The screen updates.** The menu bar shows the tool picked in Settings ("Highest of my tools" by default). That tool is also the popover's top row.
8. **Alerts.** At the thresholds the user sets, at most one per level, tool and window.

## Appendix A: Placement

| What | Where it lives | Why | Who can read it |
| --- | --- | --- | --- |
| Claude Code numbers | `~/Library/Application Support/<Wiggleroom folder>/usage.json`, 0600 | Written by the helper, read by the app | Your user account |
| Codex's last good numbers | `codex.json` in the same folder, 0600 | Survive a restart without re-reading Codex's log | Your user account |
| Widget data | The App Group container (`snapshots.json`, plus `snapshot.json` for 0.1) | Widgets can't read the app's private folder | The app and its widgets |
| Codex's log | `~/.codex/sessions/`, owned by Codex | Read-only, never changed, moved or locked | Codex, and Wiggleroom when connected |
| Grok Build's log (planned) | `~/.grok/logs/unified.jsonl`, owned by Grok | Same rules as Codex | Grok, and Wiggleroom when connected |
| Settings and choices | The app's user defaults | Remembered across relaunches | Your user account |

Nothing goes to a server: the app, helper and widgets contain no network or Keychain code, and CI checks that.

## Appendix B: Limits and thresholds

| Number | Value | Where in the code | When to change it |
| --- | --- | --- | --- |
| Tail read of a tool log | 256 KB | `CodexReader.tailBytes` | If a tool logs so much between usage events that the newest one is often further back |
| Look-back for log files | 7 days | `CodexReader.lookBack` | If a tool keeps one session file open longer |
| Most files opened per read | 24 | `CodexReader.maxFiles` | Many Codex windows at once |
| "As of" turns amber | 30 minutes | `UsageDisplay.staleAfter` | If people find it too eager |
| "As of" dims | 6 hours | `UsageDisplay.veryStaleAfter` | Same |
| Passed resets kept | 7 days | `SnapshotPolicy.keepPassedFor` | Same |
| Bar color | amber from 75%, red from 90% | `UsageDisplay` | Only with a design change |
| Default alert | 90% | `AlertSettings.default` | Users set their own |
| Widget timeline step | 15 minutes | `TimelinePlan.step` | WidgetKit budget changes |
| Watcher health check | 60 seconds | `UsageWatcher`, `CodexWatcher` | If recovery should be faster |

## Appendix C: Failure modes

| Step | What can go wrong | What you see | How it recovers | Covered by |
| --- | --- | --- | --- | --- |
| 1-2 | The tool isn't installed, or hasn't replied yet | "not found" or "waiting" in Settings, no numbers | Numbers appear after the next reply | `CodexReaderTests.swift`, `ConnectionTests.swift` |
| 2 | The tool changes its log format | Last good numbers, "As of" going stale, "needs an update" in Settings | An app update | `CodexReaderTests.swift` |
| 2 | Signed in without plan limits (API key) | A plain sentence, never 0% | None needed | `CodexReaderTests.swift` |
| 3 | A watcher dies (sleep, a deleted folder) | The popover footer says what isn't watched | Self-check every minute and on wake | `PopoverTests.swift` (footer lines); the restart itself is a real-Mac check |
| 4 | A half-written or huge log line | Nothing changes | Skipped, the next read tries again | `CodexReaderTests.swift` |
| 4 | A log full of private text | Only numbers ever leave the reader | By design | `CodexReaderTests.swift` (fake-secrets test) |
| 5 | Implausible numbers or times | Ignored | The last good snapshot stays | `PolicyTests.swift` |
| 6 | No App Group (unsigned build) | Widgets show no numbers | A signed build | `ConnectionTests.swift` |
| 7 | Text wider than the popover or widget | Cut-off text | Shorter versions of the line | `WindowLayoutTests.swift`, `WidgetTests.swift` |
| 8 | The same alert twice | One alert only | Per-window record | `AlertAndTimelineTests.swift` |
