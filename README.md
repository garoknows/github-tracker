<p align="center">
  <img src="App/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="96" alt="">
</p>

<h1 align="center">Tracker for GitHub</h1>

<p align="center">
  Your GitHub Year, Right In Your Menu Bar. Your streak, your year, and your favorite developers. One click away.<br>
  Free, private, open source, no account.
</p>

<p align="center">
  <a href="https://github.com/garoknows/github-tracker/releases/latest"><b>Download For Mac</b></a> ·
  <a href="https://garoknows.github.io/github-tracker/">Website And Live Demo</a> ·
  <a href="docs/INSTALL.md">Install Guide</a> ·
  <a href="#faq">FAQ</a>
</p>

<p align="center">
  <a href="https://github.com/garoknows/github-tracker/actions/workflows/ci.yml"><img src="https://github.com/garoknows/github-tracker/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-blue" alt="macOS 14+">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license">
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/popover-full-dark.png">
    <img src="docs/screenshots/popover-full-light.png" width="520" alt="The menu bar popover: a year of contribution squares, five stats, and the activity overview chart">
  </picture>
</p>

## What It Does

- **Contribution Graph** — the year of green squares, with month and weekday labels and a tooltip on every day ("7 contributions on Oct 21, 2026").
- **Stats** — total for the last year, best day, average per day, current streak, and longest streak.
- **Activity Overview** — GitHub's chart of commits, issues, pull requests, and code review, split four ways, read from the public profile. No token needed for most people.
- **Past Years** — buttons under the graph switch to any of the last four calendar years GitHub has for that person, with that year's graph, total, best day, average, active days, longest streak, and activity overview. The first button (the current year) is the usual last 12 months, like on github.com.
- **Resizable** — drag the grip in the popover's bottom-right corner to make everything smaller or bigger together, from 60% to 140%. Pick the size it opens at (60%, 80%, or 100%) in **Settings → Popover size**; it starts at 80%. Drag up to hide the activity overview. The size you leave it at is how it opens next time, and **Reset** (next to Settings) brings back the default.
- **Right-Click To Quit** — right-click (or Control-click) the squares icon in the menu bar for a menu with Quit.
- **Favorites** — keep up to 10 people and flip between them with a two-finger swipe, the ← → keys, or the ◀ ▶ buttons. Your Primary profile shows as a 7-day strip right in the menu bar.
- **Number In The Menu Bar (Optional)** — Settings → Number in menu bar shows your last 7 days, your current streak, or your last-year total next to the icon. It's off unless you turn it on.
- **Widgets** — Small, Medium, and Large, on the desktop or in Notification Center, with ◀ ▶ buttons to cycle through up to 5 people.
- **Works Offline** — shows the last data it saw, with "Offline, showing data from 2 hr ago." If GitHub changes its page, it says so instead of guessing.
- **Themes** — GitHub Green, Halloween, Ocean, and Mono, in light and dark.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/widget-small-dark.png">
    <img src="docs/screenshots/widget-small-light.png" height="170" alt="Small widget">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/widget-medium-dark.png">
    <img src="docs/screenshots/widget-medium-light.png" height="170" alt="Medium widget">
  </picture>
  <br>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/widget-large-dark.png">
    <img src="docs/screenshots/widget-large-light.png" height="382" alt="Large widget with the activity overview">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-dark.png">
    <img src="docs/screenshots/settings-light.png" height="382" alt="Settings">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/menubar-number-dark.png">
    <img src="docs/screenshots/menubar-number-light.png" width="380" alt="The menu bar: the 7-day strip with the number 93 next to it, set to Last year total">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/popover-year-2025-dark.png">
    <img src="docs/screenshots/popover-year-2025-light.png" width="520" alt="A sample profile's 2025, picked with the year buttons under the graph: the year's graph, five stats, and its activity overview chart">
  </picture>
</p>

## Install

