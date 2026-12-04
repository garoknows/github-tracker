# Architecture

Tracker for GitHub is two apps built from one code base: a Mac menu bar app (released) and an iPhone and iPad app (in progress, simulator only). Both show a GitHub contribution graph, stats and the Activity overview for up to 10 people, in the app and in widgets. Neither has a server or an account: each device talks to GitHub itself and keeps its own data.

This page is kept in step with the code. `ArchitectureDocTests` reads it and fails when a limit in Appendix B or a test name in Appendix C no longer matches.

## 1. Overview

```mermaid
flowchart TB
  subgraph Mac["Mac app (App/, Widgets/)"]
    MacApp["Menu bar app<br/>popover, Settings"]
    MacWidgets["Widgets"]
  end
  subgraph iOS["iPhone and iPad app (iOS/, Widgets/)"]
    PhoneApp["App<br/>cards, Settings"]
    PhoneWidgets["Widgets<br/>(same source file as the Mac's)"]
  end
  subgraph Kit["TrackerKit (Packages/TrackerKit), shared"]
    Model["AppModel<br/>favorites, results, refresh, token"]
    Loader["ProfileLoader"]
    Client["GitHubClient<br/>HTTPS, github.com and api.github.com only"]
    Views["Drawing views<br/>graph, tiles, chart, widget layouts"]
    PhoneViews["Phone/ views<br/>iPhone layout, Settings"]
    Cache["DiskCache<br/>last good snapshot per person"]
    Tokens["KeychainTokenStore"]
    Group["AppGroup<br/>shared favorites and settings"]
  end
  GitHub[("GitHub")]
  MacApp --> Model
  PhoneApp --> Model
  PhoneApp --> PhoneViews
  MacWidgets --> Loader
  PhoneWidgets --> Loader
  Model --> Loader
  Loader --> Client --> GitHub
  Loader --> Cache
  Loader --> Tokens
  Model --> Group
  MacWidgets --> Group
  PhoneWidgets --> Group
```

What is shared and what is not:

- **Shared as is:** data types, parsers, the network client, the loader, the disk cache, the token store, the drawing views and the widget layouts.
- **Mac only** (inside `#if os(macOS)`): the menu bar icon and number, the popover with its grip and footer, the Mac Settings panel, launch at login, opening links through `NSWorkspace`.
- **iPhone and iPad only** (`TrackerKit/Phone/`, inside `#if os(iOS)`): the iPhone card layout, the pager, Welcome, the Add sheet and Settings. An iPad shows the Mac card itself, centered, and switches to the iPhone layout when its window is narrow.
- **Words that differ by platform** live in one place, `PlatformWords`; words both apps show live in `AppWords`.

## 2. Core flows

```mermaid
flowchart LR
  A1["1. Add a person"] --> A2["2. Load"] --> A3["3. Save snapshot"]
  R1["4. Refresh"] --> A2
  W1["5. Widget timeline"] --> A2
  T1["6. Save token"] --> T2["7. Keychain"] --> R1
  L1["8. Widget tap (iPhone)"] --> L2["9. Open that card"]
```

1. **Add a person.** The typed text becomes a username (`Username.normalize`). A name already in the list, an eleventh name or an impossible name is refused with a message. Otherwise one load both checks the person exists and fills the card.
2. **Load** (`ProfileLoader.load`). The public contributions page gives the graph; the public profile page gives the Activity overview and the list of years; the REST API gives name and avatar. With a token, GraphQL is the fallback when GitHub's page can't be read. Requests go only to `github.com` and `api.github.com`, only over HTTPS; the token is sent only to `api.github.com`. Avatar pictures come from GitHub's image host (`githubusercontent.com`), with no token.
3. **Save snapshot.** The last good result per person is written as JSON (`DiskCache`). A failed load never replaces it: the card keeps showing the saved data with a note saying how old it is and why.
4. **Refresh.** One person at a time, with a pause between people. On the Mac a timer does it. On iPhone it happens when the app is opened and the saved data is old, on pull to refresh, and after the token changes.
5. **Widget timeline.** A widget loads the person it shows (the app's favorites through the App Group, or the usernames typed in Edit Widget) and asks to be refreshed again later. Its ◀ ▶ buttons move between people.
6. **Save token.** The token is first tested against GitHub. Only a working token is saved.
7. **Keychain.** The token lives only in the Keychain, in the group the app shares with its widget when that is allowed, otherwise in the app's own. If the Keychain refuses, the token is saved nowhere and the app says so.
8. **Widget tap (iPhone).** The widget's link is `trackerforgithub://card/<username>`. On the Mac a tap opens the person's page on github.com instead.
9. **Open that card.** The app accepts only that exact link shape with a valid username, and shows the card if the person is a favorite.

## Appendix A: where each thing lives

| Thing | Where | Why | Who can read it |
| --- | --- | --- | --- |
| Favorites, color theme, appearance | The App Group's settings when the build has one, otherwise the app's own settings | The widget follows the app's favorites | The app and its widget |
| Last good snapshot per person | JSON files in Application Support, inside the app's (or the widget's) own container | Cards still show when offline | Only the process that wrote them |
| Past years | Memory only | They hardly change and are cheap to load again | The running app |
| GitHub token | The Keychain only | It is a secret | The app, and its widget through the shared group |
| Which person a widget shows | The widget's own settings | Each widget pages on its own | The widget |
| Everything else | Nowhere | No server, no account, no analytics | Nobody |

