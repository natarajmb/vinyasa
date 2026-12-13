import Foundation

/// Errors thrown when compiling a user-supplied `/regex/` pattern.
nonisolated public enum PatternSyntaxError: Error, LocalizedError, Equatable, Sendable {
    case emptyPattern
    case invalidRegularExpression(pattern: String, reason: String)

    public var errorDescription: String? {
        switch self {
        case .emptyPattern:
            "Pattern must not be empty."
        case .invalidRegularExpression(let pattern, let reason):
            "Invalid regular expression '\(pattern)': \(reason)"
        }
    }
}

/// A single compiled Vinyasa filename or folder pattern.
///
/// Supports two syntaxes matching the Vinyasa manual:
/// - **Wildcards**: `*` matches one or more characters, `?` matches exactly one character,
///   all other characters match literally, case-insensitively.
/// - **Regular expressions**: Patterns enclosed in leading and trailing `/` (e.g., `/panorama\d+/`)
///   are compiled as anchored, case-insensitive regular expressions. Trailing characters after the
///   closing `/` are not treated as regex flags and fall back to wildcard syntax.
nonisolated public struct CompiledPattern: Sendable {
    public let rawPattern: String
    public let isRegularExpression: Bool
    private let regex: NSRegularExpression

    public init(pattern: String) throws {
        guard !pattern.isEmpty else {
            throw PatternSyntaxError.emptyPattern
        }

        self.rawPattern = pattern

        if pattern.count >= 2, pattern.hasPrefix("/"), pattern.hasSuffix("/") {
            let body = String(pattern.dropFirst().dropLast())
            let anchored = "\\A(?:\(body))\\z"
            do {
                self.regex = try NSRegularExpression(
                    pattern: anchored,
                    options: [.caseInsensitive]
                )
                self.isRegularExpression = true
            } catch {
                throw PatternSyntaxError.invalidRegularExpression(
                    pattern: pattern,
                    reason: error.localizedDescription
                )
            }
        } else {
            let wildcardRegex = "\\A\(Self.wildcardToRegexSource(pattern))\\z"
            do {
                self.regex = try NSRegularExpression(
                    pattern: wildcardRegex,
                    options: [.caseInsensitive, .dotMatchesLineSeparators]
                )
                self.isRegularExpression = false
            } catch {
                throw PatternSyntaxError.invalidRegularExpression(
                    pattern: pattern,
                    reason: error.localizedDescription
                )
            }
        }
    }

    /// Evaluates the pattern against a filename or folder name (without parent path).
    public func matches(_ name: String) -> Bool {
        let range = NSRange(name.startIndex..<name.endIndex, in: name)
        return regex.firstMatch(in: name, options: [], range: range) != nil
    }

    /// Translates Vinyasa wildcard syntax (`*` -> `.+`, `?` -> `.`) into a regex string.
    private static func wildcardToRegexSource(_ wildcard: String) -> String {
        var result = ""
        result.reserveCapacity(wildcard.count * 2)

        for character in wildcard {
            switch character {
            case "*":
                result.append(".+")
            case "?":
                result.append(".")
            default:
                result.append(NSRegularExpression.escapedPattern(for: String(character)))
            }
        }

        return result
    }
}

/// A compiled collection of patterns with non-fatal tracking of any invalid patterns.
nonisolated public struct PatternSet: Sendable {
    public struct InvalidPattern: Hashable, Sendable {
        public let rawPattern: String
        public let reason: String

        public init(rawPattern: String, reason: String) {
            self.rawPattern = rawPattern
            self.reason = reason
        }
    }

    public let compiledPatterns: [CompiledPattern]
    public let invalidPatterns: [InvalidPattern]

    public var isEmpty: Bool {
        compiledPatterns.isEmpty
    }

    public init(patterns: [String]) {
        var compiled: [CompiledPattern] = []
        var invalid: [InvalidPattern] = []

        for raw in patterns where !raw.isEmpty {
            do {
                compiled.append(try CompiledPattern(pattern: raw))
            } catch {
                invalid.append(InvalidPattern(rawPattern: raw, reason: error.localizedDescription))
            }
        }

        self.compiledPatterns = compiled
        self.invalidPatterns = invalid
    }

    /// Returns `true` if `name` matches at least one compiled pattern in the set.
    public func matchesAny(_ name: String) -> Bool {
        compiledPatterns.contains { $0.matches(name) }
    }
}
