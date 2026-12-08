# ClearCapture acceptance and comparison

This is the historical acceptance snapshot retained from the earlier implementation. Use [critical-journey-review.md](critical-journey-review.md) for the 2026-10-27 source review, current test counts and subsequent fixes. The native observations and package identities below do not establish acceptance of the later source.

The portable implementation passes the isolated Linux container checks recorded below. An Apple Silicon development app/DMG also exists from an earlier macOS build. **Full native UI acceptance and Apple distribution acceptance remain incomplete.** Testing switched to containers at the owner's instruction; no personal Mac testing is authorized for the remaining work.

This review follows base source `4a59e25bbae5519e80b731e99c3ccc59b23e4b1e` plus the annotation, responder, feedback, import, accessibility and verification fixes in this change. Exact tested inputs are bound by SHA-256 in the delivered container receipt. Native and container evidence have separate scopes and timestamps.

## Executed checks

| Check | Result | What it establishes |
|---|---|---|
| Swift 6.0.3 debug core suite | 36/36 pass | Portable model, history, storage and regression behavior |
| Swift 6.0.3 release core suite | 36/36 pass | The same 36 unique cases with optimization; 72 executions across both configurations |
| Python `tests/` regressions | 21/21 pass | Packaging contracts, failure handling and research-report validation |
| Retained public Drive schema | 10/10 pass, offline | Schema compatibility only; no account login, upload or remote read-back |
| Native Swift syntax parser | Pass | Syntax only; no AppKit/SwiftUI SDK type-check |
| Input SHA-256 before/after | Unchanged | The tested source was retained |
| Retained development ZIP/DMG | Static checks pass | Known bytes, ZIP integrity, owned app identity and Mach-O metadata |

Reproduce the container checks with `python3 script/verify_container.py --output-dir outputs/container-acceptance`. Swift and Python images are pinned by digest. Test containers have no network, a read-only root/source, no capabilities, no new privileges and disposable build storage. The host Docker daemon can download the pinned images before tests. Required suites fail on zero or unexpected case counts. Each run retains logs and a receipt; infrastructure exceptions replace the current receipt with a failure instead of leaving a stale pass.

The first container attempt passed both Swift configurations but failed two packaging tests because Git was absent in the minimal Python image. The fix records `sourceCommit: null`, `sourceDirty: true` and `sourceStatus: git-unavailable`, then continues actual artifact verification. A regression verifies that a missing DMG still fails and preserves the prior manifest. Independent fault injection also verified fresh failure receipts, cleanup failures, bounded image inspection, exact suite counts, source-change detection and preservation of previous logs.

## Fixed behavior

- Geometry tools no longer inherit an oversized hidden Text label, and legacy hidden shape labels no longer pollute text search.
- Empty or oversized Text input has visible guidance; new whitespace-only text annotations cannot commit, while legacy records remain readable.
- The canvas supplies native Undo/Redo responder actions using the existing history. Standard Edit commands remain available for text fields. Direct selector/session behavior was checked earlier; actual SwiftUI focus/key dispatch is still unaccepted.
- Failed capture/import/copy/export now report terminal status. Failed export clears its stale drag/reveal reference while preserving the library.
- Import marks itself busy while the native panel is open, preventing reentrant import dialogs from other action surfaces; cancellation clears busy state and reports cancellation.
- Key toolbar actions have explicit accessibility labels/identifiers. VoiceOver presentation and keyboard-only annotation access remain unaccepted.
- The launcher checks the default Xcode toolchain before side effects, and supports an explicit compatible SDK for development builds. Missing build prerequisites produce actionable errors.

## Retained native evidence

Before the container-only instruction, the full app compiled in debug and release using the explicit installed macOS 26.5 SDK on an arm64 macOS 26.6.2 host with Swift 6.4. There were no compilation errors; unused Xcode framework/library search-path warnings remained. The default 27.0 Command Line Tools SDK failed to load the SwiftUI State macro plugin, and native XCTest was unavailable without full Xcode.

Earlier standalone native service harnesses passed 25 image cases and nine editor/session cases. These covered PNG/JPEG/TIFF/HEIC import, EXIF orientation, annotation pixels, opaque redaction, sensitive metadata removal, malformed/oversized input rejection, persisted edit history, failed-save draft retry/discard and missing-original failures. A later nine-case editor rerun checked the final AppStore subset. These were CLI service harnesses; they did not establish native XCTest, real clipboard recipients, permission dialogs or complete UI workflows.

