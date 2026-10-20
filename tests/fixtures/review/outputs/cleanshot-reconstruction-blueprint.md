# CleanShot reconstruction blueprint

This is a design and verification plan derived from CleanShot X 5.0.1's shipped metadata/resources and official documentation. No replacement application has been implemented. Names below describe a proposed implementation; candidate fields recovered from the product are explicitly marked.

## User-requested direction: optional Google Drive storage

On 20 October 2026 the user requested improvements to the planned app and an option to use Google Drive storage. The proposed product specification is in `cleanshot-improvement-spec.md`, with the future implementation backlog in `cleanshot-drive-build-backlog.md`. Prioritize a complete local capture/export workflow, then direct Drive delivery, searchable organization, presets and editable project restore. Drive is an optional destination using the user's account; it is not a mandatory application cloud subscription. Storage/sharing provider capability boundaries and actual upload/read-back gates are specified there. These are proposed new-application behaviors, not modifications to the vendor binary or completed implementation.

The subsequent test/review pass strengthened account isolation, pre-generated upload identities, redacted-export/original-backup separation, cancellation and eviction contracts, reason-specific retries, archive restore limits and OAuth lifecycle requirements. The product specification now lists 19 future acceptance cases. `cleanshot-test-review.md` and `cleanshot-test-review.json` distinguish actual artifact/API-schema checks from those unexecuted application scenarios.

## Scope and architecture

Use a native macOS application with a menu/shortcut/URL command router, capture services, editable screenshot documents, a recorder and video-project editor, overlays, a local-media catalog, and optional cloud delivery. AppKit and SwiftUI are reasonable implementation choices because the inspected app declares both. Framework presence does not specify how to divide its UI.

| Component | Proposed responsibility | Evidence driving the boundary |
| --- | --- | --- |
| Command router | Normalize menu, hotkey, and URL commands into explicit requests | MainMenu nib connections; `cleanshot` registration and documented API |
| Selection/capture service | Area/window/display/timed acquisition, coordinate/color handling | Native capture classes; ScreenCaptureKit and CoreGraphics imports |
| Scroll-capture session | Track frames and alignment, preview/stop, both axes | ScrollingGrabber family; Vision image-registration imports |
| Image document/editor | Original image plus editable annotation objects, crop/style/presets | AnnotateDocument, drawing-object fields, serialization-key candidates |
| Recorder/project editor | Timed media and input tracks, clips/zooms/camera, preview/export | FLDocument and FLProject field metadata; AVFoundation/Metal dependencies |
| Overlay manager | Quick Access items, pinned references, copy/save/drag actions | FloatingOverlay/Popup classes; documented overlay workflow |
| Media catalog | Recover original/project/export relationships, retention, restore | Media coding-key candidates; documented history |
| Delivery queue | Optional upload jobs, cancellation/retry/progress, link receipt | UploadJob/Queue and S3 multipart field metadata |
| macOS extensions | Annotate/Pin sharing; Quick Look previews/thumbnails | Parsed extension plists |

Keep source captures, editable projects, rendered exports, and cloud receipts as separate objects. That separation is a proposed design to preserve editability and recovery. Exact CleanShot persistence paths and schema were not recovered.

## Candidate data contracts

The shipped metadata exposes these names. Types, optionality, units, defaults, and wire encoding require confirmation before compatibility claims.

```text
ImageDocument
  metadata, serializableDocument, previewBitmap, thumbnailBitmap
  drawing objects: color/thickness, points, text/style, image,
                   crop, arrow, pixelation, background/inset/shadow

VideoProject
  clips, zooms, recordingInfo
  mouseEvents, keyboardEvents, windowEvents, textEvents
  camera configuration and time offset
  cursor, clicks and keystrokes configuration
  audioConfiguration, motionBlur, background, aspectRatio

Clip       = id, startTime, duration
Zoom       = id, startTimestamp, endTimestamp, zoomValue, mode, position
MouseEvent = x, y, type, cursorType, timestamp
KeyEvent   = type, timestamp, keyCode, modifierFlags, displayText

MediaRecord candidates
  url, tempURL, projectURL, creationDate, appMetadata, cloudMedia, urlBookmark
```

`.cleanshot` is declared as a data document and `.cleanshotvideo` as a package. Selected project-related code regions now contain JSONDecoder/JSONEncoder, Data read/write calls, and path-component candidates `document.json`, `meta.json`, `mouse_events.bin`, `files/video.mov`, `files/camera.mov`, background/wallpaper TIFFs, and `previews/preview.jpg`. This is a partial layout inferred from code. Some decompiled regions overlap and carry control-flow warnings. Full nesting, conditional/required files, JSON schema, binary-event encoding, byte order, units and real round-trip compatibility still need fixtures. `.cleanshot` image-document encoding remains unresolved. A new implementation may choose its own versioned format, clearly declaring that design choice.

## Implementation order and acceptance checks