Each device keeps its own favorites. Nothing syncs between devices.

## Appendix B: limits

| Limit | Value | In the code |
| --- | --- | --- |
| Favorites | 10 | `AppModel.maxFavorites` |
| Usernames typed into one widget | 5 | `ProfilesIntent` (`user1` to `user5`) |
| Past years offered besides the current one | 4 | `AppModel.pastYearCount` |
| iPhone: saved data counts as old after | 15 minutes | `AppModel.staleAfter` |
| Widget asks for a new timeline after | 30 minutes | `Provider.timeline` |
| Name and avatar are kept for | 24 hours | `DiskCache.profileLifetime` |
| Pause between two people in a refresh | 400 ms | `AppModel.refreshAll` |
| Request timeout | 20 seconds | `GitHubClient` |
| Widget avatar download timeout | 10 seconds | `Provider.avatarData` |
| iPad shows the Mac card from a width of | 600 pt | `PhoneLayout.cardLayoutMinWidth` |
| Smallest text on iPhone | 11 pt | `PhoneLayout.minimumFont` |

Change a value when users hit it: for example more favorites if people ask, or a longer staleness limit if GitHub starts refusing requests.

## Appendix C: what can go wrong

| Step | What goes wrong | What the user sees | Test |
| --- | --- | --- | --- |
| 1 | No such user | "No GitHub user named …" under the field | `addingAnUnknownNameStillSaysSo` |
| 1 | Offline while adding | The offline message; nobody is added | `addingWhileOfflineStillSaysSo` |
| 2 | Offline with saved data | The saved card with "Offline, showing data from …" | `offlineFallsBackToCacheWithTimestamp` |
| 2 | GitHub says slow down | Saved data; no request until GitHub's wait is over | `rateLimitBacksOffWithoutHammering` |
| 2 | GitHub changed its page | Saved data with its own note, not "Offline" | `pageLayoutChangedIsNotCalledOffline` |
| 2 | The account was deleted | Saved data with "GitHub has no user named … anymore" | `deletedAccountIsNotCalledOffline` |
| 2 | A request to any other host | Refused; nothing is sent | `refusesOtherHosts` |
| 3 | Daily counts can't be read | Good saved data wins over guesses | `keepsGoodSavedDataInsteadOfGuessing` |
| 4 | A favorite removed while it loads | It does not come back | `removingAFavoriteWhileItLoadsDoesNotBringItBack` |
| 4 | iPhone: app opened with fresh data | Nothing is downloaded | `openingTheAppRefreshesOnlyDataOlderThan15Minutes` |
| 5 | Widget layout too tall for a small iPhone widget | The graph gets shorter; nothing is cut off | `everyLayoutFitsEveryIPhoneWidgetSize` |
| 7 | The Keychain refuses | "Couldn't save the token in your Keychain"; saved nowhere | `whenTheKeychainRefusesTheTokenIsSavedNowhereAndTheAppSaysSo` |
| 7 | iPhone: a saved token must still be there | It is found again after saving | `aSavedTokenIsStillThereAfterSaving` |
| 7 | The token leaking into settings or cache files | Never | `aSavedTokenIsNeitherInTheSettingsNorInTheCacheFiles` |
| 9 | A link that is not a card link | Ignored | `cardLinksCarryOneValidUsername` |
