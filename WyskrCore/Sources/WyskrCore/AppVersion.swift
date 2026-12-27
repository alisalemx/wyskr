import Foundation

/// A version of Wyskr, like 0.2.1.
public struct AppVersion: Hashable, Comparable, CustomStringConvertible, Sendable {
    let numbers: [Int]

    /// Takes "0.2.1" and a release's tag, "v0.2.1". Nothing for anything else, because what GitHub says ends up on screen and in a link.
    init?(_ text: String) {
        guard let match = text.wholeMatch(of: /v?([0-9]{1,6})\.([0-9]{1,6})\.([0-9]{1,6})/) else { return nil }
        numbers = [match.1, match.2, match.3].compactMap { Int($0) }
    }

    public var description: String { numbers.map(String.init).joined(separator: ".") }

    /// Where the person can read what's new and download it.
    public var page: URL { URL(string: "https://github.com/alisalemx/wyskr/releases/tag/v\(self)")! }

    public static func < (one: AppVersion, other: AppVersion) -> Bool {
        one.numbers.lexicographicallyPrecedes(other.numbers)
    }
}