A library launch, generated menus and import-panel opening were observed. **None of the 68 control/workflow scenarios inventoried at this snapshot was signed off.** The current [ui-control-acceptance.csv](ui-control-acceptance.csv) adds Retry Original for 69 scenarios, all still NOT RUN. Basic observations do not pass a complete capture/import/edit/export scenario. No genuine side-by-side UI screenshot comparison was completed.

## Development packages

| Retained filename | Bytes | SHA-256 |
|---|---:|---|
| `ClearCapture-0.1.0.dmg` | 323090 | `7ec89f8cbffd1673ef4ca6625e12bc0e140a3d4763bfc95e2e2eca80a931593e` |
| `ClearCapture-0.1.0-macos.zip` | 273268 | `65a859de7560e4e8fb7a02e55fabe03c35260747eec29805f5316eaf7d6fa07c` |

These packages contain ClearCapture's own arm64 executable and `com.seankrux.ClearCapture` identity. They declare macOS 14.0, have ad hoc signing, no hardened runtime and notarization `not_checked`. They are development artifacts, with no clean-install/Gatekeeper acceptance. They were preserved from the earlier build, not rebuilt or executed after testing moved into containers. Linux inspection verifies bytes and structure, not Apple trust or full DMG mounting. Earlier macOS packaging reported successful `hdiutil` verification and strict local signature verification; those are historical results.

The original manifest records no source commit and a dirty build tree. Separate source hashes bind the native harness inputs; the final source also includes later container/packaging tooling changes. Do not claim that the retained binary was built from the final Git commit. Its Mach-O `LC_BUILD_VERSION` records minimum macOS 14.0.0 and linked SDK 14.0.0, while the earlier build command selected SDK 26.5; the selected SDK and embedded metadata are recorded separately rather than assumed equal. Minimum macOS is a declaration, not tested compatibility on macOS 14.

## Side-by-side product comparison

| Workflow | ClearCapture implementation | CleanShot X documented capability |
|---|---|---|
| Capture | Area, window and main display; local shortcuts | Also scrolling capture and timer |
| Annotation | Five tools, six colors | Broader tools and styles |
| Image adjustment | Original dimensions retained | Crop, resize, rotate, flip and backgrounds |
| Post-capture flow | Opens the capture in its library | Quick Access Overlay and floating captures |
| Search | Titles and authored text | OCR and history |
| Video | No recorder/editor | Recording and Studio Mode/video editor |
| Storage/sharing | Local library; selected Drive for desktop folder | Cloud uploads/sharing and paid Cloud options |

The vendor column summarizes the [official feature list](https://cleanshot.com/features). Current vendor release 5.0.1 and the 5.0 video changes were verified from the [official changelog](https://cleanshot.com/changelog). The previously inspected installed vendor bundle was 4.8.11; it was not upgraded or treated as observed 5.0 UI.

Both Basic and Pro include the full Mac app. Pro adds unlimited Cloud storage, branding/custom domain, advanced sharing/security and team administration, according to the [official plan comparison](https://cleanshot.com/pricing). ClearCapture's folder export does not provide these remote capabilities. “Saved locally” proves a filesystem write; Google Drive upload/sync completion remains unverified.

The source review suggests that reliable keyboard/focus behavior and a faster post-capture flow should precede additional tool breadth. This is a UX prioritization inference, not a measured speed or usability benchmark. The next product improvements are crop/resize, Quick Access Overlay, OCR and direct Drive jobs with resumable transfer and remote read-back, after native acceptance is available.

## Remaining release gates

The full native UI/capture/permission/bookmark/recipient scenarios require an isolated macOS GUI runner with the appropriate SDK/toolchain. Linux containers cannot execute AppKit/SwiftUI. Real Google Drive completion requires authenticated upload/read-back evidence. Apple distribution still requires a legitimate Developer ID identity, hardened runtime, notarization, stapling and assessment of the exact final artifact. Apple's [Developer ID guidance](https://developer.apple.com/developer-id/) describes these distribution mechanisms; notarization is not a guarantee of an error-free application.

GitHub's native workflow had zero executed steps because of an account billing/spending-limit block. That run is not a failed app test or a native pass. The current evidence supports a portable verification milestone and development download, with native UI/provider/distribution gates explicitly open.