| Stage | Work | Concrete acceptance evidence |
| --- | --- | --- |
| 1. Capture + deliver | Menu/shortcut router; area/window/display; Quick Access; save/copy/drag | On one and multiple displays, compare requested region and resulting pixel dimensions; verify cancellation and each delivery action using saved files/clipboard/drag recipients |
| 2. Editable screenshots | Drawing objects; crop/resize; backgrounds; projects | Save/reopen an authored project and verify editing survives; compare rendered pixels before/after round trip; verify resize units, proportions and flattening behavior |
| 3. OCR + scrolling | Vision OCR/QR and incremental scrolling alignment | Test languages, line-break ordering and empty results; capture vertical/horizontal pages with repeated patterns, sticky headers, animation, zoom and end-of-content; inspect seams and final dimensions |
| 4. Recorder | Screen/camera/mic/system audio; pause/resume; MP4/GIF | Measure audio/video offset, pauses and frame timing; exercise device removal/permission denial; read back exported streams and duration |
| 5. Editable Studio project | Independent events/tracks, clips/zooms, cursor/keystrokes/camera, composition | Change overlays after recording; verify timing through cuts and pauses; compare preview and export; reopen projects; recover after an interrupted save |
| 6. History + delivery | Retention/restore; queued uploads; progress/cancellation | Verify real persistence after restart; exercise full disk, missing originals, expired URLs, cancelled/failed uploads and resume; read back remote object/link when available |
| 7. Integration + parity | URL parameters, Share extensions, Quick Look, login/update behavior | Test declared commands and document types on supported macOS versions; capture actual UI and action outcomes; compare with the same CleanShot fixture |

These are proposed checks, not checks already passed. Set measurable tolerances for timing, pixels, compression quality, memory and latency when the target use cases are chosen. Avoid inventing performance targets from marketing claims.

## High-value follow-up investigation

1. **Expand the selected code investigation.** Four menu entrypoints, five selected branch targets and three project-I/O candidates plus one nearby error-handling/false-association entry already have bounded pseudocode. Continue into `FLDocument` serialization, `FLMouseEventsBinaryCoder`, `FLSmartZoomAnalyzer`, `VisionScrollingGrabber`, and the upload queue. Resolve overlapping boundaries, Swift calling conventions and indirect flow before treating pseudocode as an algorithm specification. Prefer complete provider dossiers with callers/callees and data flow per hypothesis when available.
2. **Create a small project fixture matrix on macOS.** Capture a static image; add one instance of each annotation; save. Record a short Studio clip containing a click, text input, pause/resume, camera/audio, a cut and a zoom; save. Preserve originals, project packages, exports, versions, file hashes, and coherent app-data snapshots.
3. **Decode project formats from real samples.** Compare one change at a time. Establish filenames, container/encoding, schema version, coordinates, units and event-record layout; verify by reopening the project in CleanShot. Metadata names alone cannot establish a compatible parser.
4. **Observe bounded runtime scenarios.** Scope the process/window/actions and permitted capture duration. Gather visible UI, actual results and relevant method/network observations. Keep native Cloud account access separate from optional local-only flows.
5. **Reconcile static and runtime evidence.** Verify fallback selection, history persistence, autosave recovery and multipart retry/cancellation. Retain discrepancies and unknowns instead of treating a matching screenshot as feature parity.

## Provider/runtime status

- REA CLI 6.5.0 is available. CLI artifact/Apple/UI graph inspection succeeded. A temporary `rea --mcp` child server was used without writing Codex registration. Its actual catalog contained 207 tools.
- REA's native macOS utility route returns `capability_unavailable` on Linux. It did not decode Mach-O/plists through REA; the successful native/resource results here came from the supplied ordinary Python parsers.
- A verified thin arm64 image exists at `/home/contabo/work/cleanshot-re-20261020/CleanShot-X-arm64`, SHA-256 `f6c3586d7fd46f29c48bed2046b40ef1a8acb8336579b891d5925039294fbb09`, extracted at parent offset 12,337,152 for 11,347,216 bytes.
- The initial universal REA selection reported both missing Ghidra configuration and unsupported universal input. A thin-slice retry isolated `provider_unavailable`. That prerequisite was resolved with verified portable Ghidra 12.1.4 and Temurin JDK 21 under the task's `tooling/` directory; provider doctor then passed. The default whole-program profile timed out at both 330 and 900 seconds, with no complete native query result. Those attempts and their warnings are retained separately from the successful targeted profile.
- The successful targeted profile uses official `support/analyzeHeadless`, `-noanalysis`, and `CleanShotTargeted.java` to disassemble/create selected functions and decompile each for up to 30 seconds. All 13 requested entrypoint decompilations completed. Regions can overlap; do not interpret the count as 13 independent functions. Full pseudocode, warnings and exact body ranges are delivered separately.
- Native execution needs macOS and a user-owned licensed app with the necessary capture/input grants. An iOS simulator route cannot validate this macOS app. Supply that runtime or retained project/capture evidence to continue visible-behavior and file-format verification.

The evidence archive contains reproducible metadata parsers, the targeted Ghidra script, verified tool-acquisition receipts, independent reviews, and actual failure/status records. Portable analysis tools are scoped to task scratch. No system or Codex configuration was changed, no cloud account was accessed, and no replacement application was built.

To repeat the successful profile on this host, use the retained official engine's `support/analyzeHeadless` with `JAVA_HOME` set to the task-local JDK, `-import` pointing to the verified thin arm64 image, `-noanalysis -readOnly -deleteProject`, and `-scriptPath` pointing to the directory containing `CleanShotTargeted.java`. The script's first argument is the output JSON path. Optional later arguments select explicit `analyst_label:hex_address` entries; without them it uses the first nine menu/callee selections. The exact executed commands and profile are preserved in the evidence records. The original raw app code is never launched by this static workflow.
