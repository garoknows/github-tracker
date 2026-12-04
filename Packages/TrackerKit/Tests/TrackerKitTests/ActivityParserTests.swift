import Foundation
import Testing
@testable import TrackerKit

/// GitHub's "Contribution activity" list, read from the profile page the app already downloads.
@Suite("Recent activity parser")
struct ActivityParserTests {
    typealias Row = ActivityMonth.Row

    @Test func aMonthWithEveryKindOfActivity() throws {
        let month = try #require(ActivityParser.parse(try fixture("activity_month")))
        #expect(month.title == "November 2026")
        #expect(month.groups.map(\.kind) == [.commits, .createdRepositories, .highlight, .pullRequests, .reviews, .issues, .privateContributions])
        #expect(month.groups.map(\.summary) == [
            "Created 37 commits in 3 repositories",
            "Created 2 repositories",
            "Created a pull request in zz-made-up-org/quill.and-ink that received 2 comments",
            "Opened 14 other pull requests in 2 repositories",
            "Reviewed 9 pull requests in 1 repository",
            "Opened 1 other issue in 1 repository",
            "5 contributions in private repositories",
        ])
    }

    @Test func commitsPerRepositoryWithGitHubsCounts() throws {
        let commits = try #require(ActivityParser.parse(try fixture("activity_month"))?.groups.first)
        #expect(commits.rows == [
            Row(repository: "mira-builds/zz-lantern-kit", count: 23),
            Row(repository: "zz-made-up-org/quill.and-ink", count: 1013),
            Row(repository: "mira-builds/zz_paper-boat", count: 1),
        ])
        #expect(commits.notShown == 9)
        #expect(commits.rows[0].url?.absoluteString == "https://github.com/mira-builds/zz-lantern-kit")
    }

    @Test func pullRequestsAndIssuesAddUpOpenClosedAndMerged() throws {
        let groups = try #require(ActivityParser.parse(try fixture("activity_month"))?.groups)
        let pulls = try #require(groups.first { $0.kind == .pullRequests })
        #expect(pulls.rows == [Row(repository: "zz-made-up-org/quill.and-ink", count: 12), Row(repository: "mira-builds/zz_paper-boat", count: 2)])
        let issues = try #require(groups.first { $0.kind == .issues })
        #expect(issues.rows == [Row(repository: "mira-builds/zz-tin-whistle", count: 1)])
        let reviews = try #require(groups.first { $0.kind == .reviews })
        #expect(reviews.rows == [Row(repository: "zz-made-up-org/quill.and-ink", count: 9)])
    }

    @Test func createdRepositoriesHaveNoCountAndOtherGroupsNoRows() throws {
        let groups = try #require(ActivityParser.parse(try fixture("activity_month"))?.groups)
        let created = try #require(groups.first { $0.kind == .createdRepositories })
        #expect(created.rows == [Row(repository: "mira-builds/zz-tin-whistle", count: nil), Row(repository: "mira-builds/zz-lantern-kit", count: nil)])
        // The highlighted pull request and the private line are a sentence only.
        #expect(groups.first { $0.kind == .highlight }?.rows == [])
        #expect(groups.first { $0.kind == .privateContributions }?.rows == [])
    }

    @Test func aMonthWithNothingInItIsAnEmptyMonthNotAFailure() throws {
        let month = try #require(ActivityParser.parse(try fixture("activity_empty")))
        #expect(month.title == "December 2026")
        #expect(month.groups.isEmpty)
    }

    /// W7: a page without the list, or one that isn't a profile page at all, gives nothing: no guesses.
    @Test func pagesWithoutAListGiveNothing() throws {
        #expect(ActivityParser.parse("") == nil)
        #expect(ActivityParser.parse("<html><body>Not Found</body></html>") == nil)
        #expect(ActivityParser.parse(try fixture("calendar_active")) == nil)
        // The saved profile fragments used by the overview tests were trimmed to the chart: no list in them.
        #expect(ActivityParser.parse(try fixture("overview_on")) == nil)
        #expect(ActivityParser.parse(try fixture("overview_off")) == nil)
    }

    /// Nothing from the page is trusted as it stands: no tags or scripts reach the text, odd repository
    /// names are dropped, and the size is limited.
    @Test func hostileOrOddMarkupIsReducedToPlainLimitedText() throws {
        let item = { (summary: String, rows: String) in
            #"<div class="TimelineItem"><div class="TimelineItem-badge"><svg class="octicon octicon-repo-push"></svg></div><div class="TimelineItem-body"><summary class="x"><span class="y">\#(summary)</span></summary>\#(rows)</div></div>"#
        }
        let row = { (name: String) in
            #"<li><a data-hovercard-type="repository" data-hovercard-url="/\#(name)/hovercard" href="/\#(name)">x</a><a class="f6">4 commits</a></li>"#
        }
        let head = #"<h3 class="h6 pr-2"><span>March <span>2031</span></span></h3>"#
        let odd = head + item("Created <b>4</b> commits &amp; <script>zz()</script>more in &lt;one&gt; repository",
                              row("zz-ok/zz-fine") + row("../zz-up/zz-path") + row("zz-ok/zz bad name") + row("zz-ok/zz-fine") + row("https://zz.example/zz"))
        let month = try #require(ActivityParser.parse(odd))
        #expect(month.title == "March 2031")
        let group = try #require(month.groups.first)
        #expect(group.summary == "Created 4 commits & zz()more in <one> repository")
        #expect(group.rows == [Row(repository: "zz-ok/zz-fine", count: 4)], "odd names dropped, a repeated name kept once")
        // Size limits.
        let many = head + String(repeating: item(String(repeating: "zz long ", count: 100), (1...60).map { row("zz-ok/zz-\($0)") }.joined()), count: 40)
        let limited = try #require(ActivityParser.parse(many))
        #expect(limited.groups.count == ActivityParser.maxGroups)
        #expect(limited.groups.allSatisfy { $0.rows.count == ActivityParser.maxRows && $0.summary.count <= ActivityParser.maxSummaryLength })
    }

    /// Saved with the card and read back, and an older saved card (no activity in it) still loads.
    @Test func activityIsSavedWithTheSnapshotAndOldSavedCardsStillLoad() throws {
        let month = try #require(ActivityParser.parse(try fixture("activity_month")))
        let sample = SampleData.snapshot()
        let snapshot = ProfileSnapshot(profile: sample.profile, calendar: sample.calendar, overview: sample.overview,
                                       fetchedAt: sample.fetchedAt, years: [2026], activity: month)
        let data = try JSONEncoder().encode(snapshot)
        #expect(try JSONDecoder().decode(ProfileSnapshot.self, from: data).activity == month)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["activity"] = nil
        let old = try JSONDecoder().decode(ProfileSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.activity == nil)
        #expect(old.calendar == sample.calendar)
    }

    /// Review finding: the last item must end where GitHub's list ends, so nothing after the list
    /// (the "Show more activity" form, anything GitHub adds below) is counted as part of it.
    @Test func nothingAfterTheListBelongsToItsLastItem() throws {
        let page = try fixture("activity_month").replacingOccurrences(
            of: #"<form class="ajax-pagination-form"#,
            with: #"<form class="ajax-pagination-form" data-after="x"><a data-hovercard-type="repository" data-hovercard-url="/zz-after/zz-the-list/hovercard">x</a> 7 repositories not shown "#)
        #expect(page.contains("zz-after/zz-the-list"), "the test page was not changed")
        let month = try #require(ActivityParser.parse(page))
        let last = try #require(month.groups.last)
        #expect(last.kind == .privateContributions && last.rows.isEmpty && last.notShown == 0)
        #expect(!month.groups.flatMap(\.rows).contains { $0.repository == "zz-after/zz-the-list" })
        // And with a kind that does have rows as the last item.
        let commitsLast = #"<h3 class="h6"><span>May 2031</span></h3><div class="TimelineItem"><svg class="octicon octicon-repo-push"></svg><summary class="x"><span>Created 2 commits in 1 repository</span></summary><a data-hovercard-type="repository" data-hovercard-url="/zz-ok/zz-one/hovercard">x</a><a>2 commits</a></div><form class="ajax-pagination-form js-show-more-timeline-form"><a data-hovercard-type="repository" data-hovercard-url="/zz-after/zz-the-list/hovercard">x</a><a>9 commits</a> 4 repositories not shown</form>"#
        let group = try #require(ActivityParser.parse(commitsLast)?.groups.first)
        #expect(group.rows == [Row(repository: "zz-ok/zz-one", count: 2)])
        #expect(group.notShown == 0)
    }
}
