# Wiggleroom

**Every AI coding limit in one glance, in Mac Notification Center.** See how much of your Claude, Codex and Grok plans' limits you've used, and when each one resets, without opening anything.

<p>
  <img src="docs/images/widget-medium-dark-all-tools-three.png" width="364" alt="Wiggleroom medium widget in dark mode, All tools: Codex 64% used this week, resets Monday 1:00 AM; Claude 41% used this week, resets Monday 1:00 AM; Grok 27% used this week, resets Sunday 7:45 PM; as of 2:39 PM">
  <img src="docs/images/widget-small-light-normal.png" width="170" alt="Wiggleroom small widget in light mode: Claude 41%, resets Mon 1:00 AM">
</p>

Wiggleroom is a free, open-source widget (plus an optional menu bar item) for people who use **Claude Code** on a Pro, Max or Ultra plan, **Codex** with a ChatGPT plan, **Grok** (through the Grok Bot app), or any mix of them. It shows the same numbers as each tool's own usage display.

- **No sign-in, no tokens, no internet.** Wiggleroom has no network code at all. It never reads your Claude, Codex or Grok login, the Keychain or browser cookies.
- **Keeps almost nothing.** Only the percent used, the reset times, the limit names and when they were updated, for each tool.
- **Leaves your setup alone.** Your existing Claude Code status line keeps working exactly as before, and Disconnect puts your settings back. Connecting Codex or Grok changes nothing in them.
- **Only what's already on your Mac.** A tool is added only when it hands its limits to Wiggleroom or writes them on your Mac itself. [Which tools are supported, how solid each source is, and which are coming](docs/TOOLS.md).

