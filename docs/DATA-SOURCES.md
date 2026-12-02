# Data sources

Tracker for GitHub reads only public data from GitHub. This page records exactly what it calls, what was verified, and how it degrades when something changes. Everything was checked live on **October 26, 2026** without logging in.

GitHub groups public contributions by UTC day, so its newest day starts in the late afternoon in the Americas (5 pm in Las Vegas in summer, 4 pm in winter), and the app follows GitHub's days: streaks are labelled with GitHub's date ("through Nov 12") and the menu bar number counts whole days ("Last 7 days"), never "today".

| What | Where it comes from | Login? | Code |
|---|---|---|---|
| Daily contributions (the graph) | `https://github.com/users/{name}/contributions` (HTML) | No | `CalendarParser` |
| Activity overview percentages (the quadrant) | `https://github.com/{name}?action=show&controller=profiles&tab=contributions&user_id={name}` (HTML fragment) | No | `OverviewParser` |
| Name and avatar | `https://api.github.com/users/{name}` (REST, cached 24 h) | No | `GitHubClient.profile` |
| Which years a profile has | The `year-link-YYYY` links in the Activity overview fragment above (no extra request) | No | `YearParser` |
| One past calendar year (graph, total and that year's Activity overview) | `https://github.com/users/{name}/contributions?from=YYYY-01-01&to=YYYY-12-31` (HTML), only when that year's button is clicked | No | `GitHubClient.calendarHTML(for:year:)`, `ProfileLoader.loadYear` |
| Fallback for both of the above | `https://api.github.com/graphql` | Token | `GitHubClient.graphQL` |

Every request sends `User-Agent: TrackerForGitHub/1.0 (+https://github.com/garoknows/github-tracker)`. The client refuses any host other than `github.com` and `api.github.com`, and anything that isn't HTTPS. Avatar images are shown from GitHub's image host (`avatars.githubusercontent.com`), the same place github.com loads them from.

## 1. Contribution calendar

`GET https://github.com/users/{name}/contributions` returns an HTML fragment (about 230 KB) with:

- one `<td class="ContributionCalendar-day">` per day, carrying `data-date="2026-10-21"`, `data-level="0…4"` and an `id` like `contribution-day-component-3-51`;
- a matching `<tool-tip for="contribution-day-component-3-51">` whose text holds the count: `No contributions on October 26th.`, `1 contribution on April 2nd.`, `21 contributions on October 21st.` (thousands use commas: `1,234`);
- the total in `<h2 id="js-contribution-activity-description">`: `93 contributions in the last year`.

It covers 366 or 367 days, starting on a Sunday about a year ago, so the graph always has 53 columns. A user that doesn't exist returns **HTTP 404** with the body `Not Found`.

**Dates are UTC.** Without a login, GitHub groups contributions by UTC date, not by your time zone. In Las Vegas (UTC−7 in summer, UTC−8 in winter) a new UTC day starts at 5 pm or 4 pm, so in the evening GitHub's last square is already "tomorrow" by your clock, and contributions you make then land on it. GitHub's heading total includes that square, so the app treats it as today: the Total tile, best day, average, current streak, the widget and the 7-day menu bar strip all count it, and they always agree with the heading total. GitHub is never more than one day ahead of any time zone, so a date further ahead is ignored. East of UTC (for example Tokyo in the early morning) the opposite happens: GitHub's last square is your yesterday, and the streak label shows that date (for example "through Oct 26") until GitHub's day catches up.

The parser doesn't depend on attribute order. The intensity level comes from GitHub's own `data-level`, so the colors match github.com exactly.

## 2. Activity overview (verified: public, no login)

**Finding: the public profile does expose the percentages without logging in.** The profile page loads its contributions section lazily from:

```
https://github.com/{name}?action=show&controller=profiles&tab=contributions&user_id={name}
```

When requested with the header `X-Requested-With: XMLHttpRequest`, the fragment contains:

```html
<div class="… js-activity-overview-graph-container"
     data-percentages="{&quot;Commits&quot;:53,&quot;Issues&quot;:40,&quot;Pull requests&quot;:7,&quot;Code review&quot;:0}">
```

Without that header GitHub returns a variant without `data-percentages`.

What the fragment looks like in each case:

| Case | What the fragment contains | App shows |
|---|---|---|
| Owner has Activity overview **on** | `activity-overview-box` and `data-percentages` | The quadrant chart |
| Owner turned it **off** | `graph-before-activity-overview` but no `activity-overview-box` | "Activity overview is turned off on this profile." |
| Anything unexpected (layout change, login wall) | Neither | "Add a free token in Settings to show this chart." |
| GitHub rate-limited the request, returned a server error, or the network dropped | (no page) | The last good overview, with "Couldn't refresh the Activity overview, showing the last saved one." If there is none yet: "Couldn't load this chart from GitHub just now." Retried on the next refresh, after GitHub's backoff. |

Saved, trimmed fixtures for all three cases live in `Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/`.

## 3. GraphQL fallback (needs a token)

With a token (which needs no scopes), the app can ask GraphQL for:

```graphql
user(login: $login) {
  contributionsCollection {
    totalCommitContributions totalIssueContributions
    totalPullRequestContributions totalPullRequestReviewContributions
    contributionCalendar { totalContributions weeks { contributionDays { date contributionCount contributionLevel } } }
  }
}
```

It's used:

- for the **quadrant**, when the public fragment doesn't have it. The four totals become whole-number percentages that add up to 100 (largest-remainder rounding).
- for the **calendar**, when the HTML can't be parsed (for example, GitHub redesigned it).

**Known difference:** GraphQL totals count only *public* contributions for other people, while GitHub's own chart also weighs private ones when the owner shares them. For one test profile the public page showed 53% commits / 40% issues / 7% PRs, while GraphQL returned 2 public commits plus 89 restricted contributions. So the app always prefers the public numbers and labels GraphQL-based charts as "computed from GitHub's API with your token."

Verification was done with `gh api graphql` on the developer's machine only. No token is in the code, fixtures or tests.

## 4. Limits and politeness

- **Profiles (REST):** 60 requests/hour without a token. Name and avatar are cached for 24 hours.
- **HTML pages:** fetched once per favorite per refresh (default every 30 minutes), one favorite at a time with a short pause. A refresh asked for while one is already running (the timer and the Refresh button, say) waits for it instead of downloading again, and adding a favorite downloads its graph once.
- **Rate limits:** on `429`, or `403` with `x-ratelimit-remaining: 0`, the client stops calling that host until `Retry-After` / `x-ratelimit-reset`, or backs off 1 → 2 → 4 … 60 minutes. While paused it sends nothing.
- **Offline:** the last good data per profile is cached on disk and shown with "Offline, showing data from 2 hr ago." The note names the real cause when it isn't the network: "Paused by GitHub", "GitHub changed its page", or "GitHub has no user named @name anymore".

## 5. If GitHub changes something

1. Save fresh HTML into the fixtures folder.
2. Run `swift test --package-path Packages/TrackerKit`. The parser tests show what broke.
3. Fix `CalendarParser` or `OverviewParser`; nothing else reads GitHub's markup.

Users with a token keep working through GraphQL in the meantime.

**If only the hover text changes** (the day squares are still there but their counts can't be read), the app never guesses one contribution per colored square. Without a token it shows the last good saved data with "GitHub changed its page, daily counts may be off. Showing saved data from …". With nothing saved yet, it shows the colors with estimated counts and "GitHub changed its page, daily counts may be off.", and never saves those estimates. With a token it reads the real counts from GraphQL.

## 4. Past years (verified December 1, 2026, without logging in)

**Which years.** The contributions fragment from section 2 also carries GitHub's year list, one link per year the profile has, newest first:

```html
<a id="year-link-2025" class="js-year-link filter-item …" aria-label="Contribution activity in 2025, 2 of 16" …>
```

The app reads the four digits from each `id="year-link-YYYY"` (ignoring anything before 2008), saves the list with the card, and keeps the last saved list if a refresh can't read the fragment. GitHub's own list marks the newest year as selected while showing the last 12 months, so the app's first button works the same way: labelled with the current year (the year of GitHub's newest day, which is UTC), showing the usual last 12 months. Up to four earlier years get their own button.

**One year.** `GET https://github.com/users/{name}/contributions?from=2025-01-01&to=2025-12-31` returns the same kind of HTML as section 1, covering exactly January 1 to December 31 (365 or 366 cells; checked on 2016, 2020, 2021, 2024 and 2025 pages of four public profiles), with:

- the day cells and hover text exactly as in section 1;
- the heading `<h2 id="js-contribution-activity-description">` reading, for example, `638 contributions in 2025`, which matched the sum of the day counts on every page checked;
- **that year's own Activity overview** in `data-percentages` (the percentages differ from year to year), or, for a profile with the overview turned off, `graph-before-activity-overview` without `activity-overview-box`. `OverviewParser` reads both cases from this page as it does from the fragment.

So a past year costs one request, made only when its button is clicked, and is kept in memory until the app quits (never written to disk). Refresh reloads the year shown. If the page can't be read, the card says what happened ("Couldn't reach GitHub to load 2025. Check your internet connection.") with a Try again button; a year already on screen stays there if a reload fails because the network dropped, GitHub slowed the app down or GitHub had a server error. Days outside the requested year are dropped, in case GitHub ever pads the range to whole weeks. A token doesn't change anything for past years: there is no GraphQL fallback for them.

