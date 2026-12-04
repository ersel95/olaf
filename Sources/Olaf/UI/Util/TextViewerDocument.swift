import Foundation

/// What the text viewer shows for a body or cURL command, derived once from the stored text.
/// UIKit-free (and `Sendable`) so it can be built off the main thread and tested on macOS.
struct TextViewerDocument: Sendable, Equatable {
    /// Shown, copied and shared: valid JSON pretty-printed, a single-line JSON that no longer
    /// parses indented leniently, anything else unchanged.
    let display: String
    /// `display` looks like JSON: colored, and searched block-wise.
    let looksLikeJSON: Bool
    /// The character count capture cut the text to, when it was cut.
    let truncatedLength: Int?

    init(raw: String) {
        let pretty = Formatting.prettyJSONIfValid(raw)
        // Capture cuts a body at `maxBodyLength` characters and appends `…`; text that still
        // parses as JSON was not cut, whatever it ends with.
        truncatedLength = pretty == nil && raw.hasSuffix("…") ? raw.count - 1 : nil
        if let pretty {
            display = pretty
        } else if Formatting.looksLikeJSON(raw), !Self.isMultiLine(raw) {
            // Pretty-printing happens at capture time, so a body that is still a single line here
            // was compact JSON that doesn't parse — cut by `maxBodyLength`, or captured elsewhere.
            display = Formatting.indentJSONLeniently(raw)
        } else {
            display = raw
        }
        looksLikeJSON = Formatting.looksLikeJSON(display)
    }

    /// Search: matching lines only (whole blocks for JSON); `(no matches)` when nothing matches.
    func text(matching query: String) -> String {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return display }
        if looksLikeJSON {
            return Formatting.searchKeepingJSONBlocks(display, query: q) ?? "(no matches)"
        }
        let lines = display
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { $0.range(of: q, options: .caseInsensitive) != nil }
        return lines.isEmpty ? "(no matches)" : lines.joined(separator: "\n")
    }

    private static func isMultiLine(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).contains("\n")
    }
}
