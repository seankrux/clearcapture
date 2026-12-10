# ClearCapture

An original native macOS screenshot app with a local library, editable annotations, and optional export to a Google Drive for desktop folder. The source is independent of CleanShot. The original vendor ZIP/DMG in `outputs/` are research artifacts and are never used to build this app.

**Current status:** the critical-journey fixes pass 38 unique Swift core cases in debug and release, 39 Python regressions and ten offline Drive schema contracts in isolated Linux containers, with unchanged tested source hashes. The current source adds positive-area gesture validation, accurate edit completion messages, same-session original recovery and complete packaged-bundle comparison. Full native UI acceptance, native XCTest, Screen Recording flows, real Drive synchronization and trusted Apple distribution remain incomplete. The retained Apple Silicon development packages predate these fixes and use ad hoc signing with no notarization result. See [`docs/critical-journey-review.md`](docs/critical-journey-review.md) for the current review and [`docs/acceptance-review.md`](docs/acceptance-review.md) for historical native evidence and the CleanShot X comparison. Linux syntax parsing is not a native SDK build.

**Product website:** The [ClearCapture website](https://seankrux-clearcapture.seanllms.workers.dev/) introduces the app with an interactive product illustration and accurate installer availability. Website source, release-publication checks and browser review tools are in [`site/`](site/README.md); the design specification is [`design.md`](design.md). The website build does not publish the original vendor research artifacts. Its DMG link is enabled only when an owned ClearCapture installer is supplied with matching size and SHA-256.

## Run on a Mac

Requires macOS 14 or later and Swift 5.10 or later. **Full Xcode is recommended and is required for native XCTest.** The Command Line Tools' default SDK can lack a SwiftUI macro plugin. Install Xcode, complete its first launch, and select its developer directory for this shell before building:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
./script/build_and_run.sh
```

For a development build with Command Line Tools, an already-installed compatible SDK can be selected explicitly with `CLEARCAPTURE_SDK`. The macOS 26.5 SDK was verified with Swift 6.4 on macOS 26.6.2; the same host's default 27.0 SDK failed because its SwiftUI State macro plugin was missing. This option does not supply XCTest, Developer ID signing or notarization:

```bash
CLEARCAPTURE_SDK=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ./script/build_and_run.sh
```

The script builds the SwiftPM executable, stages a real `dist/ClearCapture.app` with its own bundle identity, ad hoc signs/verifies it, and launches the bundle through Launch Services. The Codex **Run** action uses this same script. `--build` only stages the bundle; `--verify` also checks that its process is running. Neither is a substitute for capturing and reopening actual output.

Grant ClearCapture access in **System Settings → Privacy & Security → Screen Recording** when macOS asks; relaunch if requested. Captures use Apple's native `screencapture` selector. Escape cancels interactive selection. Image import works independently of Screen Recording access.

## Use

- Capture an area or window, or capture the main display. App-local shortcuts are **⌘⌥1**, **⌘⌥2**, and **⌘⌥3**; these are not global hotkeys.
- Import PNG, JPEG, HEIC or TIFF. Inputs are normalized to PNG, limited to 32 million pixels, and retained as immutable originals.
- Add arrows, rectangles, freehand strokes, text labels or opaque black redactions. Windows editing the same capture share its live edit session and undo/redo history. Edits are committed to the local catalog before the editor reports them saved. A stale revision cannot overwrite a newer revision.
- If saving fails, the attempted drawing or rename stays visible as an **unsaved draft**. Use **Retry Save**, copy/export the current draft, or explicitly discard it. Drafts survive switching captures and closing library windows while the process remains open. Quitting warns before discarding unsaved drafts; a crash or force-quit can still lose them.
- If an original is unavailable, restore its file and choose **Retry Original**. Recovery keeps the same editor, draft, tool choice and undo/redo history. A failed catalog save remains a separate error.
- Rename captures and search names or authored text labels. This is not OCR search.
- Copy a flattened PNG, export it, or drag an already-exported PNG to another app. The flattened export does not embed the editable original.

The regular main window, menu-bar commands and dedicated Settings scene follow system appearance. Settings can be opened from the toolbar or app menu. The process remains available in the menu bar after closing library windows.

## Google Drive storage

In **Settings**, choose **On this Mac**, **Google Drive folder**, or **Both**, then choose the appropriate folders. For Google Drive, select a folder managed by [Google Drive for desktop](https://www.google.com/drive/download/). The app does not assume a fixed Google account or filesystem path.

Folder choices are persisted as bookmarks and resolved again on use. Every export is staged, moved to a unique filename and read back before the local save is reported. Both destinations are attempted independently. Partial failures are shown and originals remain in the local library. Library/catalog files are never placed in the chosen sync folder automatically.

**“Saved locally” establishes a verified filesystem write.** Google Drive manages synchronization, quota and sharing. ClearCapture does not yet implement direct Google OAuth/API uploads, remote checksum receipts, resumable upload jobs, cloud sharing, or eviction of local originals. Those require a separate implementation and authenticated acceptance testing.

## Data and development

The local library is in `~/Library/Application Support/com.seankrux.ClearCapture/`, with `Originals/`, `Exports/` and a versioned `catalog.json`. A corrupt catalog is preserved and blocks mutation. A missing catalog with existing originals also blocks mutation, preventing an empty library from silently replacing a lost index. Restore a known catalog backup before continuing; preserve the library directory and originals. Automatic orphan reconstruction is not implemented.

Catalog writes use compact JSON with the same schema as older pretty-printed catalogs. Before encoding the whole catalog, a conservative 32 MiB budget uses exact small record/annotation headers and reserves space for points across the library. Header encoding preserves Unicode/escape sizes without multiplying ordinary Unicode text into an excessive estimate. An oversized edit is rejected before allocating the full encoded catalog, and its editor draft remains available for copy/export. The conservative point allowance may reject a catalog whose actual compact JSON would fit in 32 MiB. Existing valid catalogs remain readable and are never rewritten merely by opening them. A process lease prevents two app copies from writing the same library. Do not place the live library in a sync folder. There is no automated retention/deletion in this version.

Development is not App Sandbox enabled. The app uses a stable bundle identifier and ad hoc development signing. A distribution identity, exact capabilities and notarization must be validated separately. Earlier native service harnesses checked import/rendered pixels and editor persistence; full native UI, permission dialogs, panel/window lifetime, destination bookmarks and recipient workflows remain unaccepted. Further tests in this task use isolated containers, with no personal Mac execution.

```bash
swift test
./script/build_and_run.sh --build
./script/package_macos.sh
```

On a Mac, `swift test` includes image-rendering, export and editor-session lifecycle tests in addition to the portable core suite. `./script/package_macos.sh` builds a release universal (arm64 + x86_64) app, then writes `dist/ClearCapture-<version>-macos.zip`, `dist/ClearCapture-<version>.dmg` and `dist/SHA256SUMS.txt`. The version comes from `Resources/Info.plist`.

Release options for `package_macos.sh`:

- `CLEARCAPTURE_SIGNING_IDENTITY`: a `Developer ID Application` identity in the keychain. Signs the app with the hardened runtime and a timestamp, then signs the DMG.
- `CLEARCAPTURE_NOTARY_PROFILE`: a `xcrun notarytool store-credentials` profile. Notarizes the app payload and final DMG in separate rounds, staples and validates both so either distributable retains an offline ticket, and Gatekeeper-checks the DMG. Requires a signing identity.
- `CLEARCAPTURE_UNIVERSAL=0`: build for the host architecture only.

Without a signing identity the packages are ad hoc signed development builds and must not be published. `swift script/make_app_icon.swift` regenerates `Resources/AppIcon.icns` from `site/public/favicon.svg`.

CI: `macos.yml` tests and packages the app on pushes and pull requests, `site.yml` audits and builds the website, and pushing a `v<version>` tag runs `release.yml`, which drafts a GitHub release. It signs and notarizes only when the `MACOS_CERTIFICATE_P12`, `MACOS_CERTIFICATE_PASSWORD`, `MACOS_SIGNING_IDENTITY`, `APPLE_ID`, `APPLE_TEAM_ID` and `APPLE_APP_PASSWORD` repository secrets are set; otherwise the draft is labelled as an ad hoc development build.

Ordinary builds default to `debug`; set `CLEARCAPTURE_BUILD_CONFIGURATION=release` to build the optimized executable through the same entrypoint. Packaging requires Python 3 and always builds `release`, reads the version from the staged app's Info.plist, and derives the ZIP/DMG filenames from that value. It verifies the DMG and compares the complete ZIP payload with the staged app, including signing resources, executable bits, internal symbolic links, empty directories and CRCs. It rejects unsafe or ambiguous archive entries and validates paired AppleDouble metadata structure before writing `dist/package-manifest.json` and `dist/SHA256SUMS.txt`. Actual restored extended attributes and the extracted app's signature still require native acceptance. The receipt records actual architectures, signing type, hardened-runtime status, source revision/dirty state, file sizes and SHA-256. Notarization remains explicitly `not_checked`; these checks do not establish Gatekeeper or clean-install acceptance. Run `python3 -B -m unittest discover -s tests -p 'test_packaging*.py' -v` for the portable packaging contracts.

For repeatable Linux container acceptance, use Docker and Python 3:

```bash
python3 script/verify_container.py --output-dir outputs/container-acceptance
```

The runner uses pinned official Swift 6.0.3 and Python 3.12 images. Each test container has no network, a read-only root/source, no Linux capabilities, no new privileges, an explicit UID/GID, bounded resources and disposable build storage. Image downloads happen through Docker before isolated test execution. It runs debug/release core tests, parses native Swift syntax, runs `tests/` Python regressions and checks the retained public Drive API schema offline. Those schema checks make no authenticated requests or uploads. Required suites must execute the expected nonzero case count. Atomic receipts, per-run logs, deadlines and before/after source hashes preserve failures as well as passing evidence. Logs are retained under the receipt's `logDirectory`; earlier runs are retained under `runs/`.

`./script/test_portable.sh` remains available as the smaller core/parser check. Neither command type-checks AppKit/SwiftUI against a macOS SDK, runs native XCTest or proves native UI, cloud transfer or Apple distribution acceptance.

## Reporting fixes and research history

The three defects in `work/test-review/complete_review.py` are fixed: explicit checks survive optimized Python, current artifacts/schema are reverified, and manual findings are bound to a pinned reviewed document version. Run `python3 -B -m unittest discover -s tests -v` in the research workspace or full source bundle for focused regression coverage. Changing a reviewed design document requires a new substantive manual review, not an automatic hash refresh.

Earlier `outputs/cleanshot-*` documents describe the research and design at their recorded dates, before this implementation. Their original “no implementation” statements are historical. Use this README and the latest implementation receipt for current status. The proposed direct-Drive A01–A19 release gates remain unpassed; code existence and fixture tests do not establish native/provider acceptance.