[Website](https://garoknows.github.io/wiggleroom/) · [Download](https://github.com/garoknows/wiggleroom/releases) · [Install guide](docs/INSTALL.md) · [Tools](docs/TOOLS.md) · [Privacy](docs/PRIVACY.md)

## How it works

Every time Claude Code gets a reply, it hands a small bundle of information to its [status line](https://code.claude.com/docs/en/statusline), the optional line under the prompt. For Pro, Max and Ultra plans, that bundle includes your plan's usage: how much of the 5-hour and weekly limits you've used, and when each resets. This is a documented Claude Code feature.

When you click **Connect to Claude Code**, Wiggleroom adds a tiny helper to that status line. On each update the helper:

1. keeps only the usage numbers and the time (nothing else from the bundle),
2. saves them to a private file on your Mac,
3. runs your previous status line command, if you had one, with the same input, so what you see in Claude Code doesn't change.

The Wiggleroom app notices the new file, checks it, and passes it to the widget.

**Codex** works differently, because it has no status line command yet. After each reply, Codex writes a usage event into its own session log on your Mac. When you click **Connect** next to Codex in Settings, Wiggleroom starts watching that folder and, after each reply, reads only the usage numbers from the end of the newest log, read-only. Nothing in Codex changes, and nothing else from the log is kept. [More about how Codex is read](docs/TOOLS.md#how-wiggleroom-treats-codexs-log).

**Grok** works through the Grok Bot app, which keeps a small file with your weekly usage on your Mac. When you click **Connect** next to Grok, Wiggleroom reads only that file: the percent used, the reset time and the time of the reading. xAI doesn't document this file, so a Grok Bot update can stop it working; Wiggleroom then says so instead of guessing. [More about how Grok is read](docs/TOOLS.md#how-wiggleroom-treats-grok-bots-usage-file).

```
Claude Code ──(status line data)──> wiggleroom-statusline ──> your usual status line (unchanged)
                                         │
                                         └─ percent used + reset times only
                                              └─> Wiggleroom app ──> widget and menu bar
```

## Install

1. Download `Wiggleroom-<version>.dmg` from [Releases](https://github.com/garoknows/wiggleroom/releases), open it, and drag Wiggleroom to Applications.
2. Open Wiggleroom from Applications. A setup window appears.
3. Click **Connect to Claude Code**, then send any message in Claude Code.
4. Add the widget: click the date and time in the menu bar, scroll down, click **Edit Widgets**, search for Wiggleroom, and click the green **+**.
5. Use Codex or Grok too? Open Wiggleroom's Settings, go to **Tools**, and click **Connect** next to Codex or Grok. Then right-click the widget, choose **Edit Widget**, and set **Tool** to **All tools** (or to that tool).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-setup-dark.png">
  <img src="docs/images/window-setup-light.png" width="420" alt="The Set Up Wiggleroom window, with step 1 Connect to Claude Code and step 2 Add the widget to Notification Center.">
</picture>

The [install guide](docs/INSTALL.md) has pictures for each step. You need macOS 14 Sonoma or later.

You can also install it with Homebrew:

```sh
brew install --cask garoknows/tap/wiggleroom
```

Wiggleroom never connects to the internet, so it can't look for updates by itself. Get new versions with `brew upgrade --cask wiggleroom`, or from the [Releases](https://github.com/garoknows/wiggleroom/releases) page.

### Tried the Headroom preview?

For one day this app was published as an unsigned preview called Headroom. It was renamed because another Mac app already uses that name. If you installed it: open Headroom, click **Disconnect** in its Settings, quit it, and move it to the Trash. Then install Wiggleroom as above. If you skip this, Wiggleroom still handles it: Connect replaces the Headroom entry in your status line setting and keeps your own status line, and **Delete all Wiggleroom data** in Settings also clears the preview's old folder.

## Good to know

- **Numbers update when a tool replies.** Claude Code's numbers arrive with each Claude Code reply, and Codex's with each Codex reply. Grok's arrive when the Grok Bot app updates its own usage view. Using Claude on claude.ai, or Codex in the cloud, counts toward the same limits, but Wiggleroom sees it only at the tool's next reply on your Mac. The "As of" time shows how fresh the numbers are, and the widgets' bars dim after 6 hours. In the widgets and in the menu bar's list an old reading stays grey; only a tool with no current numbers is orange.
- **Reset times are always right,** because each tool reports the exact moment its limit resets. After a reset, Wiggleroom says "No new numbers since Nov 12" (the last time it heard from the tool) or "No new numbers since the reset" instead of guessing 0%, and it never shows a reset time that has already passed. Percentages round up, so Wiggleroom never shows less than you've used.
- **Plans without a 5-hour limit** show only the weekly row.
- **Signed in with an API key** (not a Claude or ChatGPT plan)? The tool doesn't report plan limits then, so Wiggleroom says so instead of showing 0%.
- **Widget:** right-click it and choose **Edit Widget** to pick the **Tool**: Claude, Codex, Grok or All tools. The small size shows one weekly limit (with All tools, the tool with the highest weekly percent); the medium size shows both limits of one tool, or one weekly row per tool (up to three).
- **Alerts:** optional notifications when a tool passes 90% (or 75%) of a limit, at most once per level, per tool, per limit.
- **Menu bar:** optional, off by default. Shows Wiggleroom's squiggle and one weekly percent, or two. Click it for a compact list of every connected tool, always in the same order (Claude, Codex, Grok): each tool's weekly limit and when it resets, plus any other limit at 75% or more. A line turns orange only when a tool has no current numbers.
- **Pick the menu bar's tool in one click:** each tool's row in that list has a checkbox on the right. Check one and the menu bar shows that tool. **Auto: Highest** at the bottom shows the highest of your tools instead. A tool you picked always wins: while it has no numbers, the menu bar shows a dash, never another tool's percent. Settings has the same choices as pills under **Menu Bar > Show**, plus **Off**, which takes Wiggleroom out of the menu bar for people who only use the widget.
- **Switch with one key:** with that list open, press **Tab** to move the menu bar to the next choice, and **Shift-Tab** to go back. The menu bar changes at once and the pick is saved. The order is always Auto, Claude, Codex, Grok. Tab skips tools that aren't connected and tools with no current numbers (waiting for their first ones, or not heard from since their limit last reset); their checkboxes still work with a click. The arrow keys move along the rows, and Space or Return checks or unchecks that row. The menu bar item keeps one width while you switch, so the icons beside it don't move. Settings is ⌘, (Command-comma), Check Again ⌘R, Quit ⌘Q, and Escape closes the list.
- **Two numbers:** check two tools. The menu bar then shows both with the squiggle between them, like `28% ⌇ 61%`, left to right in the list's order. Checking a third unchecks the one you checked longest ago. A side whose tool has no numbers shows a dash, never another tool's percent.
- **Status line note:** Claude Code shows fewer keyboard hints whenever any status line is set. If you had no status line before, connecting Wiggleroom adds an empty one, so you may notice those hints are gone.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-bar-two-numbers-dark.png">
  <img src="docs/images/menu-bar-two-numbers-light.png" width="276" alt="The menu bar with Wiggleroom showing two numbers, 28% and 61%, with its squiggle between them.">
</picture>

## Uninstall

1. Open Wiggleroom's Settings and click **Disconnect** next to Claude (or **Delete…** next to **Your Data**, which deletes all Wiggleroom data and also disconnects). Your previous status line comes back. Codex and Grok need nothing undone.
2. Quit Wiggleroom (click it in the menu bar, then **Quit**; or press ⌘Q in its Settings window), then drag Wiggleroom to the Trash.

If you delete the app without disconnecting, your previous status line keeps working: the setting Wiggleroom wrote runs it directly when Wiggleroom is gone. Disconnecting is still the tidy way, because it removes Wiggleroom's entry from your settings. Backups of your settings are in `~/Library/Application Support/io.github.garoknows.wiggleroom/settings-backups/`.

## Privacy

Wiggleroom stores a few small files of numbers: Claude's, Codex's and Grok's in `~/Library/Application Support/io.github.garoknows.wiggleroom/` (readable only by you) and a copy in the app's shared container for the widget. It never connects to the internet, and it never writes anything in Codex's, Grok's or Grok Bot's folders. See [docs/PRIVACY.md](docs/PRIVACY.md) for exactly what is stored and what is never touched.

## Build from source

You need Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
swift test --package-path Packages/WiggleroomCore   # tests (each one deletes the temp folders it made)
xcodegen generate                                  # makes Wiggleroom.xcodeproj from project.yml
open Wiggleroom.xcodeproj
```

Builds are signed "to run locally" by default. Unsigned builds can't share data with the widget (macOS only allows that for signed apps), so use the menu bar item, or copy `Config/Signing.example.xcconfig` to `Config/Signing.xcconfig` and add your Apple Developer Team ID.

## Support Wiggleroom

Wiggleroom is free and open source. If it's useful to you, you can [sponsor its development](https://github.com/sponsors/garoknows). Tips help keep it going.

## License and credits

[MIT](LICENSE). Wiggleroom is an independent project. It is not made by, affiliated with or endorsed by Anthropic, OpenAI or xAI. "Claude", "Claude Code", "Codex", "Grok", "Grok Bot" and "Grok Build" are used only to describe what Wiggleroom works with.
