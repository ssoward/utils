# Brother Paul

> "Brother Paul, start my work."

A native macOS menu bar app that:

- **Launches your work apps** with one click, URL, or voice command.
- **Snaps any window** to halves / corners / maximize via global hotkeys
  or drag-to-edge.
- Shows a **Mission Control digest** of upcoming events (EventKit +
  Microsoft Graph), priority email (Outlook AppleScript + Gmail API),
  **todos & reminders** (macOS Reminders / EventKit), recent notifications
  (NotificationCenter DB), a **daily Christ-focused verse** rotated from
  a 132-passage library of the Book of Mormon and the KJV Gospels, and a
  private **Morning Reminder card** drawn from your own `reminders.json`.
- **Captures todos and reminders** — add them from the menu bar or Mission
  Control; those with a due time fire a native macOS reminder notification.

Local, private, configurable via JSON.

- New users start here: **[USER_GUIDE.md](USER_GUIDE.md)**
- Product spec: **[Brother-Paul-PRD.md](Brother-Paul-PRD.md)**
- The rest of this file is reference for developers and power users.

---

## Quick start

Requires macOS 13+ and a recent Swift toolchain (Xcode 15+ or the matching
command-line tools).

```bash
# Run directly (foreground, menu-bar icon appears)
swift run BrotherPaul

# Or build a real BrotherPaul.app bundle in ./build/
./build-app.sh
open build/BrotherPaul.app
```

The first run creates `~/Library/Application Support/BrotherPaul/config.json`
with the default apps and modes (Full / Deep Work / Meetings / Admin).

---

## Launch at login

