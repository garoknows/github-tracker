import Foundation
import Testing
@testable import TrackerKit

/// iPhone and iPad: the app and its widget keep their saved snapshots in one place (the App Group's
/// folder), so a widget shows what the app already has, at once, and downloads only when that is old.
@Suite("Snapshots shared with the widget")
struct SharedSnapshotTests {
    func scratch(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("TrackerKitTests-\(UUID().uuidString)/\(name)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func snapshot(_ login: String, fetchedAt: Date) -> ProfileSnapshot {
        let s = SampleData.snapshot(login: login, name: login)
        return ProfileSnapshot(profile: s.profile, calendar: s.calendar, overview: s.overview, fetchedAt: fetchedAt)
    }

    // MARK: Where the files are

    @Test func withAnAppGroupTheSnapshotsLiveInItsFolder() throws {
        let group = try scratch("group"), own = try scratch("own")
        let cache = DiskCache.location(groupContainer: group, own: own, shareWithWidget: true)
        #expect(cache.directory.path.hasPrefix(group.path))
        #expect(cache.directory.lastPathComponent == "Cache")
        // The widget, given the same group folder and its own (different) container, gets the same place.
        let widgetOwn = try scratch("widget-own")
        #expect(DiskCache.location(groupContainer: group, own: widgetOwn, shareWithWidget: true).directory == cache.directory)
    }

    @Test func withoutAnAppGroupOrOnTheMacEachKeepsItsOwn() throws {
        let group = try scratch("group"), own = try scratch("own")
        #expect(DiskCache.location(groupContainer: nil, own: own, shareWithWidget: true).directory == own)
        // The Mac app is as in 1.3.0: its own folder, group or not.
        #expect(DiskCache.location(groupContainer: group, own: own, shareWithWidget: false).directory == own)
    }

    /// W12: moving house loses nothing. Snapshots saved by an earlier build in the app's own folder
    /// are copied over the first time, and a newer shared file is never replaced by an older one.
    @Test func snapshotsSavedByAnEarlierBuildAreCarriedOver() throws {
        let group = try scratch("group"), own = try scratch("own")
        let old = Date(timeIntervalSince1970: 1_800_000_000)
        DiskCache(directory: own).save(snapshot("mira-builds", fetchedAt: old), profileFetchedAt: old)
        DiskCache(directory: own).save(snapshot("octo-sample", fetchedAt: old), profileFetchedAt: old)
        let shared = DiskCache.location(groupContainer: group, own: own, shareWithWidget: true)
        #expect(shared.snapshot(for: "mira-builds")?.fetchedAt == old)
        #expect(shared.snapshot(for: "octo-sample") != nil)
        // The originals are left where they were (nothing is deleted).
        #expect(DiskCache(directory: own).snapshot(for: "mira-builds") != nil)
        // Later, the shared copy is newer: asking again must not put the old one back.
        let newer = old.addingTimeInterval(3600)
        shared.save(snapshot("mira-builds", fetchedAt: newer), profileFetchedAt: newer)
        let again = DiskCache.location(groupContainer: group, own: own, shareWithWidget: true)
        #expect(again.snapshot(for: "mira-builds")?.fetchedAt == newer)
    }

    // MARK: What the widget downloads

    func loader(_ t: FakeTransport, cache: DiskCache, now: Date) -> ProfileLoader {
        ProfileLoader(client: GitHubClient(transport: t), cache: cache, tokens: MemoryTokenStore(), now: { now })
    }

    @Test func aWidgetShowsAFreshSharedSnapshotWithoutDownloading() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cache = tempCache()
        cache.save(snapshot("garoknows", fetchedAt: now.addingTimeInterval(-14 * 60)), profileFetchedAt: now)
        let result = await loader(t, cache: cache, now: now).loadForWidget("garoknows", reuseYoungerThan: 15 * 60)
        #expect(t.urls.isEmpty, "requests made: \(t.urls.count)")
        #expect(result.snapshot?.fetchedAt == now.addingTimeInterval(-14 * 60))
        #expect(result.error == nil)
    }

