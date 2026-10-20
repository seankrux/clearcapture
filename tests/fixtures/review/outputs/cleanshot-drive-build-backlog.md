# Future implementation backlog

Status: proposed backlog only, revised after test/review on 20 October 2026. These items describe a future build. No application or Drive connection has been delivered by this planning/review pass.

| Order | Build item | Concrete exit criterion | State |
| --- | --- | --- | --- |
| 1 | Native macOS application and capture permissions | Launch the actual app on a Mac and exercise permission grant/denial and cancellation | Proposed |
| 2 | Area/window/display capture and quick actions | Pass A01 with real saved pixels, clipboard and drag recipients | Proposed |
| 3 | Basic annotations and finalized exports | Reopen the authored image, undo/redo edits and verify exported pixels | Proposed |
| 4 | Local catalog and versioned project model | Persist original/project/export relationships across restart | Proposed |
| 5 | Local folder destination and provider capability contract | Choose destination; verify actual output and supported action availability | Proposed |
| 6 | Application OAuth client and Drive account connection | Sign in through the browser, bind jobs/receipts to the verified account, and pass A13/A19 callback, disconnect and token-lifecycle cases | Proposed |
| 7 | Dedicated Drive destination and manual upload | Pass A02–A03 with real binary uploads and downloaded SHA-256 matches | Proposed |
| 8 | Durable resumable transfer queue | Pass A04/A14/A17 with committed pre-generated file IDs, transactional worker leases, reason-specific errors and exact-byte recovery | Proposed |
| 9 | Drive sharing and access read-back | Pass A05 for actual recipients and policy restrictions; no unsupported password/public-expiry controls | Proposed |
| 10 | Local/Drive/both preferences and verified cache cleanup | Pass A16; preserve failed/unverified assets and unbacked dependencies; reject stale or cancelled receipts before eviction | Proposed |
| 11 | Local OCR search, tags and client presets | Pass A06–A07 using a known library fixture | Proposed |
| 12 | Editable project archive and restore | Pass A08/A18 with actual media dependencies, staging and configured limits; reject unsafe paths and corrupted members | Proposed |
| 13 | Local redaction review | Pass A09/A15; sanitize shared bytes/previews/metadata and isolate original-backup destinations and share intents | Proposed |
| 14 | Screen recording, then editable video/zooms | Pass A10 on real macOS capture and round-trip fixtures | Proposed |
| 15 | Automation and optional extra storage providers | Pass A11–A12; retain existing provider and catalog compatibility | Proposed |
| 16 | Release packaging and independent review | Reinstall a signed/notarized DMG of the independent application on supported Macs; cold-test capture, restore and Drive flows | Proposed |

Review order: implement the smallest complete capture/export path, review it against actual output, fix defects, then add Drive and repeat upload/recovery/access checks. Treat local tests, built packages, macOS runtime behavior, provider authentication and real read-back as separate evidence.

Reference: `cleanshot-improvement-spec.md` contains priorities, storage behavior and A01–A19 acceptance details. The review report distinguishes the API/schema checks actually run from these unexecuted future runtime cases.
