# Which tools Wiggleroom supports

Wiggleroom shows the usage limits of the AI coding tools you pay for. It adds a tool only when the numbers are already on your own Mac: the tool hands them to Wiggleroom directly, or the tool itself writes them into a file there.

Wiggleroom never uses your sign-in token, browser cookies, a browser session or any web address to get the numbers. That's what keeps it free of network code and safe to run. Several other usage apps get Grok's numbers by calling grok.com with your stored login. Wiggleroom doesn't.

Not every source is equally solid, and this page says which is which. Claude Code's is a documented feature. Codex's is a log Codex writes for itself, in a visible format. Grok's is a small internal file that xAI doesn't document, so it is the one most likely to stop working after an update. When a source changes shape, Wiggleroom shows "needs an update" and your last good numbers, never a guess.

*Last checked: December 9, 2026.*

## Supported

| Tool | How Wiggleroom gets the numbers |
| --- | --- |
| **Claude Code** (Pro, Max and Ultra plans) | Claude Code hands its usage to its [status line](https://code.claude.com/docs/en/statusline) after every reply. Wiggleroom's small helper keeps only the numbers. Since Wiggleroom 0.1. |
| **Codex** (signed in with ChatGPT) | After each reply, Codex writes a usage event into its own session log on your Mac (`~/.codex/sessions/`), with the same 5-hour and weekly numbers Codex shows in its limits display. Wiggleroom reads only those numbers, read-only, from the end of the newest log. Since Wiggleroom 0.2. |
| **Grok** (the Grok Bot app, signed in with a plan that has a weekly limit) | Grok Bot keeps a small file on your Mac with your weekly usage: the percent used, when it resets and when it was read. Wiggleroom reads only that file, read-only. The number is the weekly limit your Grok plan shares across Grok Bot, Grok Build and the Grok apps, so Wiggleroom shows one row named "Grok". Since Wiggleroom 0.3 (December 9, 2026). |

### How Wiggleroom treats Codex's log

A Codex session log holds your whole conversation, so Wiggleroom is strict about it:

- It opens only the newest session log from the last 7 days, read-only, and never changes, moves or locks it.
- It reads only the last 256 KB, where the newest events are.
- It looks only at Codex's usage events and copies out only the percent used, the window length, the reset time and the time of the event. Everything else is ignored and never stored, logged or shown.
- An automated test fills an invented log with fake secrets and checks that none of them reaches anything Wiggleroom keeps or shows.

Codex signed in with an API key (not ChatGPT) doesn't report plan limits, so Wiggleroom says so instead of showing 0%. Codex compresses a session after it ends; Wiggleroom doesn't read compressed logs, and doesn't need to, because the session that just replied is never compressed.

### How Wiggleroom treats Grok Bot's usage file

Grok Bot keeps this file for its own use, next to your cached conversations. xAI doesn't document it and may change or remove it in any Grok Bot update. Wiggleroom reads it anyway because Grok itself writes it on your Mac, and reading it needs no sign-in and no network. Because it is undocumented, Wiggleroom is strict about it:

- It finds the file by its name and opens only that one file, read-only, at most 64 KB (the real file is under 1 KB). It never opens the conversations or anything else in that folder, and never changes, moves or locks anything.
- The file's name contains your Grok account's sign-in ID. Wiggleroom matches the name in memory and never stores, logs or shows it.
- It copies out only three numbers (the percent used, the reset time, the time of the reading) and whether your plan has a weekly limit at all.
- It checks the file's version number. A version or shape it doesn't know shows "Grok Bot changed its usage file; Wiggleroom needs an update" and keeps your last good numbers. It never guesses, and a reading without a percent never shows 0%.
- An automated test builds an invented folder with a fake account ID in the file name and fake conversations beside it, and checks that neither reaches anything Wiggleroom keeps or shows, and that no other file is opened.

What this means for you:

- **Numbers update when Grok Bot updates them,** not after each Grok Build reply. If you only use Grok Build in the terminal, the Grok row may lag until Grok Bot next refreshes. The "As of" time shows the time of Grok Bot's own reading.
- **If a Grok Bot update breaks it,** the Grok row says so and nothing else in Wiggleroom is affected. A Wiggleroom update is then needed.
- **An account whose plan has no weekly limit** shows a plain sentence, not 0%.

## Not yet

| Tool | Why not yet |
| --- | --- |
| **Grok Build's own terminal log** (xAI) | Grok Build's status line can run a command, but the information it hands over has no plan or quota fields. Its log on your Mac may hold a billing line that Wiggleroom could read the way it reads Codex's log. That reader isn't built yet. Until then, Grok's numbers come from Grok Bot's file (above), which covers the same shared weekly limit. |
| **Gemini CLI** | No official way to read the remaining quota was found. `/stats` shows numbers only on screen, and counting session files would be a guess, not a reading. Google has also moved personal-plan users to a different tool this year. |
| **GitHub Copilot CLI** | Its status line reports requests used in the current session, not your monthly allowance. The allowance is only in GitHub's billing service, which would need your token and the internet, and Wiggleroom has no network code. |

If one of these starts putting its plan's limits on your Mac, Wiggleroom will add it. If you know of a change, [open an issue](https://github.com/garoknows/wiggleroom/issues).

## Considered and set aside for Codex

- **Asking Codex's background server for the limits.** Codex has a server mode with a call that returns rate limits, but using it would make Codex contact OpenAI in the background with your sign-in, on a timer. It's barely documented, and it would make "no network" harder to keep true.
- **A Codex status line command.** Codex's status line offers only built-in items today; custom commands are an open feature request. If Codex adds them with limit fields, Wiggleroom will switch to that, the same way it works with Claude Code.

Wiggleroom is an independent project. It is not made by, affiliated with or endorsed by Anthropic, OpenAI, xAI, Google or GitHub. Tool names are used only to say what Wiggleroom works with.