Brother Paul is a menu-bar (`LSUIElement`) app, so it starts at **login** —
the earliest a GUI/menu-bar app can run (there's no window-server session
before login, so a pre-login `LaunchDaemon` can't host the menu-bar UI).

Install the per-user LaunchAgent once — it's idempotent and safe to re-run
after a redeploy:

```bash
./bin/install-login-item.sh              # install + load now, and at every login
./bin/install-login-item.sh --uninstall  # stop launching at login
```

It writes `~/Library/LaunchAgents/com.sls.brotherpaul.plist` (from the template
in `Resources/`, resolving the app in `/Applications` or `~/Applications`) with
`RunAtLoad`, then loads it via `launchctl bootstrap`. Verify with:

```bash
launchctl print gui/$(id -u)/com.sls.brotherpaul | grep -E 'state|program|runatload'
```

---

## Menu bar

Click the brain icon in the menu bar:

- **Start Full Work Session** (`⌘S`) — launch every app in the Full mode
- **End Full Session** — gracefully quit every app in the Full mode (apps
  with unsaved work get their normal save prompt; Brother Paul stays
  running)
- **Mission Control…** (`⌘M`) — open the daily digest window. Close
  Mission Control or the Settings window with `⌘W`. (`⌘Q` does nothing
  on these windows — Brother Paul is an accessory app with no main menu;
  quit the whole app from this menu's **Quit** item.)
- **Todos** (top of the menu) — your open todos, most urgent first. Hover
  one for **Complete**, **Snooze** (1 hour / this evening / tomorrow 9 AM),
  or **Open Reminders**. The menu-bar icon itself shows the count of
  overdue + due-today todos and turns **red** while anything is overdue
  (**orange** when something is due today).
- **New Todo…** (`⌘T`) — quick-capture a todo into your default macOS
  Reminders list. Put a time in the text ("Send report tomorrow 3pm") and it
  becomes the due time, with a reminder alert.
- **Modes ▸** — pick Deep Work, Meetings, Admin, or any custom mode
- **Hide Other Apps After Launch** — toggle "hide others after launch"
- **Snap Focused Window ▸** — snap to half / quarter / maximize / center;
  toggle drag-to-edge and the master snap switch; quick link to grant
  Accessibility permission
- **Open Config…** — opens `config.json` in your default editor
- **Reload Config** — re-reads the file from disk
- **Settings…** — SwiftUI editor for modes and the default mode
- **About Brother Paul**
- **Quit**

---

## Configuration

Edit `~/Library/Application Support/BrotherPaul/config.json`. Example:

```json
{
  "hideOthersAfterLaunch": true,
  "enableSnap": true,
  "enableDragSnap": true,
  "defaultMode": "Full",
  "modes": [ /* ... */ ],
  "missionControl": {
    "includeCalendar": true,
    "includeOutlook": true,
    "includeGmail": false,
    "includeNotifications": true,
    "lookbackHours": 24,
    "vipSenders": ["boss@example.com", "Project Alpha"],
    "notificationAppBlocklist": ["com.apple.systemnotifications"],
    "openOnStartWork": true,
    "gmail": {
      "clientID": "",
      "clientSecret": "",
      "refreshToken": ""
    }
  }
}
```

See `Resources/config.example.json` for the full default file (including all
four modes).

| Key                      | Default | Effect                                          |
|--------------------------|---------|-------------------------------------------------|
| `hideOthersAfterLaunch`  | `true`  | Hide non-session apps ~1 s after launch         |
| `enableSnap`             | `true`  | Master switch for hotkeys + drag-snap           |
| `enableDragSnap`         | `true`  | Drop a window-drag at an edge to snap it        |
| `defaultMode`            | `"Full"`| Mode used by `brotherpaul://start` with no `?mode` |
| `modes[]`                | 4 modes | Each `{ name, apps[], urls[] }`                 |
| `missionControl.*`       | see [Mission Control](#mission-control) | Daily digest config |

Older `config.json` files (without `enableSnap` / `enableDragSnap`) decode
correctly — missing fields default to `true`, and the fields are written back
out the next time you change a setting from the menu or Settings window.

Each `apps` entry is a macOS application name (the same name as in
`/Applications`, without the `.app`). `urls` entries are opened in your
default browser after the apps launch.

**Use the app's exact display name.** Launching is forgiving (it also tries
several `/Applications` paths and bundle identifiers), but **ending a session
quits only the apps whose configured name matches a running app's display name
or bundle identifier, case-insensitively**. A short nickname won't match — for
example, use `Microsoft Teams` (not `Teams`), `Microsoft Outlook` (not
`Outlook`), and `Slack`. If **End Session** leaves an app running, the usual
cause is a name mismatch: check the app's name in `/Applications` and copy it
verbatim. Apps not listed in the active mode are never touched.

After editing, choose **Reload Config** from the menu.

---

## Voice command (Siri Shortcut)

Brother Paul registers a `brotherpaul://` URL scheme so a Siri Shortcut can fire
a launch whether the app is already running or not.

URLs:
- `brotherpaul://start` — runs the default mode
- `brotherpaul://start?mode=Deep%20Work` — runs a named mode
- `brotherpaul://stop` — gracefully quits every app in the default mode
- `brotherpaul://stop?mode=Meetings` — quits a named mode's apps

Setup:
1. Build and install the app:
   ```bash
   ./build-app.sh
   cp -R build/BrotherPaul.app /Applications/
   open /Applications/BrotherPaul.app
   ```
2. Open **Shortcuts.app** → **+** to create a new shortcut.
3. Add the action **Open URLs** and set the URL to `brotherpaul://start`
   (or `brotherpaul://start?mode=Deep%20Work` for a specific mode).
4. Name the shortcut **"Brother Paul"** (or any distinctive phrase — see below).
5. Enable **Use with Siri** so "Hey Siri, Brother Paul" works.

Now saying "Brother Paul" runs the default mode every time, even when the app
is already in the menu bar.

> **Choosing a phrase Siri will actually run.** The shortcut's *name* is the
> phrase Siri listens for. Two things to avoid:
>
> - **Don't use phrases Siri reserves for itself** — most notably
>   **"good morning"** (and "good night", "good evening"). Siri intercepts these
>   for its own built-in greeting/summary and will *not* reliably run your
>   shortcut, even after you create it. Pick something distinctive instead
>   (e.g. "Brother Paul", "Begin my day", "Start my work"). The simplest
>   reliable setup is one **Open URLs → `brotherpaul://start`** shortcut named
>   with your chosen phrase.
> - **`?mode=` must exactly match a mode name in your `config.json`.** If the
>   URL names a mode that doesn't exist (e.g. `?mode=Full` while your config
>   only defines `Custom`), the app receives the URL but logs
>   `unknown mode '…'` and launches nothing. Use `brotherpaul://start` with no
>   `?mode` to always run `defaultMode`, or match the name exactly.
>
> Verify any shortcut without Siri by running its URL in Terminal:
> `open "brotherpaul://start"` — your apps should launch and a "Good morning"
> notification should appear.

### End-session Shortcut

Make a second shortcut for the mirror action:

1. Shortcuts.app → **+** (or right-click your start shortcut → **Duplicate**).
2. Action: **Open URLs** → `brotherpaul://stop`.
3. Name it whatever you'll say — short and distinctive helps Siri:
   **Ciao**, **Wrap up**, **Good night**. The literal name is the trigger
   phrase, so spell it the way Siri is likely to hear you.
4. Enable **Use with Siri**.
5. Verify: `shortcuts list` in Terminal.

Now: "Hey Siri, Ciao" gracefully quits every app in the Full mode.

### CLI alternative

For testing from the terminal:

```bash
open "brotherpaul://start"
open "brotherpaul://start?mode=Meetings"
open "brotherpaul://stop"
open "brotherpaul://stop?mode=Meetings"

# Cold-launch form (only fires the launcher on first startup):
open -a BrotherPaul --args --start --mode "Deep Work"
open -a BrotherPaul --args --stop  --mode "Deep Work"
```

---

## Window snap

Brother Paul includes Rectangle/Magnet-style window snapping for the focused
window of any app. Requires **Accessibility** permission (the menu has a
"Grant Accessibility Permission…" item that opens the right pane).

### Hotkeys (Ctrl+Opt)

| Shortcut       | Action               |
|----------------|----------------------|
| ⌃⌥ ←           | Left half            |
| ⌃⌥ →           | Right half           |
| ⌃⌥ ↑           | Top half             |
| ⌃⌥ ↓           | Bottom half          |
| ⌃⌥ U / I       | Top-left / Top-right ¼ |
| ⌃⌥ J / K       | Bottom-left / Bottom-right ¼ |
| ⌃⌥ ↩           | Maximize             |
| ⌃⌥ C           | Center               |

### Drag-to-edge

Drag a window's title bar to a screen edge or corner and release; the window
snaps to the matching zone. Triggers only when the window actually moved
during the drag (so accidental clicks at the screen edge don't snap).

While you drag, a translucent **blue outline** previews where the window will
land: corners → quarter, left/right edge → half, top edge → maximize. The
outline follows the cursor between zones and disappears on release (or when
you move away from the edges).

Toggle this off any time via **Snap Focused Window ▸ Drag Window to Edge to Snap**
(or set `enableDragSnap: false` in `config.json`).

## Mission Control

A daily digest window that surfaces:

- **Upcoming events** — next *N* hours from your macOS Calendar (any account
  added to Internet Accounts).
- **Priority email** — unread Outlook mail (AppleScript bridge) and unread
  Gmail (Gmail REST API), with VIP-sender boost.
- **Todos & reminders** — open items from the macOS Reminders app (EventKit):
  overdue and undated todos plus anything due within the look-ahead window,
  sorted most-urgent-first, at the **top** of the digest (outlined in red
  while anything is overdue). Add one inline with the quick-add row (optional
  due time, or type it: "…tomorrow 3pm"), check it off, or snooze it.
  Reminders with a due time carry an alarm, so macOS notifies you when they
  come due — and while anything stays overdue, Brother Paul nudges you again
  every `overdueNudgeMinutes` (clicking the nudge opens Mission Control).
  Todos update live (Reminders changes from any device, plus a once-a-minute
  check), independently of the rest of the digest.
- **Recent notifications** — last *N* hours of macOS Notification Center,
  read directly from its SQLite database (requires Full Disk Access).

Open it via:

- Menu bar → **Mission Control…** (`⌘M`)
- Automatically when you fire `brotherpaul://start` — controlled by
  `missionControl.openOnStartWork`

### Config

| Key                                        | Default | Effect                                              |
|--------------------------------------------|---------|-----------------------------------------------------|
| `includeCalendar`                          | `true`  | Fetch events from EventKit (macOS Calendar.app)     |
| `includeOutlook`                           | `true`  | Run Outlook AppleScript for unread mail             |
| `includeOutlookCalendar`                   | `true`  | Outlook AppleScript for events — broken in 2024+ Outlook (Microsoft removed the `calendar event` class). Disable and use Graph instead, or subscribe to an Outlook iCal feed in Calendar.app. |
| `includeGraphCalendar`                     | `false` | Call Microsoft Graph for Outlook events (recommended Outlook path) |
| `includeGmail`                             | `false` | Call Gmail API (needs OAuth setup)                  |
| `includeNotifications`                     | `true`  | Read NotificationCenter DB (needs Full Disk Access) |
| `includeReminders`                         | `true`  | Read/write macOS Reminders for the Todos section (needs Reminders access) |
| `includeVerseOfDay`                        | `true`  | Show the daily verse card at the top of the digest  |
| `includeMorningReminder`                   | `true`  | Show the Morning Reminder card (hidden when `reminders.json` is empty) |
| `showTodoCountInMenuBar`                   | `true`  | Show overdue + due-today todo count next to the menu-bar icon (icon turns red when overdue) |
| `overdueNudgeMinutes`                      | `60`    | While any todo is overdue, re-notify this often (`0` = off) |
| `autoRefreshMinutes`                       | `5`     | Re-fetch the digest this often while Mission Control is open (`0` = off) |
| `lookbackHours`                            | `24`    | Window for email + notifications, lookahead for events |
| `vipSenders[]`                             | `[]`    | Substrings matched against from / display name      |
| `notificationAppBlocklist[]`               | `[]`    | Bundle IDs to drop from the notifications section   |
| `openOnStartWork`                          | `true`  | Auto-open after a successful session launch         |
| `gmail.clientID/clientSecret/refreshToken` | `""`    | Filled in by `bin/brpaul-gmail-auth.sh`             |
| `graph.clientID/tenant/refreshToken`       | `""`    | Filled in by `bin/brpaul-graph-auth.sh`             |

### Gmail OAuth setup (one-time)

1. Google Cloud Console → create project (or reuse one).
2. **APIs & Services → Library** → enable **Gmail API**.
3. **APIs & Services → OAuth consent screen** → External, Testing, add
   yourself as a test user.
4. **APIs & Services → Credentials** → Create credentials → OAuth client ID,
   Application type **Desktop app**. Note the client ID + secret.
5. From the repo root:
   ```bash
   ./bin/brpaul-gmail-auth.sh <CLIENT_ID> <CLIENT_SECRET>
   ```
   Your browser opens, you consent, the script captures the refresh token
   and prints a JSON snippet ready to paste into
   `~/Library/Application Support/BrotherPaul/config.json` under
   `missionControl.gmail`. Then choose **Reload Config** from the menu.

### Permissions

The first time each section runs you'll see a prompt:

- **Calendar** — System Settings → Privacy & Security → **Calendars**.
- **Reminders** — System Settings → Privacy & Security → **Reminders**,
  prompted the first time the Todos section runs or you add a todo.
- **Automation** (for Outlook) — granted on the first AppleScript call;
  configured under **Automation** in Privacy & Security.
- **Full Disk Access** (for notification history) — drop
  `/Applications/BrotherPaul.app` into the **Full Disk Access** list. macOS
  doesn't prompt for this one — you have to add it manually.

If any source can't run, Mission Control shows a one-line status under that
section explaining what's missing.

### Verse of the Day

A Christ-focused verse renders at the top of the digest, rotated daily.
The library ships with **132 public-domain passages** — 61 from the Book of
Mormon and 71 from the four Gospels of the KJV New Testament. Selection is
`day-of-year mod count`, so the same calendar date shows the same verse year
over year.

The user-editable file lives at
`~/Library/Application Support/BrotherPaul/verses.json`. Open it from the
menu via **Edit Daily Verses…** — add, remove, or correct entries. Each
entry has `reference`, `text`, and an optional `source` ("Book of Mormon",
"KJV New Testament", or anything you like — it's printed as the citation
suffix).

A seed-version file (`.verses-seed-version`) lets new releases push expanded
defaults onto existing installs. Increment that marker to a high number if
you've hand-edited the file and want to lock your edits in.

Disable the card entirely: `missionControl.includeVerseOfDay: false`.

### Morning Reminders

A second card under the verse shows one **personal reminder per day**, rotated
`day-of-year mod count` like the verse. There are no shipped defaults —
content lives only in
`~/Library/Application Support/BrotherPaul/reminders.json` (menu →
**Edit Morning Reminders…**), so nothing personal is in the app source or
repo. Each entry has `text` and optional `source`. An empty or missing file
hides the card; edits show up on the next Mission Control refresh without
relaunching. Disable via `missionControl.includeMorningReminder: false`.

### Quick Links

Add static links you want one click away — gratitude journals, devotional
sites, dashboards, whatever you open every morning. Add them under
`missionControl.quickLinks` in `config.json`:

```json
"quickLinks": [
  {
    "label": "Daily Gratitude",
    "url": "https://docs.google.com/spreadsheets/d/.../edit"
  },
  {
    "label": "Engineering dashboard",
    "url": "https://grafana.example.com/d/abc123"
  }
]
```

They appear as a **Quick Links** section in Mission Control, right under
the verse card. Click a row → opens in your default browser. Leave the
array empty (or omit the field) to hide the section.

### Outlook calendar without Azure: iCal subscribe

If your org blocks both Microsoft Graph app registration **and** legacy
Outlook AppleScript (which Microsoft has been deprecating), you can still
get Outlook events into Mission Control through EventKit:

1. In Outlook (or [outlook.office.com](https://outlook.office.com) →
   **Settings ⚙️ → Calendar → Shared calendars → Publish a calendar**),
   publish your calendar and copy the **`.ics`** URL.
2. **Calendar.app → File → New Calendar Subscription** → paste the URL →
   set auto-refresh.
3. Ensure the new subscription's checkbox is **on** in Calendar.app's
   sidebar (EventKit only returns events from visible calendars).
4. **Mission Control → Refresh**.

---

## Permissions

The first launch may prompt for:

- **Accessibility** — required for window snapping and "Hide Other Apps".
  Open **System Settings → Privacy & Security → Accessibility** and enable
  Brother Paul. If you can't find that pane (macOS 27 moved things around),
  open it directly:
  `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"`
- **Calendars** — Mission Control's Events section.
- **Reminders** — Mission Control's Todos section and the **New Todo…** command.
- **Automation** (Microsoft Outlook) — Mission Control's Email section.
- **Full Disk Access** — Mission Control's Notifications section (manual
  add; macOS doesn't prompt).
- **Notifications** — for the "Good morning, work session started" banner.

You can grant or revoke these under **System Settings → Privacy & Security**.

---

## Project layout

```
brpaul/
├── Brother-Paul-PRD.md         # Product requirements
├── README.md                   # This file (developer / reference)
├── USER_GUIDE.md               # End-user walkthrough
├── LICENSE                     # MIT
├── Package.swift               # Swift Package manifest
├── Sources/BrotherPaul/
│   ├── main.swift              # Entry point — starts the AppKit run loop
│   ├── AppDelegate.swift       # Lifecycle, URL handler, snap + MC bootstrap
│   ├── MenuBarController.swift # NSStatusItem + menu + Settings window
│   ├── SettingsView.swift      # SwiftUI editor for modes
│   ├── Models.swift            # AppConfig + LaunchMode + MissionControlConfig
│   ├── ConfigManager.swift     # Reads/writes ~/Library/.../config.json
│   ├── AppLauncher.swift       # Launches apps, opens URLs, hides others
│   ├── SnapZone.swift          # Snap zones + cursor-to-zone mapping
│   ├── WindowSnapper.swift     # AXUIElement move/resize of focused window
│   ├── HotkeyManager.swift     # Carbon RegisterEventHotKey (Ctrl+Opt+*)
│   ├── DragSnapper.swift       # Global mouse monitor → drag-to-edge snap
│   ├── SnapPreviewOverlay.swift # Blue outline previewing the drop zone
│   ├── MissionControlModels.swift      # Digest, DigestItem, SectionResult
│   ├── MissionControlCoordinator.swift # Async fan-out to fetchers
│   ├── MissionControlWindow.swift      # NSWindow wrapper
│   ├── MissionControlView.swift        # SwiftUI digest UI (collapsible)
│   ├── CalendarFetcher.swift           # EventKit upcoming events
│   ├── OutlookFetcher.swift            # AppleScript → Outlook unread mail
│   ├── OutlookCalendarFetcher.swift    # AppleScript → Outlook events (legacy)
│   ├── GmailFetcher.swift              # Gmail REST + OAuth refresh
│   ├── GraphCalendarFetcher.swift      # Microsoft Graph /me/calendarview
│   ├── NotificationsFetcher.swift      # SQLite → NotificationCenter db
│   ├── RemindersFetcher.swift          # EventKit reminders read/add/complete/snooze
│   ├── TodoMonitor.swift               # live todo snapshot → menu badge, menu list, overdue nudges
│   ├── TodoBadge.swift                 # menu-bar badge rules (count + red/orange)
│   ├── TodoParser.swift                # "…tomorrow 3pm" → due date for quick capture
│   ├── VerseOfTheDay.swift             # 132-verse rotation, file-overridable
│   └── MorningReminders.swift          # personal daily reminders (user file only)
├── Resources/
│   ├── Info.plist              # Bundle metadata + usage descriptions
│   └── config.example.json     # Seed config copied on first run
├── bin/
│   ├── brpaul-gmail-auth.sh    # One-time Google OAuth dance
│   └── brpaul-graph-auth.sh    # One-time Microsoft Graph PKCE dance
├── ~/Library/Application Support/BrotherPaul/
│   ├── config.json                  # User-editable settings (auto-seeded)
│   ├── verses.json                  # User-editable verse library (auto-seeded)
│   ├── reminders.json               # User-editable morning reminders (private, never seeded with content)
│   └── .verses-seed-version         # Seed-version marker
└── build-app.sh                # Wraps the binary into BrotherPaul.app
```

---

## Testing & CI

Run the full suite (181 tests, ~0.1s, no network):

```bash
swift test
```

The suite is unit-heavy with one acceptance-level smoke test. Coverage by area:

- **Pure logic** — config decoding & `mode(named:)`, digest sorting, VIP /
  notification-blocklist matching, `brotherpaul://` URL parsing, snap zones,
  verse rotation, morning-reminder selection, agent tool risk/confirmation,
  voice session controller.
- **Mail fetchers** — the network-free response parsers extracted from
  `GmailFetcher` / `GraphMailFetcher` (`parseAccessToken`, `parseMessage(s)`,
  `parseMessageIDs`) are tested against captured Gmail + Graph JSON payloads.
  The `URLSession` calls themselves are thin and intentionally not tested.
- **Acceptance** — `URLLaunchAcceptanceTests` boots a real `AppDelegate` and
  drives the `brotherpaul://start` / `stop` path end-to-end, asserting the
  session reaches `AppLauncher`. A test-only `AppLauncher.sessionSink` seam
  intercepts the launch so **no real apps are opened or quit**. The test
  isolates its config in a temp dir (`BROTHERPAUL_CONFIG_DIR`).

**Not covered (manual verification):** AppKit/SwiftUI UI (`MenuBarController`,
`SettingsView`, Mission Control views), the live `URLSession`/`EventKit`/
AppleScript I/O inside the fetchers, and Carbon hotkey registration.

CI runs `swift build` + `swift test` on `macos-14` for every push and PR that
touches `brp/**`, via [`.github/workflows/brp-ci.yml`](../.github/workflows/brp-ci.yml).

---

## Troubleshooting

**Hotkeys don't do anything.**
1. Brain icon → **Snap Focused Window ▸ Enable Window Snap** is on.
2. Brain icon → **Snap Focused Window ▸ Grant Accessibility Permission…** —
   make sure `/Applications/BrotherPaul.app` is in the list and toggled on.
3. If you ever rebuild and reinstall, macOS may remember the old binary's
   permission grant — the toggle can show **on** while the app is actually
   refused. Reset it and grant again:
   ```bash
   tccutil reset Accessibility com.sls.brotherpaul
   ```
   then **Snap Focused Window ▸ Grant Accessibility Permission…**, and quit
   and relaunch Brother Paul (it only checks the permission at launch).
   `build-app.sh` now pins the code signature's designated requirement to the
   bundle ID, so future rebuilds should keep the grant.

**No blue outline while dragging.**
Same cause as above — the drag monitor is only installed when Accessibility is
granted at launch. Also confirm **Drag Window to Edge to Snap** is on.

**Hotkey conflicts with another app.**
`⌃⌥ ←` overlaps with some terminal "previous-word" bindings. If you need a
different modifier, edit `Sources/BrotherPaul/HotkeyManager.swift` — the
`modifiers` property is a single line — and rebuild. A config-driven
remap is a future enhancement.

**Drag-to-edge snaps when I didn't intend it.**
The detector only fires when the focused window actually moved during the
drag, but if you find it noisy, toggle **Drag Window to Edge to Snap** off
under the Snap submenu.

**`brotherpaul://start` doesn't launch anything.**
Confirm `/Applications/BrotherPaul.app` owns the scheme:
```bash
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -dump | grep -B1 -A2 'claimed schemes:[[:space:]]*brotherpaul:'
```
If a stale `build/BrotherPaul.app` is listed, unregister it:
```bash
.../lsregister -u /path/to/old/BrotherPaul.app
.../lsregister -f /Applications/BrotherPaul.app
```

**One of the apps in a mode doesn't open.**
Check that the name in `apps[]` matches the bundle name in `/Applications/`
(e.g. `Microsoft Teams`, not `Teams`). You can also use a bundle identifier
(`com.microsoft.teams2`) — `AppLauncher.launchApp(named:)` tries that first.

**"End <Mode> Session" appears to do nothing.**
The end action only quits apps that are (a) currently running and (b) listed
in that mode's `apps[]`. If `defaultMode` points at a mode whose `apps` list
doesn't match what's actually running, the menu click still fires and the
"session ended" toast still posts, but no app gets a Quit. The notification
now spells this out — `Custom session ended — no matching apps were running` —
so a mismatched config is visible instead of invisible. Fix by editing
`~/Library/Application Support/BrotherPaul/config.json` so the mode's `apps[]`
matches the display names of the apps you want quit (e.g.
`["Microsoft Outlook", "Slack", "Microsoft Teams"]`), then **Reload Config**
or relaunch.

**Mission Control: Outlook calendar shows "errno -1751" or "AppleScript failed".**
Microsoft has removed the `calendar event` AppleScript class from current
Outlook for Mac builds — there's no toggle that brings it back. Two reliable
workarounds: (1) Microsoft Graph integration (see USER_GUIDE.md → Outlook
calendar via Microsoft Graph), or (2) publish your Outlook calendar as `.ics`
and subscribe to it in macOS Calendar.app (see "Outlook calendar without
Azure" above).

**Mission Control: Outlook mail "AppleScript failed".**
Outlook mail AppleScript still works on most builds. If it fails with
`-1743`, you haven't granted Automation permission yet — System Settings →
Privacy & Security → Automation → BrotherPaul → toggle Microsoft Outlook on.

**Mission Control: "Couldn't read the notification database…".**
Drop `/Applications/BrotherPaul.app` into
**System Settings → Privacy & Security → Full Disk Access**, then click
Refresh. macOS doesn't prompt for this — you have to add it manually.

**Mission Control: "Gmail token refresh failed".**
Most common cause: you regenerated the OAuth client or revoked the grant in
[Google Account → Security → Third-party access](https://myaccount.google.com/permissions).
Run `./bin/brpaul-gmail-auth.sh` again and replace `refreshToken`.

---

## Uninstall

```bash
osascript -e 'tell application "BrotherPaul" to quit'
rm -rf /Applications/BrotherPaul.app
rm -rf "$HOME/Library/Application Support/BrotherPaul"
```
Then remove BrotherPaul from **System Settings → Privacy & Security → Accessibility**
(and Notifications, if listed) and delete any Siri Shortcut you created.

---

## License

[MIT](LICENSE) © 2026 Scott Soward
