# ClearCapture critical-journey review, 2026-10-27

The confirmed issues in this review are repaired in source. Verification uses isolated Linux containers. Native SDK typechecking, native XCTest, SwiftUI/AppKit workflows, Screen Recording, real clipboard recipients, destination bookmarks, Google Drive synchronization and Apple distribution remain unverified. The public installer state stays `preparing`. The earlier ad hoc arm64 DMG predates this source and is not a release of these fixes.

The reviewed baseline is `93d132b16bac642a85490dd8f2a96330df16af6f`. Source exploration covered all 23 Swift files, the portable and native tests, packaging, and the website's publication and interaction paths. Two independent design sketches and a separate judgment selected changes within the existing owners. No replacement editor state machine or publication service was added.

## Repairs and regressions

| Journey | Previous failure | Current behavior and evidence |
|---|---|---|
| Rectangle and redaction | An axis-aligned line could commit a zero-area shape or redaction. | New area gestures require movement on both axes. Horizontal/vertical arrows and closed pen loops remain supported. Legacy annotation validity and catalog reads are unchanged. Two added portable cases fail eight assertions before the fix and pass afterward. |
| Edit after copy/export | The footer retained the previous output-success message after an edit, including failed persistence. | Append, undo, redo, clear, rename and Retry Save share completion feedback and draft retention. A true no-op preserves the prior status and exported file reference. Native behavior regressions are added but not executed here. |
| Edit completion boundaries | The footer could retain an obsolete output message after undo to saved content; genuine no-ops also discarded the prior export reference. | Undo back to saved content updates status and preserves the existing error/retention cleanup and Redo behavior without another write. True no-ops keep the prior export reference. Portable edit-state coverage passes; the new session assertions require native XCTest. |
| Missing or corrupt original | Restoring a file could not refresh an existing cached editor. | Retry Original loads it into the same session, preserving the title, annotation history, tools, saved revision and persistence error. The regression seeds a redo branch before failed and successful reloads. Native execution remains open. |
| Download publication | Missing version/system fields could publish `undefined`; direct Vite invocation bypassed the separate validation script. | CLI and Vite share validation. Version, minimum system, version-bound filename, complete metadata, regular local asset, size, UDIF sentinel and SHA-256 must agree before rendering explicit release slots. |
| Static and enhanced storage | No-JavaScript visitors encountered enabled destination buttons that did nothing. A blocked module could also hide mobile navigation. | All three storage explanations are static HTML. Destination controls remain hidden and disabled until targets and listeners are ready. Static navigation remains usable if initialization fails. Both fallback widths are covered. |
| Available-release consistency | Static `llms.txt` and browser assertions assumed preparation forever. | Neutral machine-readable text links to current availability. Browser checks read an explicit expected manifest and verify the HTTP size/hash of a synthetic available artifact. No synthetic installer is committed or published. |
| Package publication | ZIP checks compared only the executable and plist, accepting missing or changed signing resources. | Every staged payload is compared, including resources, kinds, sizes, hashes, executable bits, internal links and empty directories. Unsafe paths, duplicates, aliases and orphan metadata fail before publication. Paired AppleDouble outer structure is checked. Native extraction and restored metadata remain open. |

## Coverage of user journeys

| Path | Verified scope | Remaining runtime acceptance |
|---|---|---|
| Capture area, window, main display; permission denial and cancellation | Source and error-path review | System selector, permissions, display scaling and window restoration |
| Import, library reopen and search | Source review; portable catalog/history/bounds/locking tests | Native file panels, decoding/rendered pixels and UI selection |
| Annotate, rename, undo/redo, save failure, retry/discard and quit warning | Portable state tests, native source review and syntax parsing | Focus/responder routing, native session tests and complete multiwindow workflows |
| Original restoration | Same-session source contract and new regression | Retry button, Observation-driven view refresh and native image decoding |
| Copy, export, drag and reveal | Portable verified-file publication and source review | Real pasteboard/drag recipients and Finder workflows |
| Local, Drive folder and Both | Portable file failure tests; source review of independent destination attempts | Bookmark lifecycle, native panels and authenticated Drive synchronization |
| Navigation, tool previews, storage, FAQ, motion and release display | Real Chromium interaction in Docker with both release states | Manual assistive-technology evaluation and native-app acceptance are separate |
| ZIP/DMG and trust | Portable package contracts and metadata structure | Actual final native build, `ditto` extraction, extracted signature, Developer ID, notarization, stapling and Gatekeeper |

The inventory in [ui-control-acceptance.csv](ui-control-acceptance.csv) contains 69 native scenarios. All remain NOT RUN. A source review, portable pass or browser product illustration does not sign off a native control.

## Reproduction and evidence

Run `python3 script/verify_container.py --output-dir outputs/container-acceptance` for the portable checks. The final run passes 38 unique Swift tests in debug and the same 38 in release, 38 Python tests including 29 packaging contracts, and ten offline Drive schema contracts. Native syntax parsing passes. Input SHA-256 hashes are unchanged across the run. The images are pinned by digest; test containers have no network, read-only source/root, no capabilities or new privileges, explicit UID/GID, bounded resources and temporary build storage.

In `site/`, use `npm run build` for release tests and the preparing build. Use `npm run test:release-browser` with the documented Playwright environment for two isolated builds and complete browser checks. The available installer is a deliberately synthetic test artifact. It proves publication behavior and retrieved bytes, not a valid macOS disk image or Apple trust. See [site/README.md](../site/README.md) for the browser setup and output fields.

| Final container check | Result |
|---|---|
| Swift debug / release | 38 / 38 pass; the same 38 unique cases, 76 executions |
| Python regressions | 38 pass, including 29 packaging contracts |
| Offline Drive schema | 10 pass; no authentication or remote transfer |
| Native Swift syntax | Pass; SDK typechecking and native XCTest not run |
| Website release tests | 18 pass |
| Preparing browser suite | 72 checks pass |
| Synthetic available browser suite | 73 checks pass, including HTTP artifact size/hash |
| Tested-source identity | Portable inputs unchanged; all 29 website files match the tested copy |
| Automated accessibility | No reported A/AA violations at 390 and 1440 pixels in either browser build |

Browser coverage includes layout at five widths, annotation previews, storage selections, mobile navigation, FAQ, motion preferences, and fallback checks at 390 and 1440 pixels with JavaScript disabled, the module blocked, or an invalid destination target. The broader baseline additionally inspected ten widths. Automated accessibility and measured layout coverage do not establish complete manual usability or screen-reader acceptance.

The durable review package retains the baseline failures, repaired logs, source-identity comparisons, browser screenshots, accessibility results, independent review reports, design judgment and append-only decisions. Initial setup failures and the first browser timing failure remain in evidence. The motion probe recorded eventual teardown in both the baseline and repaired page. The revised assertion polls media state, pin/spacer removal, static positioning, inline-style cleanup and restored opacity with a 15-second limit. Product motion logic is unchanged.

Model the Domain distinguished a changed draft returning to saved content from a genuine no-op. Build the Lever placed validation at publication boundaries. Laziness Protocol removed duplicated release-state prose rather than generating another output. Prove It Works required observed regressions and both publication states. Independent review used the available model family; cross-family review was unavailable.

See [MAC_ACCEPTANCE.md](MAC_ACCEPTANCE.md) for the remaining isolated macOS scenarios and [acceptance-review.md](acceptance-review.md) for historical native artifacts and the dated CleanShot X comparison. The container-only instruction remains in force. No personal Mac actions were performed in this review.
