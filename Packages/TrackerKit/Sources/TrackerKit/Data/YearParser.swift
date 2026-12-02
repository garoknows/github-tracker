import Foundation

/// Reads the years GitHub offers in a profile's contribution year list
/// (`<a id="year-link-2025" class="js-year-link …">`), found in the contributions fragment.
public enum YearParser {
    /// Newest first, without repeats. Empty when the page has no year list.
    /// Years before 2008 (GitHub's first) or with more than four digits are ignored.
    public static func years(in html: String) -> [Int] {
        let found = yearLinkRegex.matches(in: html, range: NSRange(html.startIndex..., in: html))
            .compactMap { html.substring($0.range(at: 1)).flatMap(Int.init) }
            .filter { $0 >= 2008 }
        return Array(Set(found)).sorted(by: >)
    }

    private static var yearLinkRegex: NSRegularExpression {
        try! NSRegularExpression(pattern: "\\bid=\"year-link-(\\d{4})\"")
    }
}
