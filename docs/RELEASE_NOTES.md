# Wiggleroom 0.3.1

**Grok joins Claude Code and Codex, and the menu bar shows the tool you pick.**

0.3.1 replaces the 0.3.0 pre-release. It fixes five things found when 0.3.0 was checked on a real Mac:

- **Settings no longer opens with a focus ring on a button.** With "Keyboard navigation" on, Claude Code's Disconnect button had the keyboard focus as the window opened, so Space or Return would have pressed it. Now nothing has the focus until you press a key or click in the window.
- **A reset time that has passed is never shown.** A tool that hasn't reported since its limit reset used to read "Reset" with an old date. It now reads "No new numbers since Nov 12".
- **Settings and the menu bar's list agree.** A tool without current numbers no longer has a green checkmark in Settings > Tools. Its row says the same as the list, in orange.
- **Tab skips tools without current numbers,** the way it skips tools that aren't connected. A click on a tool's row still picks it.
- **The menu bar item keeps its width.** It is sized for the widest value, with digits of one width, so the icons beside it don't jump as you switch tools. The width changes only between one number and two.

Everything below is new since 0.2.3.

- **Grok:** connect it in Settings > Tools. Wiggleroom shows your Grok plan's weekly limit, the one Grok Bot, Grok Build and the Grok apps share, in the widgets, the menu bar and alerts.
  - The numbers come from one small usage file the Grok Bot app keeps on your Mac. Wiggleroom reads only your weekly percent, its reset time and the time of the reading. No sign-in, no grok.com, no network.
  - xAI doesn't document that file, so a Grok Bot update can stop it working. Wiggleroom then says "needs an update" and keeps your last good numbers. It never guesses.
- **Pick the menu bar's tool in one click:** open the menu bar item and click a tool's row (or the round mark in front of it). The row gets a checkmark, and it is the top row the next time you open the list. "Highest of my tools" switches back to automatic.
- **Switch with one key:** with the list open, Tab (or the Down arrow) moves the menu bar to the next choice at once, and Shift-Tab (or the Up arrow) goes back. Settings is ⌘, (Command-comma), Check Again ⌘R, Quit ⌘Q, and Escape closes the list.
- **Two numbers:** Settings > Menu bar > Show: Two numbers puts two picks in the menu bar with the squiggle between them, like `28% ⌇ 61%`. Tab changes the left one and Option-Tab the right one.
- **The tool you pick always wins:** while it has no numbers, the menu bar shows a dash, and the tooltip says why. It never shows another tool's percent. With two numbers that holds for each side.
- **A new icon:** a bold squiggle in black and white, in the menu bar, on the app and inside it.
- **Widgets:** the Tool setting has Grok, and All tools fits three tools in the medium widget, in compact rows. With two tools the widget looks as before.
- **Settings:** rebuilt in the standard macOS style, like System Settings: every row has its label on the left and its control on the right, and the window is smaller. Each tool's row shows its status and when its numbers were last read, so the separate Status section is gone. The menu bar's choices have their own section, and "Menu bar shows" lists every tool and greys the ones that aren't connected. A tool row that asks you to click Check Again now has that button. The About section says how to get new versions (Wiggleroom never connects to the internet, so it can't check by itself) and has a Support Wiggleroom button, for anyone who wants to leave a tip. It is the only place the app mentions it.

To update with Homebrew: `brew upgrade --cask wiggleroom`. Or quit Wiggleroom from its menu and replace it in Applications with the new version. You don't need to connect Claude Code or Codex again. Grok is new: connect it in Settings > Tools.

Wiggleroom has been tested automatically but not yet on many Macs. Please report anything odd at github.com/garoknows/wiggleroom/issues.

## What's in it

- Small and medium widgets, for Claude Code, Codex, Grok or All tools: weekly limits, and the 5-hour limits when your plan has them. Light and dark mode.
- "As of" time that turns amber after 30 minutes; bars dim after 6 hours; a limit whose reset time has passed says so instead of guessing.
- A Tools section in Settings. Claude Code: your settings are backed up first, and your existing status line keeps working exactly as before. Codex and Grok: nothing in them changes.
- Optional alerts when a tool passes 90% (or 75%) of a limit.
- Optional menu bar item for the highest of your tools or the one you pick. Click it for every tool's limits, in a compact view when you use more than one.
- "Delete all Wiggleroom data" in Settings (covers Codex and Grok too, and never touches their own folders).

## Changelog

- **0.3.1:** Replaces the 0.3.0 pre-release. Nothing takes the keyboard focus when Settings opens, a reset time that has passed is never shown ("No new numbers since …"), Settings shows a tool's state the way the menu bar's list does, Tab skips tools without current numbers, and the menu bar item keeps one width per mode.
- **0.3.0 (pre-release only, replaced by 0.3.1):** Added Grok (from Grok Bot's usage file on your Mac), picking the menu bar's tool from the popover or with the Tab key, two numbers in the menu bar, the rule that a picked tool never shows another tool's percent, Grok in the widgets, a three-tool All tools view, the squiggle icon, and the updates line and Support Wiggleroom link in Settings.
- **0.2.3:** The medium widget's All tools view shows an honest "As of" for each tool, like the popover, so an unused tool no longer turns it amber.
- **0.2.2:** Replaces the 0.2.1 pre-release. No C or X tag next to the menu bar percent, an honest "As of" for each tool in the popover, and every tool's watcher in Settings' Status section.
- **0.2.1 (pre-release only, replaced by 0.2.2):** A compact popover when you use both tools, the menu bar's tool always first in it, a footer that names every tool, and dates for resets a week away on today's weekday.
- **0.2.0:** Added Codex, the Tools section, the widget's Tool setting (Claude Code, Codex, All tools), one popover card per tool, the "Menu bar shows" picker, and alerts for every tool and limit.
- **0.1.1:** Fixed: the setup and Settings windows were cut off at the edges, the menu bar popover had an empty gap, and reset times now show the weekday. Percentages now round up, like Claude's usage page.
- **0.1.0:** First release. Renamed from Headroom, a one-day unsigned preview, because another Mac app already uses that name. If you tried Headroom, Connect takes over its place in your status line setting and keeps your own status line. See "Tried the Headroom preview?" in the install guide.

## Privacy

Wiggleroom has no network code. It never reads your Claude, Codex or Grok sign-in, tokens or browser cookies. From Codex's session log and Grok Bot's usage file it keeps only the usage numbers. It keeps only the percent used, the reset times, the limit names and when they were updated.

## Requirements

macOS 14 Sonoma or later, and at least one of: Claude Code signed in with a Pro, Max or Ultra plan, Codex signed in with ChatGPT, or the Grok Bot app signed in with a plan that has a weekly limit. Claude Code's and Codex's numbers update each time the tool gets a reply; Grok's update when Grok Bot updates its own usage view.

Wiggleroom is an independent project, not affiliated with Anthropic, OpenAI or xAI.
