import Foundation

/// Saves the last good snapshot per profile as JSON, so cards still show when offline.
/// Never stores tokens.
public struct DiskCache: Sendable {
    /// How long name and avatar from the REST API stay fresh (the API allows only 60 calls/hour without a token).
    public static let profileLifetime: TimeInterval = 24 * 3600

    struct Record: Codable {
        var snapshot: ProfileSnapshot
        var profileFetchedAt: Date
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `~/Library/Application Support/TrackerForGitHub/Cache` (inside the app's or widget's sandbox container).
    public static func standard() -> DiskCache {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let own = base.appendingPathComponent("TrackerForGitHub/Cache", isDirectory: true)
        let group = AppGroup.identifier.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }
        return location(groupContainer: group, own: own, shareWithWidget: WidgetAppearance.isPhone)
    }

    /// Where snapshots are kept. On iPhone and iPad with an App Group, that is the group's folder, so
    /// the app and its widget read and write the same files and the widget shows what the app already
    /// has. Otherwise (no group, or the Mac) each process keeps its own, as before.
    /// Snapshots hold only public profile data; the token is never in them.
    static func location(groupContainer: URL?, own: URL, shareWithWidget: Bool) -> DiskCache {
        guard shareWithWidget, let groupContainer else { return DiskCache(directory: own) }
        let shared = DiskCache(directory: groupContainer.appendingPathComponent("Library/Application Support/TrackerForGitHub/Cache", isDirectory: true))
        // Snapshots an earlier build saved in the app's own folder are copied over once: at the moment
        // the shared folder is first made. Never again after that, or a person removed in the app would
        // come back from the old folder at the next start. The originals stay where they are.
        let files = FileManager.default
        guard !files.fileExists(atPath: shared.directory.path),
              (try? files.createDirectory(at: shared.directory, withIntermediateDirectories: true)) != nil else { return shared }
        for file in (try? files.contentsOfDirectory(at: own, includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" {
            try? files.copyItem(at: file, to: shared.directory.appendingPathComponent(file.lastPathComponent))
        }
        return shared
    }

    private func url(for login: String) -> URL {
        directory.appendingPathComponent("\(login.lowercased()).json")
    }

    func record(for login: String) -> Record? {
        guard let data = try? Data(contentsOf: url(for: login)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Record.self, from: data)
    }

    public func snapshot(for login: String) -> ProfileSnapshot? {
        record(for: login)?.snapshot
    }

    /// The cached profile (name, avatar) if it's younger than 24 hours.
    public func freshProfile(for login: String, now: Date = Date()) -> GitHubProfile? {
        guard let r = record(for: login), now.timeIntervalSince(r.profileFetchedAt) < Self.profileLifetime else { return nil }
        return r.snapshot.profile
    }

    func save(_ snapshot: ProfileSnapshot, profileFetchedAt: Date) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(Record(snapshot: snapshot, profileFetchedAt: profileFetchedAt))
            try data.write(to: url(for: snapshot.login), options: .atomic)
        } catch {
            // A failed cache write only costs offline support; never crash for it.
        }
    }

    public func remove(_ login: String) {
        try? FileManager.default.removeItem(at: url(for: login))
    }
}
