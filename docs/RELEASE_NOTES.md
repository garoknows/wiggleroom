# Wiggleroom 1.0.1

**A small fix to the widgets' "As of" time.** Everything else is as in 1.0.0.

- **Widgets follow the list's rule:** the "As of" time stays grey while a tool has current numbers, however old the reading is. It turns orange only when a tool has no current numbers: the widget says "Waiting" because the tool's limit has reset since it last reported. Until now the widgets turned it amber after 30 minutes, while the list did not.
- **All tools:** a tool that is only behind the others shows its own time in grey ("As of 9:29 PM · Codex 8:21 PM"). Only a tool without current numbers is orange.
- Behind the scenes: the automatic tests now delete the stand-in app copies they make, and the build steps that used a retiring version of Node are updated.

To update with Homebrew: `brew upgrade --cask wiggleroom`. Or quit Wiggleroom from its menu and replace it in Applications with the new version. You don't need to connect anything again.

Wiggleroom has been tested automatically but not yet on many Macs. Please report anything odd at github.com/garoknows/wiggleroom/issues.

## What's in it

- Small and medium widgets, for Claude, Codex, Grok or All tools: weekly limits, and the 5-hour limits when your plan has them. Light and dark mode.
- In the widgets, an "As of" time that turns orange only when a tool has no current numbers; bars dim after 6 hours; a limit whose reset time has passed says so instead of guessing.
- A Tools section in Settings. Claude: your Claude Code settings are backed up first, and your existing status line keeps working exactly as before. Codex and Grok: nothing in them changes.
- Optional alerts when a tool passes 90% (or 75%) of a limit.
- Optional menu bar item for the highest of your tools, or the one or two you check. Click it for every tool's limits in a compact list.
- **Delete…** under Your Data in Settings deletes all Wiggleroom data (Codex's and Grok's too, and never touches their own folders).

## Changelog

- **1.0.1:** The widgets' "As of" time follows the list's rule: grey while a tool has current numbers, orange only without them. The 30-minute amber rule is gone.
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
