import Foundation

/// The short labels of the shared card, chart and widgets, and of the iPhone and iPad screens: tile
/// titles and the line under them, chart axes, widget numbers, section titles and buttons. (The
/// Mac's own Settings panel and menu still type theirs in place, as in 1.3.0.) They are written in Title Case, and a test
/// checks each one. Whole sentences (notes, explanations, error messages) are not labels and live
/// in `AppWords`, `PlatformWords` and the error types.
public enum Labels {
    // Stat tiles
    public static let total = "Total"
    public static let bestDay = "Best Day"
    public static let average = "Average"
    public static let currentStreak = "Current Streak"
    public static let longestStreak = "Longest Streak"
    public static let activeDays = "Active Days"
    public static let lastSevenDays = "Last 7 Days"
    public static let bestMonth = "Best Month"
    // Under a tile's number
    public static let lastTwelveMonths = "Last 12 Months"
    public static let perDay = "Per Day"
    public static let noRecentActivity = "No Recent Activity"
    public static func inYear(_ label: String) -> String { "In \(label)" }
    public static func ofDays(_ days: Int) -> String { "Of \(days)" }
    /// "Through Oct 27": the streak's last active day, as GitHub dates it.
    public static func through(_ day: CivilDate) -> String { "Through \(Format.short(day))" }

    // Activity overview chart
    public static let codeReview = "Code Review"
    public static let pullRequests = "Pull Requests"
    public static let commits = "Commits"
    public static let issues = "Issues"

    // Widget numbers
    public static let pastYear = "Past Year"
    public static let dayStreak = "Day Streak"
    public static let noStreak = "No Streak"
    public static let longest = "Longest"
    public static let best = "Best"
    /// Under the number in the round Lock Screen widget.
    public static let sevenDays = "7 Days"
    /// "Days Through Nov 12", or "Day Through Nov 12" for a streak of one.
    public static func daysThrough(_ day: CivilDate, count: Int) -> String {
        "\(count == 1 ? "Day" : "Days") \(through(day))"
    }

    // Buttons and links
    public static let add = "Add"
    public static let cancel = "Cancel"
    public static let done = "Done"
    public static let tryAgain = "Try Again"
    public static let openSettings = "Open Settings"
    public static let openOnGitHub = "Open on GitHub"
    public static let saveAndTest = "Save and Test"
    public static let remove = "Remove"
    public static let createOne = "Create One"
    public static let sourceCode = "Source Code"
    public static let reportAnIssue = "Report an Issue"
    public static let privacy = "Privacy"

    // Titles
    public static let appName = "Tracker"
    public static let settings = "Settings"
    public static let addAPerson = "Add a Person"
    public static let favorites = "Favorites"
    public static let primary = "Primary"
    public static let gitHubToken = "GitHub Token (Optional)"
    public static let colorTheme = "Color Theme"
    public static let appearance = "Appearance"
    public static let about = "About"
    public static let version = "Version"
    public static let recentActivity = "Recent Activity"
    public static let tipJar = "Tip Jar"

    /// Every fixed label above, for the test that checks them.
    static let all: [String] = [
        total, bestDay, average, currentStreak, longestStreak, activeDays, lastSevenDays, bestMonth,
        lastTwelveMonths, perDay, noRecentActivity, inYear("2025"), ofDays(365),
        codeReview, pullRequests, commits, issues, pastYear, dayStreak, longest, best,
        sevenDays, noStreak, add, cancel, done, tryAgain, openSettings, openOnGitHub, saveAndTest, remove, createOne,
        sourceCode, reportAnIssue, privacy, appName, settings, addAPerson, favorites, primary,
        gitHubToken, colorTheme, appearance, about, version, recentActivity, tipJar,
    ]
}

/// The rule the labels follow: every word starts with a capital letter (or a digit or a sign),
/// except the short joining words inside a label ("Open on GitHub", "Add a Person").
public enum TitleCase {
    static let smallWords: Set<String> = ["a", "an", "and", "as", "at", "but", "by", "for", "in", "of", "on", "or", "the", "to", "with"]

    public static func isTitleCase(_ label: String) -> Bool {
        let words = label.split(separator: " ")
        guard !words.isEmpty else { return false }
        for (i, word) in words.enumerated() {
            guard let first = word.unicodeScalars.first(where: { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) }) else { continue }
            if CharacterSet.lowercaseLetters.contains(first) {
                // A small word may stay small, but never as the first or the last word.
                let inside = i > 0 && i < words.count - 1
                if !(inside && smallWords.contains(String(word))) { return false }
            }
        }
        return true
    }
}
