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

The local library is in `~/Library/Application Support/com.seankrux.ClearCapture/`, with `Originals/`, `Exports/` and a versioned `catalog.json`. A corrupt catalog is preserved and blocks mutation. A process lease prevents two app copies from writing the same library. Do not place the live library in a sync folder. There is no automated retention/deletion in this version.

Development is not App Sandbox enabled. The app uses a stable bundle identifier and ad hoc development signing. A distribution identity, exact capabilities and notarization must be validated separately. The native process, permission UI, high-DPI output, panel/window lifetime, destination bookmarks and exported pixels still need actual Mac checks.

```bash
swift test
./script/build_and_run.sh --build
./script/package_macos.sh
```

On a Mac, `swift test` includes image-rendering, export and editor-session lifecycle tests in addition to the portable core suite. `./script/package_macos.sh` builds a release universal (arm64 + x86_64) app, then writes `dist/ClearCapture-<version>-macos.zip`, `dist/ClearCapture-<version>.dmg` and `dist/SHA256SUMS.txt`. The version comes from `Resources/Info.plist`.

Release options for `package_macos.sh`:

- `CLEARCAPTURE_SIGNING_IDENTITY`: a `Developer ID Application` identity in the keychain. Signs the app with the hardened runtime and a timestamp, then signs the DMG.
- `CLEARCAPTURE_NOTARY_PROFILE`: a `xcrun notarytool store-credentials` profile. Submits, staples and Gatekeeper-checks the DMG. Requires a signing identity.
- `CLEARCAPTURE_UNIVERSAL=0`: build for the host architecture only.

Without a signing identity the packages are ad hoc signed development builds and must not be published. `swift script/make_app_icon.swift` regenerates `Resources/AppIcon.icns` from `site/public/favicon.svg`.

CI: `macos.yml` tests and packages the app on pushes and pull requests, `site.yml` audits and builds the website, and pushing a `v<version>` tag runs `release.yml`, which drafts a GitHub release. It signs and notarizes only when the `MACOS_CERTIFICATE_P12`, `MACOS_CERTIFICATE_PASSWORD`, `MACOS_SIGNING_IDENTITY`, `APPLE_ID`, `APPLE_TEAM_ID` and `APPLE_APP_PASSWORD` repository secrets are set; otherwise the draft is labelled as an ad hoc development build.

On Linux, `./script/test_portable.sh` uses an official Swift 6.0.3 image pinned by digest, stages only source/test inputs to avoid FUSE mount issues, compiles/tests the core and syntax-parses native source. This cannot type-check AppKit/SwiftUI against the macOS SDK or run the Mac tests.

## Reporting fixes and research history

The three defects in `work/test-review/complete_review.py` are fixed: explicit checks survive optimized Python, current artifacts/schema are reverified, and manual findings are bound to a pinned reviewed document version. Run `python3 -B -m unittest discover -s tests -v` in the research workspace or full source bundle for focused regression coverage. Changing a reviewed design document requires a new substantive manual review, not an automatic hash refresh.

Earlier `outputs/cleanshot-*` documents describe the research and design at their recorded dates, before this implementation. Their original “no implementation” statements are historical. Use this README and the latest implementation receipt for current status. The proposed direct-Drive A01–A19 release gates remain unpassed; code existence and fixture tests do not establish native/provider acceptance.
