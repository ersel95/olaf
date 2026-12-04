#if canImport(UIKit)
import SwiftUI
import UIKit

/// Text prepared for `SelectableTextView`: attributed once (off the main thread for long text),
/// immutable afterwards — hence safe to hand across threads.
struct RenderedText: @unchecked Sendable {
    let attributed: NSAttributedString
    /// Width the longest line needs unwrapped; sizes the text container when wrapping is off.
    let unwrappedWidth: CGFloat
    /// Long lines were split with `Formatting.displayBreak`, which copying has to remove.
    let hasDisplayBreaks: Bool
}

enum TextViewerRenderer {
    /// Above this many UTF-16 units the text is shown uncolored: coloring cost and attribute runs
    /// grow with the length, and a body this long is searched or copied rather than read.
    static let highlightLimit = 50_000
    /// Longest run of characters laid out as one paragraph (see `Formatting.splitLongLines`).
    /// Measured on an iPhone 17 Pro Max simulator: one 100k-character line held ~205 MB under
    /// TextKit 2; split into runs of this length, ~25 MB.
    static let maxParagraphLength = 1_000
    /// Widest the text is laid out when lines aren't wrapped (~400 columns); longer lines wrap
    /// there. Each visible paragraph is drawn at full width, so this bounds memory the same way:
    /// unbounded, a screen of 1,000-character runs held ~100 MB.
    static let maxUnwrappedWidth: CGFloat = 4_000

    static func font(pointSize: CGFloat) -> UIFont {
        .monospacedSystemFont(ofSize: pointSize, weight: .regular)
    }

    static func render(_ document: TextViewerDocument, query: String, pointSize: CGFloat) -> RenderedText {
        let matching = document.text(matching: query)
        let text = Formatting.splitLongLines(matching, maxLength: maxParagraphLength)
        let font = font(pointSize: pointSize)
        let attributed = document.looksLikeJSON && text.utf16.count <= highlightLimit
            ? JSONHighlighter.attributed(text, font: font)
            : JSONHighlighter.plain(text, font: font)
        // Monospaced: the longest line in UTF-16 units times one advance. Wide characters (CJK,
        // emoji) make it an underestimate; such a line then wraps at the end instead of clipping.
        let advance = ("0" as NSString).size(withAttributes: [.font: font]).width
        return RenderedText(
            attributed: attributed,
            unwrappedWidth: min(maxUnwrappedWidth, (CGFloat(longestLineLength(text)) * advance).rounded(.up)),
            hasDisplayBreaks: text.utf16.count != matching.utf16.count
        )
    }

    private static func longestLineLength(_ text: String) -> Int {
        var longest = 0
        var current = 0
        for unit in text.utf16 {
            if unit == 0x0A || unit == 0x2029 {
                longest = max(longest, current)
                current = 0
            } else {
                current += 1
            }
        }
        return max(longest, current)
    }
}

/// Read-only, selectable text view. Unlike a SwiftUI `Text`, which lays out and draws its whole
/// content as one layer (a body of ~100k characters exceeds the render limit and shows nothing),
/// the text view lays out and draws only what is on screen: TextKit 2 on iOS 16+, TextKit 1 with
/// non-contiguous layout on iOS 15.
struct SelectableTextView: UIViewRepresentable {
    let text: RenderedText
    let wrapsLines: Bool

    /// Lines can be left unwrapped (scrolling horizontally) only under TextKit 2: TextKit 1 lays
    /// a wider container out but still draws within the view's width.
    static var supportsUnwrappedLines: Bool {
        if #available(iOS 16, *) { return true }
        return false
    }

    static let inset: CGFloat = 16

    func makeUIView(context: Context) -> OlafTextView {
        let view: OlafTextView
        if #available(iOS 16, *) {
            view = OlafTextView(usingTextLayoutManager: true)
            // ⌘F with a hardware keyboard and "Find Selection" in the edit menu: highlights every
            // occurrence in place, next to the toolbar search that filters lines.
            view.isFindInteractionEnabled = true
        } else {
            view = OlafTextView()
            view.layoutManager.allowsNonContiguousLayout = true
        }
        view.isEditable = false
        view.isSelectable = true
        view.dataDetectorTypes = []
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(
            top: Self.inset, left: Self.inset, bottom: Self.inset, right: Self.inset
        )
        view.textContainer.lineFragmentPadding = 0
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .onDrag
        return view
    }

    func updateUIView(_ view: OlafTextView, context: Context) {
        let textChanged = view.shown !== text.attributed
        let unwrappedWidth = wrapsLines || !Self.supportsUnwrappedLines ? nil : text.unwrappedWidth
        if view.unwrappedWidth != unwrappedWidth {
            view.unwrappedWidth = unwrappedWidth
        }
        if textChanged {
            view.shown = text.attributed
            view.stripsDisplayBreaks = text.hasDisplayBreaks
            view.attributedText = text.attributed
            view.setContentOffset(
                CGPoint(x: -view.adjustedContentInset.left, y: -view.adjustedContentInset.top),
                animated: false
            )
        }
    }
}

/// `UITextView` that can leave lines unwrapped and copies without display breaks.
final class OlafTextView: UITextView {
    /// The attributed string last handed in (`attributedText` returns a copy, not this instance).
    var shown: NSAttributedString?
    /// The text contains `Formatting.displayBreak`s, removed again on copy.
    var stripsDisplayBreaks = false

    /// Container width when lines are not wrapped; nil wraps at the view's width.
    var unwrappedWidth: CGFloat? {
        didSet {
            guard oldValue != unwrappedWidth else { return }
            if unwrappedWidth == nil {
                textContainer.widthTracksTextView = true
                textContainer.size = CGSize(
                    width: max(0, bounds.width - horizontalInsets),
                    height: .greatestFiniteMagnitude
                )
                contentSize.width = bounds.width
                contentOffset.x = -adjustedContentInset.left
            } else {
                textContainer.widthTracksTextView = false
            }
            setNeedsLayout()
        }
    }

    private var horizontalInsets: CGFloat { textContainerInset.left + textContainerInset.right }

    override func layoutSubviews() {
        super.layoutSubviews()
        // UITextView keeps its content as wide as itself; widen both the container and the
        // scrollable area to the longest line so it scrolls horizontally instead of wrapping.
        guard let unwrappedWidth else { return }
        let width = max(unwrappedWidth, bounds.width - horizontalInsets)
        if textContainer.size.width != width {
            textContainer.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        }
        if contentSize.width != width + horizontalInsets {
            contentSize.width = width + horizontalInsets
        }
    }

    override func copy(_ sender: Any?) {
        guard stripsDisplayBreaks,
              let range = selectedTextRange,
              let selected = text(in: range) else {
            return super.copy(sender)
        }
        UIPasteboard.general.string = selected.replacingOccurrences(
            of: String(Formatting.displayBreak), with: ""
        )
    }
}
#endif
