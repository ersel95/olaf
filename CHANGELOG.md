# Changelog

The format is inspired by [Keep a Changelog](https://keepachangelog.com/en/); versioning follows SemVer
(0.x — API not yet stable). For older versions, see the git tag history.

## [0.55.2] — 2026-12-04
`0.55.1` was tagged but never released: it did not compile with Xcode 16 ("ambiguous use of
'toolbar(content:)'" in the text viewer). `0.55.2` is the same change, building on Xcode 16 and 27.

### Fixed
- "View body" stayed blank for large bodies — and could crash low-memory devices — because the
  whole text was drawn as a single SwiftUI `Text`; a body of ~100k characters is past what one
  text layer can render. The viewer now draws through a read-only, selectable `UITextView` that
  lays out and draws only what is on screen (TextKit 2 on iOS 16+, TextKit 1 on iOS 15). A
  100,000-character body opens instantly and keeps the screen at ~25–30 MB on an iPhone 17 Pro Max
  simulator.
- Long text is prepared off the main thread, search re-filters it after typing pauses, and
  coloring stops above 50,000 characters (plain monospaced text from there). Small bodies look
  exactly as before.
- A compact JSON body cut by `maxBodyLength` no longer shows as one unreadable line: it is
  indented without being parsed, and a banner states where it was cut ("Cut at 100,000
  characters…") and that copy/share contain only that part.
- Lines longer than 1,000 characters are split into separate paragraphs for display only, so a
  single huge line can't hold hundreds of MB; copying removes the split again.

### Changed
- With line wrap off, lines are laid out up to ~4,000 pt (≈400 columns) wide and wrap beyond.
- On iOS 15 the line-wrap toggle is hidden and text always wraps: TextKit 1 can't draw unwrapped
  lines past the view's width.
- iOS 16+: ⌘F and "Find Selection" highlight matches in place, alongside the line-filter search.

## [0.55.0] — 2026-09-28
### Changed
- The minimum iOS version drops from **17 to 15**. Only the viewer used newer APIs; the engine and
  network capture already ran on iOS 15. The viewer now goes through small internal back-ports —
  `NavigationStack`, `LabeledContent`, value-based navigation and `ContentUnavailableView` are
  used natively where the OS has them and replaced by equivalents on older versions — so nothing
  changes on iOS 17+, and on iOS 16 only the empty-state screen differs. No public API changed.
- Known iOS 15 limitation: log rows there open their detail through a destination-based link, so
  an open detail can close by itself if its entry leaves the list (ring-buffer eviction, Clear).

## [0.54.0] — 2026-08-05
### Added
- Optional masking, for hosts that want capture in a live-like environment without the values.
  `OlafNetworkConfiguration.redactor` takes an `OlafRedactor` and is applied at capture time in
  `NetworkLogComposer` — the single point where a captured call becomes a stored record — so every
  body, header and URL passes through it and nothing is wired up per endpoint. The raw value never
  reaches the NDJSON session file.
- `OlafKeyRedactor`, a ready-made redactor matching by **field name** (case-insensitive,
  substring by default) across JSON bodies including nested objects and arrays, form bodies and
  query strings; `Authorization`/`Cookie`/`Set-Cookie`/`X-API-Key` are masked out of the box. A body
  it cannot parse — a truncated one, typically — is masked entirely rather than passed through,
  configurable via `unparsableBodyPolicy`.

The default is unchanged and stays that way: with no redactor configured, everything is stored raw.
The field names come from the host, so the package itself carries no domain vocabulary. Note that a
redactor is a **denylist** — an unrecognised field is stored raw — and therefore does not make
capture safe for production; the `#if !PROD` gate is still the only real guarantee.

## [0.53.0] — 2026-08-05
### Added
- A copy button in the headers list: expanding a header row now shows a copy icon next to the
  value, and tapping it puts that value on the clipboard with the usual "Copied" toast. Selecting
  a wrapped bearer token or `set-cookie` by hand was the fiddly part; text selection still works.

## [0.52.0] — 2026-08-04
### Changed
- Network rows now read as "where did this request go": the method badge moved under the status
  pill, freeing the whole row width for the path, and the path is shown **without its query** —
  truncated from the head when it still doesn't fit, so the tail of the endpoint always stays
  visible instead of being cut out of the middle. The full URL (query included) is unchanged in
  the detail view, in sharing and in the exporters.

## [0.51.0] — 2026-07-29
### Added
Mocking was a one-shot list: a mock could only be added or deleted, so trying "empty list, then
500, then back to real" meant rebuilding it three times. It is now a set of definitions you switch
between.

- **Variants**: an endpoint keeps every response saved for it under a name ("Success", "Empty",
  "500") and serves one of them — `OlafMockEndpoint` + `OlafMockVariant`, switched with
  `selectVariant(_:for:)`.
- **Reset to Original**: `resetEndpoint(id:)` / `resetAllToOriginal()` send an endpoint (or all of
  them) back to the real backend without deleting anything. In the editor, "Reset to captured
  response" restores the response a variant was created from after the body/status was edited.
- **Global override**: a template served to every captured request that has no endpoint entry of
  its own (`globalMockTemplateID`) — the "everything 500" / "offline" switch. Unlike endpoint mocks
  it respects `includedURLs`/`excludedURLs`, and an endpoint on Original is skipped by it, since a
  deliberate "leave this one alone" should not be undone by a blanket rule.
- **Templates**: URL-agnostic responses, seven built in (`401`, `404`, `500`, `Empty list`,
  `Offline`, `Timeout`, `Slow (3s)`) plus anything saved from the editor. Apply them to an endpoint
  as a variant or switch them on globally.
- **Scenarios**: name the whole setup — which variant every endpoint is on plus the global override
  — and apply it in one go; endpoints a scenario doesn't name go back to Original.
- Viewer: **⋯ → Mocks** is now the hub (global override, endpoints with their served variant,
  scenarios); an endpoint opens its variant list, and the editor gained a variant name, template
  apply/save and reset.
- 15 further unit tests (122 total) over layer precedence, endpoint reset, variant editing,
  scenarios and the unchanged one-shot API.

### Notes
- `addMock`/`removeMock`/`removeAllMocks`/`activeMocks`/`OlafMockResponse` are unchanged: a one-shot
  mock is stored as an endpoint holding a single active variant, so existing host code keeps working
  and those mocks show up in the viewer alongside the ones built there.
- Still in memory only, deliberately — mocks reset on app restart rather than leaving raw bodies on
  disk.

## [0.50.0] — 2026-07-22
### Changed
- **Network filter on by default**: the viewer now opens with the `network` category chip
  preselected — applied once, on the first non-empty load, and only when network entries
  actually exist (preselecting an unseen category would blank the list behind a chipless,
  invisible filter). A selection the user already made is never overridden.

## [0.49.0] — 2026-07-22
### Changed
- **Search keeps JSON blocks whole**: searching in the body/cURL text viewer used to show only
  the matching lines, so a hit on a key whose value is an object rendered as a meaningless
  `"key" : {` line. When the match opens an object/array, the entire block down to its matching
  close is now shown; disjoint results are separated with `⋯`, and search results keep JSON
  syntax highlighting.

## [0.48.0] — 2026-07-22
### Added
- **Logo-tap handoff** (`OlafUI.onLogoTap(_:)`): when the host registers a handler, the Olaf
  logo in the viewer's navigation bar becomes a button — tapping it closes the viewer and
  invokes the handler **after** the dismiss animation completes. Designed for hosts that
  install Olaf alongside another shake-activated diagnostics tool: shake opens Olaf first,
  and the logo hands off to the other tool safely. Pass `nil` to remove the handler.

## [0.47.0] — 2026-07-21
### Added
- **Decoding errors folded into the network row**: decode failures reported via
  `DecodingErrorReporter` now attach to their originating network request — a `DECODE` badge
  on the list row and a "Decoding Errors" section in the network detail view.

## [0.46.0] — 2026-07-21
### Fixed
- **Blank network rows**: entries logged into the `.network` category without capture metadata
  (e.g. a host error bridge writing message-only entries) rendered as empty network rows — gray
  `•••` pill, default "GET" badge, no URL, and the actual message hidden. `NetworkLogInfo` now
  requires the `url` metadata key (always written by the capture pipeline); everything else falls
  back to the standard message row, so host-logged entries stay readable.
- **Zero-warning build**: `HARExporter.timestampFormatter` marked `nonisolated(unsafe)`
  (`ISO8601DateFormatter` is documented as thread-safe) — silences the Swift 6 concurrency
  warning in the iOS build.

## [0.45.0] — 2026-07-21
### Changed
- **Collapsible header rows**: on the Request/Response Headers screens each row is now a
  disclosure — collapsed by default with a single-line value preview, expanded to the full
  selectable value.
- **Collapsible detail sections**: the titled sections of the network detail view (Summary,
  Error, Request, Response, Timing, Metrics) can be collapsed/expanded by tapping the section
  header. Summary starts collapsed; all other sections start expanded.

## [0.44.0] — 2026-07-20
### Changed
- **Full English localization**: all Turkish content — code comments, viewer UI strings, log
  message markers, README/CHANGELOG/INTEGRATION/AGENTS docs, DocC catalog, integration
  templates — translated to English for global use. Notable user-visible string changes:
  cancelled marker is now "→ cancelled", statistics status classes are "Error"/"Cancelled",
  decoding error messages are in English. `docs/bug-reporter-ozet.md` renamed to
  `docs/bug-reporter-summary.md`. No API, metadata key, or behavior changes.

## [0.43.0] — 2026-07-20
### Added
- **Convert to mock from the viewer**: "Convert to mock" in a network entry's detail view — the
  captured response opens in an editable editor (URL pattern, method restriction, status/body,
  delay, transport error selection), and once saved, the mock becomes active on-device without
  writing any code.
- **Mock list** (⋯ → Mocks): view active mocks, swipe to delete individually,
  "Remove all". `OlafMockResponse` is now `Identifiable`; `OlafNetwork.removeMock(id:)`.

## [0.42.0] — 2026-07-20
### Added
- **Response mocking**: `OlafNetwork.addMock(OlafMockResponse(...))` — matching requests get the
  defined response without hitting the network (status/header/body, `delaySeconds` for a slow
  network, `.failure(...)` for simulating transport errors). The first mock added wins; capture URL
  filters don't affect mocks. Entries are logged with a `[mock]` marker, and the detail view shows
  "Source: Mock".

## [0.41.0] — 2026-07-20
### Added
- **Pinning**: long-press an entry and "Pin" — pinned entries appear above the session list, in a
  separate section independent of filters (session-scoped; not persistent).
- **Multi-select sharing** (⋯ → Select): mark multiple entries in the session list and share them
  as a single `.log` file.

## [0.40.0] — 2026-07-20
### Added
- **Content-type filter** (filter screen → "Content type"): network responses can be filtered by
  JSON/XML/HTML/Image/Text/Other classes (only those types are listed when selected).
- **Image preview**: `image/*` response bodies are captured and previewed in the detail screen if
  under the `maxImageBodyBytes` limit (default 256 KB)
  (`OlafNetworkConfiguration.maxImageBodyBytes`, `0` = disabled).

## [0.39.0] — 2026-07-20
### Added
- **Decode error capture**: `OlafDecoding.decode(_:from:url:)` (a JSONDecoder wrapper that rethrows
  the original error as-is) and `Olaf.logDecodingError(_:url:data:typeName:)` — extracts the full
  path of the failing field (`user.accounts[0].iban`), logs it to the `.decoding` category together
  with the raw body; a "Decode Error" section appears in the detail screen.

## [0.38.0] — 2026-07-20
### Added
- **Postman Collection export** (⋯ → Share → "Postman Collection"): visible network
  requests are exported as a Collection v2.1 (deduplicated by method+URL); can be imported into
  Postman and re-run.

## [0.37.0] — 2026-07-20
### Added
- **Statistics screen** (⋯ → Statistics): for the visible network entries — error rate,
  average/median/p95 duration, total sizes, status class and method distribution (bar chart),
  the 5 slowest requests, and the hosts receiving the most requests.

## [0.36.0] — 2026-07-20
### Added
- **HAR export**: visible network entries can be shared as a HAR 1.2 document
  (opens directly in Charles/Proxyman/Chrome DevTools) — ⋯ → Share → "HAR (network)".
  Timing phases (dns/connect/ssl/wait/receive) are mapped to HAR timings.

## [0.35.0] — 2026-07-20
### Added
- **History pagination**: `Olaf.loadPersistedPage(before:minimumEntries:)` — history is no longer
  loaded all at once, but page by page from newest to oldest with a file-bounded cursor. Infinite
  scroll + "Load older" row in the viewer; an info note that search/filters apply to loaded entries.
  No duplicate entries occur across pages even if rotation happens in between.
- **Dismiss with Esc**: pressing Esc on a hardware keyboard (Mac keyboard in the simulator) closes
  the viewer; when an external tool opened via `presentExternal` is showing, Esc first dismisses
  the tool and returns to the viewer.

## [0.34.0] — 2026-07-20
### Added
- `PrivacyInfo.xcprivacy` — SDK privacy manifest (no data collection, no tracking; only a
  file-timestamp read declaration `C617.1` for rotation).
- DocC catalog (`Olaf.docc`) — API documentation landing page + topic groups.
- `CHANGELOG.md` (this file) and a CI badge on the README.

## [0.33.0] — 2026-07-20
### Added
- **OSLogStore importer**: `Olaf.importOSLogEntries(since:category:excludingSubsystems:)` —
  imports this process's OSLog entries (including `os_log` output from other SDKs) into Olaf;
  "Import OSLog (1 hour)" in the viewer menu. Added `LogCategory.oslog`.
- **swift-log backend template**: `Integration/OlafLogHandler.swift` —
  with `LoggingSystem.bootstrap`, all `Logging.Logger` calls flow into Olaf
  (not a package dependency, per the zero-dependency rule — a template copied into the host).

## [0.32.0] — 2026-07-20
### Added
- `Olaf.minimumLevel` — the collection threshold can be changed at runtime; a "Collection
  threshold" setting in the filter screen.
- NDJSON export: `Olaf.exportNDJSONFileURL(entries:)` + "Share (NDJSON)" in the viewer.
### Changed
- Derived viewer values (`filteredEntries`/`sessionGroups`/`availableCategories`) are now
  memoized: computed once when inputs change rather than on every render (prevents stutter with
  a large History).

## [0.31.0] — 2026-07-20
### Added
- **Active requests bar**: in-flight requests appear live at the top of the viewer with their
  elapsed time (`OlafNetwork.pendingRequests`); hung requests are noticed instantly.
- **Timing breakdown**: from `URLSessionTaskMetrics` — DNS / TCP / TLS / TTFB, protocol
  (h2/h3), and connection reuse — a "Timing" section in the detail screen.
- README/INTEGRATION: documented the known limitations of URLProtocol-based capture.

## [0.30.0] — 2026-07-20
### Changed
- **Shared proxy session** (`OlafProxySession`): a single session instead of an ephemeral
  per-request session — connection pooling/TLS reuse; the shared `HTTPCookieStorage` is
  preserved (cookie-based sessions aren't broken by capture).
- Canceled requests (`NSURLErrorCancelled`) are logged as `.info` ("→ canceled"), not `.error`.
- Swift 6 concurrency warnings eliminated (delegate conformance moved to the manager class).
### Added
- GitHub Actions CI (macOS test + iOS build) and network layer tests.

## [0.29.0] — 2026-07-20
### Removed (BREAKING)
- The bug-reporter/upload mechanism (`OlafUpload` target, BugReport UI flow,
  `ScreenshotDetector`, `LogCategory.screenshot`) — to be developed in a separate project;
  see summary: `docs/bug-reporter-summary.md`.
### Changed (BREAKING)
- Single SPM product/target: `OlafCore` + `OlafUI` + `OlafNetwork` → `Olaf`
  (the host adds a single product, a single `import Olaf`).
