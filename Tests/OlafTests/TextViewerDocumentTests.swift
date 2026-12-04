import XCTest
@testable import Olaf

final class TextViewerDocumentTests: XCTestCase {

    // MARK: - Lenient indentation

    func testLenientIndentMatchesPrettyPrintingForValidJSON() {
        let compact = #"{"a":1,"b":[1,2,{"c":"x"}],"d":{"e":true,"f":null}}"#
        XCTAssertEqual(Formatting.indentJSONLeniently(compact), Formatting.prettyJSON(compact))
    }

    func testLenientIndentHandlesCutJSON() {
        let cut = #"{"greeting":"Hello","items":[{"id":1,"name":"Fir"# + "…"
        let indented = Formatting.indentJSONLeniently(cut)
        XCTAssertEqual(indented, """
        {
          "greeting" : "Hello",
          "items" : [
            {
              "id" : 1,
              "name" : "Fir…
        """)
    }

    func testLenientIndentLeavesStringContentAlone() {
        let text = #"{"k":"a, {b}: [c] \"q\" d","n":"ç,ğ:ü"}"#
        let indented = Formatting.indentJSONLeniently(text)
        XCTAssertTrue(indented.contains(#""a, {b}: [c] \"q\" d""#))
        XCTAssertTrue(indented.contains(#""ç,ğ:ü""#))
        XCTAssertEqual(indented.split(separator: "\n").count, 4)
    }

    func testLenientIndentKeepsEmptyContainersOnOneLine() {
        XCTAssertEqual(Formatting.indentJSONLeniently(#"{"a":{},"b":[ ]}"#), """
        {
          "a" : {},
          "b" : []
        }
        """)
    }

    func testLenientIndentSurvivesUnbalancedClosers() {
        XCTAssertEqual(Formatting.indentJSONLeniently("]}"), "\n]\n}")
    }

    // MARK: - Display text

    func testValidJSONIsPrettyPrinted() {
        let doc = TextViewerDocument(raw: #"{"b":2,"a":1}"#)
        XCTAssertEqual(doc.display, Formatting.prettyJSON(#"{"b":2,"a":1}"#))
        XCTAssertTrue(doc.looksLikeJSON)
        XCTAssertNil(doc.truncatedLength)
    }

    func testCutSingleLineJSONIsIndentedAndReportedAsCut() {
        let raw = #"{"key":"value","other":"val"# + "…"
        let doc = TextViewerDocument(raw: raw)
        XCTAssertTrue(doc.display.hasPrefix("{\n  \"key\" : \"value\",\n  \"other\" : "))
        XCTAssertTrue(doc.looksLikeJSON)
        XCTAssertEqual(doc.truncatedLength, raw.count - 1)
    }

    func testCutPrettyJSONIsLeftAsCaptured() {
        // Capture pretty-prints before cutting: already readable, must not be re-laid out.
        let raw = "{\n  \"a\" : [\n    1,\n    2" + "…"
        let doc = TextViewerDocument(raw: raw)
        XCTAssertEqual(doc.display, raw)
        XCTAssertEqual(doc.truncatedLength, raw.count - 1)
    }

    func testPlainTextIsUnchanged() {
        let doc = TextViewerDocument(raw: "curl -X GET 'https://example.com'")
        XCTAssertEqual(doc.display, "curl -X GET 'https://example.com'")
        XCTAssertFalse(doc.looksLikeJSON)
        XCTAssertNil(doc.truncatedLength)
    }

    func testCutPlainTextIsReportedAsCut() {
        XCTAssertEqual(TextViewerDocument(raw: "abcdef…").truncatedLength, 6)
    }

    func testLargeCutSingleLineJSONBecomesManyShortLines() {
        let entries = (0..<20_000).map { #""key.\#($0)":"Translated text \#($0)""# }
        let compact = "{" + entries.joined(separator: ",") + "}"
        let raw = String(compact.prefix(100_000)) + "…"

        let doc = TextViewerDocument(raw: raw)

        XCTAssertEqual(doc.truncatedLength, 100_000)
        let lines = doc.display.split(separator: "\n")
        XCTAssertGreaterThan(lines.count, 2_000)
        XCTAssertLessThan(lines.map(\.count).max() ?? 0, 80)
    }

    // MARK: - Display breaks

    func testShortLinesAreNotSplit() {
        let text = "abc\ndef"
        XCTAssertEqual(Formatting.splitLongLines(text, maxLength: 3), text)
    }

    func testLongLinesAreSplitIntoRunsOfMaxLength() {
        let split = Formatting.splitLongLines("abcdefg\nhi", maxLength: 3)
        let br = String(Formatting.displayBreak)
        XCTAssertEqual(split, "abc" + br + "def" + br + "g\nhi")
        XCTAssertEqual(split.replacingOccurrences(of: br, with: ""), "abcdefg\nhi")
    }

    func testSplittingNeverBreaksACharacter() {
        let text = String(repeating: "👩‍👩‍👧é", count: 10)
        let split = Formatting.splitLongLines(text, maxLength: 4)
        XCTAssertEqual(split.replacingOccurrences(of: String(Formatting.displayBreak), with: ""), text)
        XCTAssertEqual(split.split(separator: Formatting.displayBreak).map(\.count), [4, 4, 4, 4, 4])
    }

    // MARK: - Search

    func testSearchFiltersJSONBlockWise() {
        let doc = TextViewerDocument(raw: #"{"owner":{"name":"Jane"},"status":"active"}"#)
        let result = doc.text(matching: "owner")
        XCTAssertTrue(result.contains("\"name\""))
        XCTAssertFalse(result.contains("\"status\""))
    }

    func testSearchFiltersPlainTextLineWise() {
        let doc = TextViewerDocument(raw: "alpha\nbeta\ngamma")
        XCTAssertEqual(doc.text(matching: "  BET "), "beta")
        XCTAssertEqual(doc.text(matching: ""), "alpha\nbeta\ngamma")
        XCTAssertEqual(doc.text(matching: "zeta"), "(no matches)")
    }
}
