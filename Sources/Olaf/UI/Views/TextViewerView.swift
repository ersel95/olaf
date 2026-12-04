#if canImport(UIKit)
import SwiftUI
import UIKit

/// Full-screen, selectable + searchable + shareable text viewer (body / cURL).
/// Pretty-printed if JSON. Search: matching lines are filtered.
///
/// Sized for bodies of any length: the text is drawn by a `UITextView` (see
/// `SelectableTextView`), long text is prepared off the main thread, and coloring stops above
/// `TextViewerRenderer.highlightLimit`.
struct TextViewerView: View {
    let title: String

    @StateObject private var model: TextViewerModel
    @State private var query = ""
    @State private var didCopy = false
    /// Default: wrap lines (fits the screen). When off, raw (horizontally scrollable) display —
    /// iOS 16+ only, see `SelectableTextView.supportsUnwrappedLines`.
    @State private var wrapLines = true

    init(title: String, rawText: String) {
        self.title = title
        // The autoclosure runs once, when the screen is shown — not each time a parent builds
        // the `NavigationLink` holding this view.
        _model = StateObject(wrappedValue: TextViewerModel(rawText: rawText))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let length = model.document?.truncatedLength {
                truncationBanner(length)
            }
            if let rendered = model.rendered {
                SelectableTextView(text: rendered, wrapsLines: wrapLines)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Search")
        .task(id: query) { await model.show(query: query) }
        .toolbar {
            // One group rather than an `if` around a `ToolbarItem`: Xcode 16's toolbar builder
            // can't resolve a conditional item ("ambiguous use of 'toolbar(content:)'").
            ToolbarItemGroup(placement: .topBarTrailing) {
                if SelectableTextView.supportsUnwrappedLines {
                    Button { wrapLines.toggle() } label: {
                        Image(systemName: wrapLines ? "text.alignleft" : "arrow.left.and.right")
                    }
                    .accessibilityLabel(wrapLines ? "Turn off line wrap" : "Wrap lines")
                }
                Button { olafCopy(model.fullText, showing: $didCopy) } label: {
                    Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                }
                .accessibilityLabel("Copy")
                Button { presentShareSheet([model.fullText]) } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share")
            }
        }
        .copyToast($didCopy)
    }

    private func truncationBanner(_ length: Int) -> some View {
        Label {
            Text("Cut at \(length.formatted()) characters by maxBodyLength — copy and share contain only this part.")
        } icon: {
            Image(systemName: "scissors")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(Color(uiColor: .secondarySystemBackground))
    }
}

/// Prepares the viewer's text: derives the display text once, then filters + attributes it
/// for each search. Small text is handled synchronously so it appears with the screen; long text
/// off the main thread, with typing debounced.
@MainActor
final class TextViewerModel: ObservableObject {
    /// Up to this many UTF-16 units the work takes a few milliseconds and stays on the main thread.
    static let synchronousLimit = 20_000

    private let rawText: String
    private let pointSize: CGFloat
    @Published private(set) var document: TextViewerDocument?
    @Published private(set) var rendered: RenderedText?
    private var renderedQuery: String?

    init(rawText: String) {
        self.rawText = rawText
        pointSize = UIFont.preferredFont(forTextStyle: .callout).pointSize
        if rawText.utf16.count <= Self.synchronousLimit {
            let document = TextViewerDocument(raw: rawText)
            self.document = document
            rendered = TextViewerRenderer.render(document, query: "", pointSize: pointSize)
            renderedQuery = ""
        }
    }

    /// Copied and shared: the whole display text, regardless of the search.
    var fullText: String { document?.display ?? rawText }

    func show(query rawQuery: String) async {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard query != renderedQuery else { return }

        if let document, document.display.utf16.count <= Self.synchronousLimit {
            rendered = TextViewerRenderer.render(document, query: query, pointSize: pointSize)
            renderedQuery = query
            return
        }

        if rendered != nil {
            // Long text: wait for typing to pause before filtering and re-attributing it all.
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
        }
        let rawText = rawText, existing = document, pointSize = pointSize
        let (document, rendered) = await Task.detached(priority: .userInitiated) {
            let document = existing ?? TextViewerDocument(raw: rawText)
            return (document, TextViewerRenderer.render(document, query: query, pointSize: pointSize))
        }.value
        // The document doesn't depend on the query: keep it even when a newer query superseded
        // this one while it was being prepared — only the rendering is stale then.
        if self.document == nil { self.document = document }
        guard !Task.isCancelled else { return }
        self.rendered = rendered
        renderedQuery = query
    }
}
#endif
