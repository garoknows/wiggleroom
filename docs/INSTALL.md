# Installing Wiggleroom

You need a Mac with macOS 14 Sonoma or later, and Claude Code signed in with a Claude Pro, Max or Ultra plan.

## Tried the Headroom preview?

For one day this app was published as an unsigned preview called Headroom (it was renamed because another Mac app already uses that name). If you installed it, do this first:

1. Open **Headroom** and click **Disconnect** in its Settings. Your previous status line comes back.
2. Quit Headroom (**Quit Headroom** at the bottom of Settings).
3. Drag Headroom from Applications to the Trash.

Then continue below. If you skip these steps, Wiggleroom handles it anyway: **Connect to Claude Code** replaces the Headroom entry in your status line setting, keeps your own status line if you had one, and never runs the Headroom helper. Wiggleroom doesn't copy the preview's numbers; fresh ones arrive with your next Claude Code reply. **Delete all Wiggleroom data** in Settings also clears the preview's old folder (`~/Library/Application Support/io.github.garoknows.headroom/`, keeping any settings backups in it). It never touches folders of the unrelated app that is also called Headroom.

## 1. Download and open

1. Go to [Releases](https://github.com/garoknows/wiggleroom/releases) and download the newest `Wiggleroom-<version>.dmg`.
2. Open the file and drag **Wiggleroom** onto **Applications**.
3. Open **Wiggleroom** from your Applications folder. (Opening it straight from the download window works too, but Wiggleroom will ask you to move it to Applications before connecting, because Claude Code needs a place that won't move.)

The setup window appears. It walks you through the next two steps:

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/window-setup-dark.png">
  <img src="images/window-setup-light.png" width="620" alt="The Set Up Wiggleroom window: a welcome line, step 1 Connect to Claude Code with its button, and step 2 Add the widget to Notification Center with the first two annotated pictures. The rest of the window scrolls.">
</picture>

Wiggleroom has no Dock icon. It runs quietly in the background. To get back to it later, open it again from Applications: its Settings window appears.

## 2. Connect to Claude Code

In the setup window, click **Connect to Claude Code** (in Settings it is **Connect** on the Claude row).

What this does: it adds Wiggleroom's small helper to the `statusLine` setting in `~/.claude/settings.json`. It changes nothing else in that file, and saves a backup first, in Wiggleroom's own private folder (`~/Library/Application Support/io.github.garoknows.wiggleroom/settings-backups/`), not next to your settings, so a backup can never end up in a dotfiles repository. If you already had a status line, Wiggleroom runs it after saving the numbers, so it looks exactly the same.

Then send any message in Claude Code. The numbers arrive with its reply.

## 3. Add the widget

![Step 1: click the date and time in the menu bar](images/setup-1-menu-bar-light.png)

**1.** Click the date and time at the right end of the menu bar. Notification Center opens.

![Step 2: click Edit Widgets](images/setup-2-notification-center-light.png)

**2.** Scroll to the bottom and click **Edit Widgets**.

![Steps 3 and 4: search for Wiggleroom and click the plus button](images/setup-3-widget-gallery-light.png)

**3.** Type **Wiggleroom** in the search field.
**4.** Choose the small or medium size and click the green **+** (or drag the widget where you want it). Click **Done**.

You can also put the widget on your desktop: right-click the desktop, choose **Edit Widgets**, and drag it there.

## 4. Check the numbers

Compare the widget with **Settings > Usage** on claude.ai. They should match within a point (Wiggleroom rounds up, so it never shows less than you've used). If the widget shows "Connect Wiggleroom to Claude Code", send another message in Claude Code and wait a few seconds.

## 5. Add Codex (optional)

If you also use Codex with a ChatGPT plan:

1. Open Wiggleroom's Settings (open Wiggleroom again from Applications) and find **Tools**.
2. Click **Connect** next to Codex. It says "Connected. Your numbers appear after Codex's next reply."
3. Run one prompt in Codex. Within a few seconds Wiggleroom shows Codex's 5-hour and weekly limits. Compare them with Codex's own limits display (`/status` in the Codex CLI); they should match within a point.
4. Right-click the widget, choose **Edit Widget**, and set **Tool** to **All tools** to see both tools in one widget, or to **Codex** for Codex only. You can also add a second widget for each tool.

What Connect does: nothing in Codex changes. Wiggleroom starts watching Codex's session folder (`~/.codex/sessions/`) and, after each Codex reply, reads only the usage numbers from the end of the newest session log, read-only. [How Codex is read](TOOLS.md#how-wiggleroom-treats-codexs-log).

If Settings says "Codex not found on this Mac", Codex hasn't been installed or run yet. Run Codex once, then click **Check Again**. If it says "Codex isn't reporting plan limits", you're signed in to Codex with an API key; plan limits are only reported when you sign in with ChatGPT.

## 6. Add Grok (optional)

If you use Grok with the Grok Bot app on this Mac:

1. Open Wiggleroom's Settings and find **Tools**.
2. Click **Connect** next to Grok. It says "Connected", or "Connected. Your numbers appear the next time Grok Bot updates your usage."
3. Open Grok Bot (or use it once). Wiggleroom then shows Grok's weekly limit. Compare it with Grok's own usage screen; they should match within a point.
4. Right-click the widget, choose **Edit Widget**, and set **Tool** to **All tools** or **Grok**.

What Connect does: nothing in Grok changes. Wiggleroom reads one small usage file that Grok Bot keeps on your Mac, and only your weekly percent, its reset time and the time of the reading. xAI doesn't document that file, so a Grok Bot update can stop it working. [How Grok is read](TOOLS.md#how-wiggleroom-treats-grok-bots-usage-file).

If Settings says "Grok Bot not found on this Mac", install or open Grok Bot once, then click **Check Again**. If it says "Grok isn't reporting a plan limit for this account", your Grok plan has no weekly limit to show. If it says "Grok Bot changed its usage file; Wiggleroom needs an update", look for a newer Wiggleroom.

## Options

In Wiggleroom's Settings:

- **Tools:** connect or disconnect Claude, Codex and Grok. Each tool is one line: its name, a short status such as "As Of 12:31 PM" with a green checkmark while it is connected and has current numbers, and one button. A status in orange (such as "Since Nov 12" or "No Numbers Yet") means the tool has no current numbers; when there is more to say, a line under the list says it. **Details** under the rows opens the [privacy page](PRIVACY.md). [Which tools are supported and which are coming](TOOLS.md).
- **Alerts > Alert At:** two pills, **75%** and **90%**. With a pill on, you get a notification when a tool passes that much of a limit, for every connected tool and every limit, at most once per level, per tool, per limit. For example: "Codex: 90% of your weekly limit used. Resets Monday 1:00 AM." With both pills off, alerts are off.
- **Menu Bar > Show:** five pills: **Claude**, **Codex**, **Grok**, **Auto** and **Off**. One tool's pill on: the menu bar shows that tool's weekly percent next to Wiggleroom's squiggle. Two on: two numbers, like `28% ⌇ 61%`, left to right in that order; a third pill turns off the one you turned on longest ago. **Auto** shows the highest of your tools (hold the pointer over the menu bar item to see which). **Off** takes Wiggleroom out of the menu bar, for people who only use the widget; any other pill brings it back. A tool that isn't connected has a greyed pill. Click the menu bar item for a compact list of every connected tool, always in the order Claude, Codex, Grok: each tool's weekly limit, plus any other limit at 75% or more.
- **The same choices are in that list, as checkboxes:** each tool's row has a checkbox on the right, and **Auto: Highest** has one at the bottom. One click turns a tool on or off in the menu bar. The tool you pick always wins: while it has no numbers, the menu bar shows a dash, and the tooltip says why. It never shows another tool's percent.
- **Switch with one key:** with the list open, **Tab** moves the menu bar to the next choice and **Shift-Tab** goes back. The order is Auto, Claude, Codex, Grok, skipping tools that aren't connected and tools with no current numbers. The arrow keys move along the rows, and Space or Return checks or unchecks that row. Settings is ⌘, (Command-comma), Check Again ⌘R, Quit ⌘Q, and Escape closes the list.
- **Quit:** in the list, at the bottom. While the Menu Bar pill is **Off**, Settings has a Quit button instead, and ⌘Q works in the Settings window.
- **New versions:** Wiggleroom can't look for updates by itself, because it never connects to the internet. Get new versions with `brew upgrade --cask wiggleroom`, or from the [Releases](https://github.com/garoknows/wiggleroom/releases) page. Settings > About has the same command and a Releases link.
- **Open at Login:** keeps the widget current after a restart. On by default after setup.
- **Your Data:** **Reveal** shows the data file in Finder, and **Delete…** deletes all Wiggleroom data.

## What the widget states mean

| You see | It means |
| --- | --- |
| "As of 2:41 PM" in grey | Numbers from the tool's last reply at 2:41 PM. The medium widget names the tool on this line ("Codex · As of 2:41 PM"). |
| "As of" in orange, with a small clock | The tool has no current numbers: its limit has reset since it last reported, and the widget says "Waiting" in place of a percent. A reading that is only old stays grey, because its percent is still true. Usage elsewhere (claude.ai, the Claude app) isn't counted until your next Claude Code reply. |
| "As of 9:29 PM · Codex 8:21 PM" (All tools) | One tool's numbers are older than the other's. The first time covers the up-to-date tool; the older tool's name and time follow, so a tool you haven't used lately doesn't make the whole widget look out of date. The older tool's part is grey while its percent is still true, and orange once its limit has reset since it last reported. |
| Dimmed bars | The numbers are over 6 hours old. |
| "No new numbers since Nov 12" with "Waiting" (widget), "No New Numbers Since Nov 12" (list), "Since Nov 12" (Settings) | That limit has reset since the tool last reported (here, on Nov 12), so Wiggleroom shows no percent instead of guessing. Fresh numbers come with the tool's next reply. In the list and in Settings the words are orange, and Settings shows no green checkmark. |
| "Connect Wiggleroom to Claude Code" | No numbers yet. Connect, then send a message in Claude Code. |
| "Codex" with "No numbers from Codex yet" | The widget is set to Codex, but there are no Codex numbers yet. Connect Codex (step 5), then run a Codex prompt. If it is connected, the Codex row in Settings says what it is waiting for. |
| "Grok" with "No numbers from Grok yet" | The widget is set to Grok, but there are no Grok numbers yet. Connect Grok (step 6), then open Grok Bot. If it is connected, the Grok row in Settings says what it is waiting for. |
| One row per tool, titled with each tool's name | The widget's Tool is All tools. The tool closest to its limit comes first. With three tools the rows are compact: the reset time sits next to the tool's name. |
| A dash in the menu bar | The tool you picked for the menu bar has no numbers yet, is waiting for new ones, or isn't connected. Hold the pointer over it to see which. |
| "This copy of Wiggleroom can't share numbers with widgets" | You're running an unsigned build. Use the menu bar item, or install the signed release. |

## Uninstall

1. In Wiggleroom's Settings, click **Disconnect** (your previous status line comes back), or **Delete…** next to **Your Data** (deletes all Wiggleroom data and also disconnects).
2. Quit Wiggleroom (click it in the menu bar, then **Quit**; or press ⌘Q in its Settings window), then drag Wiggleroom to the Trash.

Codex and Grok need nothing undone: Wiggleroom never changed anything in them.

Using Homebrew? `brew uninstall --cask wiggleroom` removes the app (your previous status line keeps working even if you skip step 1), and `--zap` also removes Wiggleroom's files.
