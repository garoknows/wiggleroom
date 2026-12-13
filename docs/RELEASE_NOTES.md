# Wiggleroom 1.0.0

**Claude, Codex and Grok in one small list, and the menu bar shows the tools you check.**

1.0.0 replaces the 0.3.0 pre-release. Everything below is new since 0.2.3.

- **Grok:** connect it in Settings > Tools. Wiggleroom shows your Grok plan's weekly limit, the one Grok Bot, Grok Build and the Grok apps share, in the widgets, the menu bar and alerts.
  - The numbers come from one small usage file the Grok Bot app keeps on your Mac. Wiggleroom reads only your weekly percent, its reset time and the time of the reading. No sign-in, no grok.com, no network.
  - xAI doesn't document that file, so a Grok Bot update can stop it working. Wiggleroom then says "Needs Update" and keeps your last good numbers. It never guesses.
- **A compact list:** click the menu bar item for every connected tool, always in the same order: Claude, Codex, Grok. Each row has the tool's percent, when its limit resets, and a bar.
- **Pick the menu bar's tools in one click:** each row has a checkbox. Check one tool and the menu bar shows it. Check two and it shows both, like `28% ⌇ 61%`, with Wiggleroom's squiggle between them. **Auto: Highest** shows whichever tool is highest.
- **Switch with one key:** with the list open, Tab moves the menu bar to the next tool at once, and Shift-Tab goes back. The arrow keys move along the rows, and Space or Return checks or unchecks one. Settings is ⌘, (Command-comma), Check Again ⌘R, Quit ⌘Q, and Escape closes the list.
- **The tool you pick always wins:** while it has no numbers, the menu bar shows a dash, and the tooltip says why. It never shows another tool's percent.
- **Honest about old numbers:** a reset time that has passed is never shown. A tool that hasn't reported since its limit reset says "No New Numbers Since Nov 12" in orange. A reading that is merely old, with its limit not yet reset, stays grey and says when it was taken.
- **A small Settings window:** no dropdowns and nothing to scroll. Each tool is one line with a short status and one button. **Menu Bar > Show** has pills for Claude, Codex, Grok, Auto and **Off**, which takes Wiggleroom out of the menu bar if you only use the widget. **Alert At** has a pill for 75% and one for 90%; both off means no alerts.
- **A steady menu bar item:** the number sits right after the squiggle, with room for "100%" in digits of one width, so the icons beside it don't jump.
- **A new icon:** a bold squiggle in black and white, in the menu bar, on the app and inside it.
- **Widgets:** the Tool setting has Grok, and All tools fits three tools in the medium widget, in compact rows.
- **"Claude", not "Claude Code":** the app now calls the tool Claude in its rows, pills, widgets and alerts. It still reads the numbers from Claude Code, and the setup steps still say so.
- **Updates and support:** Settings > About says how to get new versions (Wiggleroom never connects to the internet, so it can't check by itself) and has a Sponsor link, for anyone who wants to leave a tip. It is the only place the app mentions it.

To update with Homebrew: `brew upgrade --cask wiggleroom`. Or quit Wiggleroom from its menu and replace it in Applications with the new version. You don't need to connect Claude Code or Codex again. Grok is new: connect it in Settings > Tools.

Wiggleroom has been tested automatically but not yet on many Macs. Please report anything odd at github.com/garoknows/wiggleroom/issues.

## What's in it

- Small and medium widgets, for Claude, Codex, Grok or All tools: weekly limits, and the 5-hour limits when your plan has them. Light and dark mode.
- In the widgets, an "As of" time that turns amber after 30 minutes; bars dim after 6 hours; a limit whose reset time has passed says so instead of guessing.
- A Tools section in Settings. Claude: your Claude Code settings are backed up first, and your existing status line keeps working exactly as before. Codex and Grok: nothing in them changes.
- Optional alerts when a tool passes 90% (or 75%) of a limit.
- Optional menu bar item for the highest of your tools, or the one or two you check. Click it for every tool's limits in a compact list.
- **Delete…** under Your Data in Settings deletes all Wiggleroom data (Codex's and Grok's too, and never touches their own folders).

## Changelog

- **1.0.0:** Replaces the 0.3.0 pre-release. Grok, a compact list with a checkbox per tool, one or two numbers in the menu bar, a small Settings window with pills in place of dropdowns (and Off to leave the menu bar), a steady menu bar item, no reset time that has passed, the name "Claude" in the app, and the squiggle icon. (0.3.1 was built and tested but never released; its work is in 1.0.0.)
- **0.3.0 (pre-release only, replaced by 1.0.0):** Added Grok (from Grok Bot's usage file on your Mac), picking the menu bar's tool from the popover or with the Tab key, two numbers in the menu bar, the rule that a picked tool never shows another tool's percent, Grok in the widgets, a three-tool All tools view, the squiggle icon, and the updates line and Support Wiggleroom link in Settings.
- **0.2.3:** The medium widget's All tools view shows an honest "As of" for each tool, like the popover, so an unused tool no longer turns it amber.
- **0.2.2:** Replaces the 0.2.1 pre-release. No C or X tag next to the menu bar percent, an honest "As of" for each tool in the popover, and every tool's watcher in Settings' Status section.
- **0.2.1 (pre-release only, replaced by 0.2.2):** A compact popover when you use both tools, the menu bar's tool always first in it, a footer that names every tool, and dates for resets a week away on today's weekday.
- **0.2.0:** Added Codex, the Tools section, the widget's Tool setting (Claude, Codex, All tools), one popover card per tool, the "Menu bar shows" picker, and alerts for every tool and limit.
- **0.1.1:** Fixed: the setup and Settings windows were cut off at the edges, the menu bar popover had an empty gap, and reset times now show the weekday. Percentages now round up, like Claude's usage page.
- **0.1.0:** First release. Renamed from Headroom, a one-day unsigned preview, because another Mac app already uses that name. If you tried Headroom, Connect takes over its place in your status line setting and keeps your own status line. See "Tried the Headroom preview?" in the install guide.

## Privacy

Wiggleroom has no network code. It never reads your Claude, Codex or Grok sign-in, tokens or browser cookies. From Codex's session log and Grok Bot's usage file it keeps only the usage numbers. It keeps only the percent used, the reset times, the limit names and when they were updated.

## Requirements

macOS 14 Sonoma or later, and at least one of: Claude Code signed in with a Pro, Max or Ultra plan, Codex signed in with ChatGPT, or the Grok Bot app signed in with a plan that has a weekly limit. Claude Code's and Codex's numbers update each time the tool gets a reply; Grok's update when Grok Bot updates its own usage view.

Wiggleroom is an independent project, not affiliated with Anthropic, OpenAI or xAI.
