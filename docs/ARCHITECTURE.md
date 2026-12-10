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
- **iPhone and iPad only** (`TrackerKit/Phone/`, inside `#if os(iOS)`): the iPhone card layout, the pager, Welcome, the Add sheet and Settings. An iPad shows the shared card as large as its window allows, with a Recent Activity panel beside or under it, and switches to the iPhone layout when its window is narrow.
- **Words that differ by platform** live in one place, `PlatformWords`; words both apps show live in `AppWords`.

## 2. Core flows

```mermaid
flowchart LR
  A1["1. Add a person"] --> A2["2. Load"] --> A3["3. Save snapshot"]
  R1["4. Refresh"] --> A2
  W1["5. Widget timeline"] --> A2
  T1["6. Save token"] --> T2["7. Keychain"] --> R1
  L1["8. Widget tap (iPhone)"] --> L2["9. Open that card"]
  P1["10. Recent Activity (iPad)"] --> P2["11. The month before"]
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
10. **Recent Activity (iPad).** The public profile page loaded in step 2 also lists the current month's public activity: what the person did, in which repositories, and how much. `ActivityParser` reads it as plain text (tags removed, repository names checked, sizes limited) and it is saved with the snapshot. No extra request.
11. **The month before.** When the iPad's panel is on screen, the month before the current one is loaded with one small request per person (`github.com/<name>?tab=overview&from=…&to=…`), kept in memory for the session and never saved. If it fails, the panel shows the months it has.

On iPhone and iPad the same timeline also feeds three Lock Screen widgets (rectangular, round, one line). Their seven days, like the card's "Last 7 Days" tile, end on the day the current streak is counted from: GitHub's newest day, or the day before while that day (a UTC day) is still empty (`ContributionCalendar.lastSevenDays`); the Mac's menu bar strip and number keep GitHub's newest seven days. The Lock Screen, and the tinted and clear home screen styles, draw a widget in one tint, so there the graph and the seven-day squares show "more" by brightness instead of by color (`GraphShading`).

The iPhone card is laid out for the height its screen has (`PhoneCardFit`): the chart takes what is left under the tiles, so the whole card is on the first screen; when it can't fit, it scrolls. Text on the iPhone and iPad screens follows the text size chosen in iOS Settings up to 140% (`PhoneLayout.textScale`).

The iPhone and iPad app has a tip jar in Settings (`TipJar`): three consumable tips through Apple's In-App Purchase, a thank-you, nothing unlocked. Thanks are said only when Apple's signed receipt checks out and the purchase is settled with the store. From launch the app listens to StoreKit's `Transaction.updates`, so a tip approved later (Ask to Buy), completed after an interruption, or left unsettled when the app quit is finished and thanked too. The only thing the app stores is one yes/no in its settings: that a thank-you is owed and has not been on screen yet (the store reports a settled purchase only once). In sample mode the tips take no money; `iOS/StoreKit/Tips.storekit` is a local test file for Xcode and the UI tests and is not part of the built app.

On iPhone and iPad, step 5 first looks at the snapshot the app saved (steps 3 and 4 write into the folder the widget reads): when it is younger than 15 minutes the widget shows it without downloading. A Release build has none of the test-only launch switches (`LaunchMode`); they exist in Debug and test builds only.

## Appendix A: where each thing lives

| Thing | Where | Why | Who can read it |
| --- | --- | --- | --- |
| Favorites, color theme, appearance | The App Group's settings when the build has one, otherwise the app's own settings | The widget follows the app's favorites, and on iPhone and iPad its light or dark | The app and its widget |
| Last good snapshot per person (with the current month's activity) | JSON files in Application Support. iPhone and iPad with an App Group: inside the group's folder. Otherwise, and on the Mac: inside the app's (or the widget's) own container | Cards still show when offline; on iPhone the widget shows what the app already has | iPhone and iPad: the app and its widget. Mac: only the process that wrote them |
| The month before the current one (iPad panel) | Memory only | A finished month doesn't change; one request per session is enough | The running app |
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
| iPad layout from a width of | 600 pt | `PhoneLayout.cardLayoutMinWidth` |
| iPad: panel beside the card from a width of | 1100 pt | `PadLayout.besideMinWidth` |
| iPad: the card is drawn at most at | 180% | `PadLayout.maxScale` |
| iPhone widget reuses a saved snapshot younger than | 15 minutes | `AppModel.staleAfter` in `Provider.entry` |
| iPhone card: the chart is never drawn smaller than | 112 pt | `PhoneCardFit.chartMin` |
| Largest text scale for the system's larger text sizes | 140% | `PhoneLayout.largestTextScale` |
| Tips offered | 3 | `TipJar.productIDs` |
| Activity groups read per month | 12 | `ActivityParser.maxGroups` |
| Repositories read per activity group | 25 | `ActivityParser.maxRows` |
| Longest activity sentence kept | 160 characters | `ActivityParser.maxSummaryLength` |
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
| 5 | iPhone widget: the shared snapshot is old or missing | The widget downloads, and saves for the app too | `aWidgetDownloadsWhenTheSharedSnapshotIsOldOrMissing` |
| 5 | iPhone widget: old snapshot and no network | The old snapshot stays | `aWidgetKeepsTheOldSnapshotWhenTheDownloadFails` |
| 10 | GitHub's page has no activity list | The card loads as usual; the panel says the list wasn't included | `aPageWithoutTheListStillLoadsTheCard` |
| 10 | The page can't be fetched | The saved list is kept | `aFailedRefreshKeepsTheSavedActivity` |
| 10 | Odd or hostile markup in the list | Plain, limited text; odd repository names dropped | `hostileOrOddMarkupIsReducedToPlainLimitedText` |
| 11 | The month before can't be loaded or read | Only the months it has; the card is not marked failed | `aFailedEarlierMonthShowsNothingAndCanBeTriedAgain` |
| App start | A Release build started with a test switch | The real app | `withoutTheSwitchesEveryLaunchIsTheRealApp` |
| Tip jar | The store gives no tips, or fails | "Tips aren't available right now."; no made-up prices | `noTipsOrAStoreErrorMeansUnavailable` |
| Tip jar | A payment is cancelled, pending, fails, or its receipt doesn't check out | No thank-you; a failure says nobody was charged | `nothingButAConfirmedPaymentIsThanked` |
| Tip jar | A second tap while one payment runs | No second payment | `aSecondTapWhileOnePaymentRunsDoesNothing` |
| iPhone card | The card can't fit the screen (a long note, large text) | It keeps its full-size chart and scrolls | `theChartTakesWhatIsLeftBetweenItsSmallestAndLargestSize` |
