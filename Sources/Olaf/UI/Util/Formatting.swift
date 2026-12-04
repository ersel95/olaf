import Foundation

/// Display helpers: JSON pretty-printing and byte-size formatting.
enum Formatting {

    /// Returns the text indented if it is valid JSON; otherwise returns it unchanged.
    static func prettyJSON(_ text: String) -> String {
        prettyJSONIfValid(text) ?? text
    }

    /// The text indented if it is valid JSON, nil otherwise — one parse instead of `isJSON` + `prettyJSON`.
    static func prettyJSONIfValid(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(
                withJSONObject: object,
                options: [.prettyPrinted, .withoutEscapingSlashes, .sortedKeys]
              ) else {
            return nil
        }
        return String(data: pretty, encoding: .utf8)
    }

    /// Indents JSON without parsing it, for text `JSONSerialization` rejects — typically a compact
    /// body cut off by `maxBodyLength`. One pass over the bytes, tracking string literals, mirroring
    /// the `.prettyPrinted` layout (two-space indent, `"key" : value`), so a cut compact body reads
    /// like an intact one. Whitespace outside strings is normalized; everything else is kept as is,
    /// including an unterminated string or the `…` capture appends.
    static func indentJSONLeniently(_ text: String) -> String {
        // UTF-8 continuation and lead bytes are all >= 0x80, so scanning for ASCII structure
        // characters byte by byte never splits a multi-byte character.
        let bytes = Array(text.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count + bytes.count / 2)

        let quote = UInt8(ascii: "\""), backslash = UInt8(ascii: "\\")
        let openBrace = UInt8(ascii: "{"), closeBrace = UInt8(ascii: "}")
        let openBracket = UInt8(ascii: "["), closeBracket = UInt8(ascii: "]")
        let comma = UInt8(ascii: ","), colon = UInt8(ascii: ":")
        let space = UInt8(ascii: " "), newline = UInt8(ascii: "\n")

        func isWhitespace(_ b: UInt8) -> Bool {
            b == space || b == newline || b == UInt8(ascii: "\t") || b == UInt8(ascii: "\r")
        }

        var depth = 0
        var inString = false
        var escaped = false

        func breakLine() {
            out.append(newline)
            out.append(contentsOf: repeatElement(space, count: depth * 2))
        }

        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if inString {
                out.append(b)
                if escaped {
                    escaped = false
                } else if b == backslash {
                    escaped = true
                } else if b == quote {
                    inString = false
                }
                i += 1
                continue
            }

            switch b {
            case quote:
                inString = true
                out.append(b)
            case openBrace, openBracket:
                // An empty container stays on one line: `{}` / `[]`.
                let close = b == openBrace ? closeBrace : closeBracket
                var j = i + 1
                while j < bytes.count, isWhitespace(bytes[j]) { j += 1 }
                if j < bytes.count, bytes[j] == close {
                    out.append(b)
                    out.append(close)
                    i = j
                } else {
                    out.append(b)
                    depth += 1
                    breakLine()
                }
            case closeBrace, closeBracket:
                depth = max(0, depth - 1)
                breakLine()
                out.append(b)
            case comma:
                out.append(b)
                breakLine()
            case colon:
                out.append(contentsOf: [space, colon, space])
            case _ where isWhitespace(b):
                break
            default:
                out.append(b)
            }
            i += 1
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Is the content JSON? (monospace + pretty are applied in the detail view.)
    static func isJSON(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }

    /// Does it LOOK LIKE JSON? (truncation may have broken otherwise-valid JSON; for
    /// highlighting purposes, checking that it starts with `{`/`[` is enough — no strict parse.)
    static func looksLikeJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("{") || trimmed.hasPrefix("[")
    }

    /// Inserted by `splitLongLines` and removed again when text is copied: U+2029 PARAGRAPH
    /// SEPARATOR, which ends a paragraph for the text system without being a `\n` of the text.
    static let displayBreak: Character = "\u{2029}"

    /// Breaks every line longer than `maxLength` characters into runs of `maxLength`, separated by
    /// `displayBreak`. For display only: the text system lays out and draws a whole paragraph at
    /// once, so a single 100k-character line costs hundreds of MB, while short paragraphs are laid
    /// out and drawn only as they scroll into view.
    static func splitLongLines(_ text: String, maxLength: Int) -> String {
        guard maxLength > 0, text.utf16.count > maxLength else { return text }
        var out = ""
        out.reserveCapacity(text.utf16.count + text.utf16.count / maxLength + 1)
        var run = 0
        for character in text {
            if character.isNewline {
                run = 0
            } else {
                if run == maxLength {
                    out.append(displayBreak)
                    run = 0
                }
                run += 1
            }
            out.append(character)
        }
        return out
    }

    static func byteCount(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .binary)
    }

    /// Line-based search filter that keeps JSON blocks whole: when a matching line opens an
    /// object/array continuing on later lines (e.g. `"key" : {`), the entire block down to its
    /// matching close is included — a lone `"key" : {` line is meaningless to the reader.
    /// Disjoint blocks are separated with `⋯`. Returns nil when nothing matches.
    static func searchKeepingJSONBlocks(_ text: String, query: String) -> String? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        var depthAtStart = [Int](repeating: 0, count: lines.count)
        var depthAtEnd = [Int](repeating: 0, count: lines.count)
        var depth = 0
        for (i, line) in lines.enumerated() {
            depthAtStart[i] = depth
            depth += bracketDelta(line)
            depthAtEnd[i] = depth
        }

        var included = [Bool](repeating: false, count: lines.count)
        var anyMatch = false
        for i in lines.indices where lines[i].range(of: query, options: .caseInsensitive) != nil {
            anyMatch = true
            included[i] = true
            // The match opens a block that doesn't close on the same line → include it whole.
            guard depthAtEnd[i] > depthAtStart[i] else { continue }
            var j = i + 1
            while j < lines.count {
                included[j] = true
                if depthAtEnd[j] <= depthAtStart[i] { break }
                j += 1
            }
        }
        guard anyMatch else { return nil }

        var out: [String] = []
        var lastIncluded = -1
        for i in lines.indices where included[i] {
            if lastIncluded >= 0, i > lastIncluded + 1 { out.append("⋯") }
            out.append(String(lines[i]))
            lastIncluded = i
        }
        return out.joined(separator: "\n")
    }

    /// Net `{`/`[` minus `}`/`]` on the line, ignoring brackets inside string literals.
    private static func bracketDelta(_ line: Substring) -> Int {
        var delta = 0
        var inString = false
        var escaped = false
        for ch in line {
            if escaped { escaped = false; continue }
            switch ch {
            case "\\" where inString: escaped = true
            case "\"": inString.toggle()
            case "{", "[": if !inString { delta += 1 }
            case "}", "]": if !inString { delta -= 1 }
            default: break
            }
        }
        return delta
    }
}
