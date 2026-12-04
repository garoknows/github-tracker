import Foundation

/// One month of GitHub's "Contribution activity" list from a public profile: what the person did,
/// in which repositories, and how much. Only what GitHub shows publicly, in GitHub's own words.
public struct ActivityMonth: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case commits, createdRepositories, pullRequests, issues, reviews, privateContributions, highlight, other
    }

    /// One repository in a group, with GitHub's count for it (commits, pull requests, issues or
    /// reviews, by the group's kind). A created repository has no count.
    public struct Row: Hashable, Codable, Sendable {
        /// "owner/name"
        public let repository: String
        public let count: Int?

        public init(repository: String, count: Int?) {
            self.repository = repository
            self.count = count
        }

        /// The repository's page on github.com.
        public var url: URL? { URL(string: "https://github.com/\(repository)") }
    }

    public struct Group: Hashable, Codable, Sendable {
        public let kind: Kind
        /// GitHub's sentence: "Created 37 commits in 3 repositories".
        public let summary: String
        public let rows: [Row]
        /// Repositories GitHub left off its list ("9 repositories not shown").
        public let notShown: Int

        public init(kind: Kind, summary: String, rows: [Row], notShown: Int = 0) {
            self.kind = kind
            self.summary = summary
            self.rows = rows
            self.notShown = notShown
        }
    }

    /// GitHub's heading: "November 2026".
    public let title: String
    public let groups: [Group]

    public init(title: String, groups: [Group]) {
        self.title = title
        self.groups = groups
    }
}

extension ActivityMonth {
    /// The first and last day of the month before the one `day` is in.
    public static func monthBefore(_ day: CivilDate) -> (from: CivilDate, to: CivilDate) {
        let last = CivilDate(year: day.year, month: day.month, day: 1).adding(days: -1)
        return (CivilDate(year: last.year, month: last.month, day: 1), last)
    }
}

/// Reads the "Contribution activity" list out of a profile page fragment. The current month is in
/// the fragment the app already downloads for the Activity overview; an earlier month comes from
/// `https://github.com/{name}?tab=overview&from=…&to=…&include_header=no`.
public enum ActivityParser {
    /// Limits, so a strange page can't fill the screen or the saved file.
    public static let maxGroups = 12
    public static let maxRows = 25
    public static let maxSummaryLength = 160

    /// The month in the page, or nil when the page has no activity list that can be read.
    public static func parse(_ html: String) -> ActivityMonth? {
        // The month heading is how the list is recognised; without it, nothing is read (no guessing).
        guard let heading = firstGroup(#"<h3 class="h6[^"]*"[^>]*>(.*?)</h3>"#, in: html).map(plainText),
              heading.range(of: #"^[A-Z][a-z]+ \d{4}$"#, options: .regularExpression) != nil else { return nil }
        // The list ends where GitHub's "Show more activity" form begins; nothing after it is read.
        let end = [#"ajax-pagination-form"#, #"js-show-more-timeline-form"#].compactMap { html.range(of: $0)?.lowerBound }.min()
        let list = end.map { String(html[..<$0]) } ?? html
        // Each thing GitHub lists is one "TimelineItem"; the badge's icon says which kind it is.
        let items = list.components(separatedBy: #"class="TimelineItem">"#).dropFirst()
        var groups: [ActivityMonth.Group] = []
        for item in items {
            guard groups.count < maxGroups else { break }
            let kind = firstGroup(#"octicon-([a-z-]+)"#, in: item).map(Self.kind) ?? .other
            let sentence: String?
            switch kind {
            case .highlight: sentence = firstGroup(#"<h4[^>]*>(.*?)</h4>"#, in: item)
            default:
                sentence = firstGroup(#"<summary[^>]*>\s*<span[^>]*>(.*?)</span>"#, in: item)
                    ?? firstGroup(#"TimelineItem-body">\s*<span[^>]*>(.*?)</span>"#, in: item)
            }
            guard let sentence else { continue }
            let summary = String(plainText(sentence).prefix(maxSummaryLength))
            guard !summary.isEmpty else { continue }
            let hasRows = kind != .highlight && kind != .privateContributions
            let notShown = firstGroup(#"(\d+)\s+repositor(?:y|ies) not shown"#, in: item).flatMap { Int($0) } ?? 0
            groups.append(.init(kind: kind, summary: summary, rows: hasRows ? rows(in: item, kind: kind) : [], notShown: notShown))
        }
        return ActivityMonth(title: heading, groups: groups)
    }

    static func kind(forIcon icon: String) -> ActivityMonth.Kind {
        switch icon {
        case "repo-push": .commits
        case "repo": .createdRepositories
        case "git-pull-request": .pullRequests
        case "issue-opened": .issues
        case "eye": .reviews
        case "lock": .privateContributions
        case "flame": .highlight
        default: .other
        }
    }

    /// The repositories named in one item, in GitHub's order, each with the count that follows its name.
    static func rows(in item: String, kind: ActivityMonth.Kind) -> [ActivityMonth.Row] {
        let marker = #"data-hovercard-type="repository" data-hovercard-url="/"#
        var rows: [ActivityMonth.Row] = []
        var seen = Set<String>()
        for part in item.components(separatedBy: marker).dropFirst() {
            guard rows.count < maxRows else { break }
            guard let end = part.range(of: #"/hovercard""#) else { continue }
            let name = String(part[..<end.lowerBound])
            guard isRepositoryName(name), seen.insert(name.lowercased()).inserted else { continue }
            let rest = String(part[end.upperBound...])
            let count: Int?
            switch kind {
            case .commits: count = firstGroup(#">\s*([\d,]+) commits?\s*<"#, in: rest).flatMap(number)
            case .reviews: count = firstGroup(#">\s*([\d,]+) pull requests?\s*<"#, in: rest).flatMap(number)
            case .pullRequests, .issues:
                // "3 open, 2 closed, 7 merged" in GitHub's little state badges: the row's total is their sum.
                let states = allGroups(#"class="State[^"]*"[^>]*>\s*([\d,]+)\s*<"#, in: rest).compactMap(number)
                count = states.isEmpty ? nil : states.reduce(0, +)
            default: count = nil
            }
            rows.append(.init(repository: name, count: count))
        }
        return rows
    }

    /// "owner/name" with only the characters GitHub allows in each; anything else is not shown or linked.
    static func isRepositoryName(_ name: String) -> Bool {
        name.count <= 140 && name.range(of: #"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})/[A-Za-z0-9._-]{1,100}$"#, options: .regularExpression) != nil
            && !name.hasSuffix("/.") && !name.hasSuffix("/..")
    }

    private static func number(_ text: String) -> Int? { Int(text.replacingOccurrences(of: ",", with: "")) }

    /// Text with every tag removed, the few entities GitHub uses turned back into characters, and
    /// runs of spaces and line breaks made one space. What comes out is shown as plain text only.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
        for (entity, character) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " "), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        return text.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        allGroups(pattern, in: text, limit: 1).first
    }

    private static func allGroups(_ pattern: String, in text: String, limit: Int = 50) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        var found: [String] = []
        regex.enumerateMatches(in: text, range: NSRange(text.startIndex..., in: text)) { match, _, stop in
            if let match, let range = Range(match.range(at: 1), in: text) { found.append(String(text[range])) }
            if found.count >= limit { stop.pointee = true }
        }
        return found
    }
}