    @Test func aWidgetDownloadsWhenTheSharedSnapshotIsOldOrMissing() async throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for age in [16.0 * 60, nil] as [Double?] {
            let t = FakeTransport()
            try stubbedGaro(t)
            let cache = tempCache()
            if let age { cache.save(snapshot("garoknows", fetchedAt: now.addingTimeInterval(-age)), profileFetchedAt: now) }
            let result = await loader(t, cache: cache, now: now).loadForWidget("garoknows", reuseYoungerThan: 15 * 60)
            #expect(t.count("/users/garoknows/contributions") == 1)
            #expect(result.snapshot?.calendar.total == 93)
            // What it downloaded is saved where the app reads it too.
            #expect(cache.snapshot(for: "garoknows")?.fetchedAt == now)
        }
    }

    /// W12: an old shared snapshot is still shown when the download fails.
    @Test func aWidgetKeepsTheOldSnapshotWhenTheDownloadFails() async throws {
        let t = FakeTransport()
        t.offline = true
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cache = tempCache()
        cache.save(snapshot("garoknows", fetchedAt: now.addingTimeInterval(-3 * 3600)), profileFetchedAt: now)
        let result = await loader(t, cache: cache, now: now).loadForWidget("garoknows", reuseYoungerThan: 15 * 60)
        #expect(result.snapshot?.fetchedAt == now.addingTimeInterval(-3 * 3600))
        #expect(result.error == .offline)
    }

    /// The Mac's widget is as in 1.3.0: it always downloads (it shares no folder with the app).
    @Test func withNoReuseTheWidgetAlwaysDownloads() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cache = tempCache()
        cache.save(snapshot("garoknows", fetchedAt: now.addingTimeInterval(-60)), profileFetchedAt: now)
        _ = await loader(t, cache: cache, now: now).loadForWidget("garoknows", reuseYoungerThan: 0)
        #expect(t.count("/users/garoknows/contributions") == 1)
    }

    /// A snapshot dated in the future (a wrong clock) is not trusted as fresh.
    @Test func aSnapshotFromTheFutureIsNotCalledFresh() async throws {
        let t = FakeTransport()
        try stubbedGaro(t)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cache = tempCache()
        cache.save(snapshot("garoknows", fetchedAt: now.addingTimeInterval(3600)), profileFetchedAt: now)
        _ = await loader(t, cache: cache, now: now).loadForWidget("garoknows", reuseYoungerThan: 15 * 60)
        #expect(t.count("/users/garoknows/contributions") == 1)
    }

    /// Review finding: the carry-over ran on every start, so a person removed in the app came back
    /// from the earlier build's folder. It runs once: when the shared folder is first made.
    @Test func aRemovedPersonDoesNotComeBackFromTheEarlierBuildsFolder() throws {
        let group = try scratch("group"), own = try scratch("own")
        let old = Date(timeIntervalSince1970: 1_800_000_000)
        DiskCache(directory: own).save(snapshot("mira-builds", fetchedAt: old), profileFetchedAt: old)
        DiskCache(directory: own).save(snapshot("octo-sample", fetchedAt: old), profileFetchedAt: old)
        let shared = DiskCache.location(groupContainer: group, own: own, shareWithWidget: true)
        #expect(shared.snapshot(for: "mira-builds") != nil)
        shared.remove("mira-builds")
        // The next launch, and every widget reload, asks for the location again.
        for _ in 0..<3 {
            let again = DiskCache.location(groupContainer: group, own: own, shareWithWidget: true)
            #expect(again.snapshot(for: "mira-builds") == nil, "a removed person's old snapshot was copied back")
            #expect(again.snapshot(for: "octo-sample") != nil)
        }
    }
}