**Download:**
1. Download **Tracker-for-GitHub-x.y.z.dmg** from the [latest release](https://github.com/garoknows/github-tracker/releases/latest).
2. Open it and drag **Tracker for GitHub** into **Applications**.
3. Open the app. It's signed and notarized by Apple, so macOS only asks you to confirm the first time.
4. Click the squares icon in your menu bar and type a GitHub username.

**Or with [Homebrew](https://brew.sh):**

```sh
brew install --cask garoknows/tap/tracker-for-github
```

Step-by-step pictures: **[docs/INSTALL.md](docs/INSTALL.md)**.

## Build From Source

You need macOS 14+ and **Xcode** (free in the Mac App Store).

```sh
git clone https://github.com/garoknows/github-tracker.git
cd github-tracker
./scripts/install.sh
```

The script builds a Release copy, puts it in `/Applications`, and opens it. It prints a clear message if Xcode is missing.

For development, run `swift test --package-path Packages/TrackerKit` for the unit tests (no network needed), and see [CONTRIBUTING.md](CONTRIBUTING.md). The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

## FAQ

**Why Is The Activity Overview Missing For Someone?**
GitHub only shows "Activity overview" for people who turned it on in their profile settings. If they did and it's still missing, paste a free read-only token in Settings. It needs no permissions at all ([create one](https://github.com/settings/personal-access-tokens/new)).

**Does It Show Private Work?**
Only as anonymous squares, and only if that person turned on "Private contributions" on their profile. Private repo names and code are never shown. That's how GitHub's own profile works too.

**Does The Total Match github.com?**
Yes. The graph comes from the same public page GitHub uses for profiles, and the colors use GitHub's own intensity levels.

**Why Can't I Swipe The Widgets?**
macOS widgets only support clicks on buttons, so they have ◀ ▶ instead. Swiping works in the menu bar popover.

**Can The Widgets Use My App Favorites?**
Yes. Widgets show your app favorites automatically. To show different people in one widget, right-click it → Edit Widget, turn off **Use my app favorites**, and type up to 5 usernames.

**What Does The Number Next To The Squares Icon Mean?**
It's off unless you choose one in Settings → Number in menu bar: **Last 7 days** (the same days as the 7-day strip), **Current streak** (days in a row), or **Last year total**. It always describes your Primary profile and matches the card at any hour. Above 9,999 it's shortened, like 12.3k. Offline it keeps the last number it saw.

**Why Does The Streak Say "Through" A Date Instead Of "Today"?**
GitHub groups contributions by UTC day, so in the Americas its new day starts in the late afternoon. The streak shows the date of its last active day the way GitHub's own graph labels it, for example "through Nov 12", so it's right at any hour.

**How Often Does It Refresh?**
Every 30 minutes by default (15 min to 3 hr in Settings). Widgets refresh about every 30 minutes. Refresh in the popover updates right away.

**Something Broke After GitHub Changed Its Site.**
The card says "GitHub changed its page" when that happens, and keeps your last good data instead of guessing. Please [open an issue](https://github.com/garoknows/github-tracker/issues). All of GitHub's page format is handled in one place with saved test pages, so fixes are quick. See [docs/DATA-SOURCES.md](docs/DATA-SOURCES.md).

## Privacy

- No account, no server, no analytics, no third-party code.
- The app talks only to **github.com** and **api.github.com**, plus GitHub's avatar image host for profile pictures.
- The optional token lives only in your **macOS Keychain**, where the app and its widget can both read it. It's never written to disk, settings, or logs, and only ever sent to **api.github.com**, over HTTPS.
- The app and widgets run in Apple's App Sandbox with outgoing network access only.

Details in [SECURITY.md](SECURITY.md).

## Credits

Built with ideas (not code) from these projects. Thank you!

| Project | License | What it inspired |
|---|---|---|
| [menubar-apps/StreakBar](https://github.com/menubar-apps/StreakBar) | GPL-3.0 | Menu bar graph, Homebrew tap |
| [JustinFincher/GitHubContributionsiOS](https://github.com/JustinFincher/GitHubContributionsiOS) | GPL-3.0 | Contribution widgets |
| [lukaskaibel/issues-for-github](https://github.com/lukaskaibel/issues-for-github) | MIT | Reference for the planned v2 sign-in and issue cards |
| [mohummudh/contributions](https://github.com/mohummudh/contributions) | No license declared | Unauthenticated scraping in a native widget |
| [Jeetchavan02/Macos-Github-Widget](https://github.com/Jeetchavan02/Macos-Github-Widget) | No license declared | Swift 6 widget, offline cache |
| [SekulDev/GithubContributionWidgetMacOS](https://github.com/SekulDev/GithubContributionWidgetMacOS) | MIT | One-command install script |

No code from the GPL-licensed projects was copied into this MIT project.

## Support

Tracker for GitHub is free. If it's useful to you, you can [sponsor its development](https://github.com/sponsors/garoknows).

## License

[MIT](LICENSE) © garoknows

---

<sub>Tracker for GitHub is an independent project. It is not affiliated with, endorsed by, or sponsored by GitHub, Inc. "GitHub" is a trademark of GitHub, Inc.</sub>
