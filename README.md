# ClearCapture

An original native macOS screenshot app with a local library, editable annotations, and optional export to a Google Drive for desktop folder. The source is independent of CleanShot. The original vendor ZIP/DMG in `outputs/` are research artifacts and are never used to build this app.

**Current status:** application source implemented; portable core tests pass; native Swift source syntax checked. A macOS build, visual usability check, Screen Recording permission flows, and real Drive synchronization have **not** been verified on this Linux execution host. No runnable ClearCapture `.app` or DMG is claimed delivered yet.

**Product website:** [clearcapture.vercel.app](https://clearcapture.vercel.app/) introduces the app with an interactive product illustration and accurate installer availability. Website source, release-publication checks and browser review tools are in [`site/`](site/README.md); the design specification is [`design.md`](design.md). The website build does not publish the original vendor research artifacts. Its DMG link is enabled only when an owned ClearCapture installer is supplied with matching size and SHA-256.

## Run on a Mac

Requires macOS 14 or later and Xcode command-line tools with Swift 5.10 or later. From the extracted project directory:

```bash
./script/build_and_run.sh
```

The script builds the SwiftPM executable, stages a real `dist/ClearCapture.app` with its own bundle identity, ad hoc signs/verifies it, and launches the bundle through Launch Services. The Codex **Run** action uses this same script. `--build` only stages the bundle; `--verify` also checks that its process is running. Neither is a substitute for capturing and reopening actual output.

Grant ClearCapture access in **System Settings → Privacy & Security → Screen Recording** when macOS asks; relaunch if requested. Captures use Apple's native `screencapture` selector. Escape cancels interactive selection. Image import works independently of Screen Recording access.

## Use

- Capture an area or window, or capture the main display. App-local shortcuts are **⌘⌥1**, **⌘⌥2**, and **⌘⌥3**; these are not global hotkeys.
- Import PNG, JPEG, HEIC or TIFF. Inputs are normalized to PNG, limited to 32 million pixels, and retained as immutable originals.
- Add arrows, rectangles, freehand strokes, text labels or opaque black redactions. Windows editing the same capture share its live edit session and undo/redo history. Edits are committed to the local catalog before the editor reports them saved. A stale revision cannot overwrite a newer revision.
- If saving fails, the attempted drawing or rename stays visible as an **unsaved draft**. Use **Retry Save**, copy/export the current draft, or explicitly discard it. Drafts survive switching captures and closing library windows while the process remains open. Quitting warns before discarding unsaved drafts; a crash or force-quit can still lose them.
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

Development is not App Sandbox enabled. The app uses a stable bundle identifier and ad hoc development signing. A distribution identity, exact capabilities and notarization must be validated separately. The native process, permission UI, high-DPI output, panel/window lifetime, destination bookmarks and exported pixels still need actual Mac checks.

```bash
swift test
./script/build_and_run.sh --build
./script/package_macos.sh
```

On a Mac, `swift test` includes image-rendering and editor-session lifecycle tests in addition to the portable core suite. The packaging script produces local ZIP/DMG development packages. It supports `CLEARCAPTURE_SIGNING_IDENTITY` for an existing signing identity, but does not submit anything to Apple or claim a notarized release. The macOS CI workflow runs on GitHub pushes and pull requests, tests the native app/core, and packages development artifacts. Check the workflow result for the exact commit before treating a package as built.

Ordinary builds default to `debug`; set `CLEARCAPTURE_BUILD_CONFIGURATION=release` to build the optimized executable through the same entrypoint. Packaging requires Python 3 and always builds `release`, reads the version from the staged app's Info.plist, and derives the ZIP/DMG filenames from that value. It verifies the DMG, ZIP CRCs and the ZIP's binary/plist against the staged app, then writes `dist/package-manifest.json` and `dist/SHA256SUMS.txt`. The receipt records actual architectures, signing type, hardened-runtime status, source revision/dirty state, file sizes and SHA-256. Notarization remains explicitly `not_checked`; these checks do not establish Gatekeeper or clean-install acceptance. Run `python3 -B -m unittest discover -s tests -p 'test_packaging*.py' -v` for the portable packaging contracts.

On Linux, `./script/test_portable.sh` uses an official Swift 6.0.3 image pinned by digest, stages only source/test inputs to avoid FUSE mount issues, compiles/tests the core and syntax-parses native source. This cannot type-check AppKit/SwiftUI against the macOS SDK or run the Mac tests.

## Reporting fixes and research history

The three defects in `work/test-review/complete_review.py` are fixed: explicit checks survive optimized Python, current artifacts/schema are reverified, and manual findings are bound to a pinned reviewed document version. Run `python3 -B -m unittest discover -s tests -v` in the research workspace or full source bundle for focused regression coverage. Changing a reviewed design document requires a new substantive manual review, not an automatic hash refresh.

Earlier `outputs/cleanshot-*` documents describe the research and design at their recorded dates, before this implementation. Their original “no implementation” statements are historical. Use this README and the latest implementation receipt for current status. The proposed direct-Drive A01–A19 release gates remain unpassed; code existence and fixture tests do not establish native/provider acceptance.
