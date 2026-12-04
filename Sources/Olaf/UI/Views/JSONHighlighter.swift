#if canImport(UIKit)
import UIKit

/// Highlights JSON text via regex into an `NSAttributedString` (key/string/number/literal).
/// Does not strict-parse → also highlights JSON broken by truncation. Pure Foundation/UIKit
/// value work, so it runs off the main thread.
enum JSONHighlighter {

    /// Patterns are static literals → regexes are compiled once (no recompilation on every
    /// detail render). `NSRegularExpression` is thread-safe. `try!` is safe: compile-time constants.
    private enum Regexes {
        static let string = try! NSRegularExpression(pattern: #""(?:\\.|[^"\\])*""#)
        static let key = try! NSRegularExpression(pattern: #""(?:\\.|[^"\\])*"(?=\s*:)"#)
        static let number = try! NSRegularExpression(pattern: #"(?<![\w"])-?\d+(?:\.\d+)?(?![\w"])"#)
        static let literal = try! NSRegularExpression(pattern: #"\b(?:true|false|null)\b"#)
    }

    static func attributed(_ text: String, font: UIFont) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text, attributes: plainAttributes(font: font))
        // NSRegularExpression ranges are UTF-16 based, as are NSAttributedString's → used as is.
        let full = NSRange(location: 0, length: result.length)

        result.beginEditing()
        // Order matters: color all strings first, then keys (overwrites over the string color).
        colorize(Regexes.string, .systemGreen, in: result, source: text, range: full)   // string values
        colorize(Regexes.key, .systemPurple, in: result, source: text, range: full)     // keys
        colorize(Regexes.number, .systemTeal, in: result, source: text, range: full)    // numbers
        colorize(Regexes.literal, .systemOrange, in: result, source: text, range: full) // literals
        result.endEditing()

        return result
    }

    /// Uncolored text with the same font, for non-JSON text and text too long to color.
    static func plain(_ text: String, font: UIFont) -> NSAttributedString {
        NSAttributedString(string: text, attributes: plainAttributes(font: font))
    }

    private static func plainAttributes(font: UIFont) -> [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: UIColor.label]
    }

    private static func colorize(
        _ regex: NSRegularExpression,
        _ color: UIColor,
        in attr: NSMutableAttributedString,
        source: String,
        range: NSRange
    ) {
        regex.enumerateMatches(in: source, range: range) { match, _, _ in
            guard let match else { return }
            attr.addAttribute(.foregroundColor, value: color, range: match.range)
        }
    }
}
#endif
