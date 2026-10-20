# Independent capture app: improvements and optional Google Drive storage

Status: proposed product specification, revised after test/review on 20 October 2026. No independent application or Drive adapter has been implemented. The delivered CleanShot X 5.0.1 DMG remains the original vendor application. This specification extends the reconstruction blueprint into an original application design. Review changes below strengthen the contracts; they do not establish runtime behavior.

## Product direction

Build a native macOS capture app whose local tools work without a storage subscription. The user chooses where captures go, can find older work quickly and can recover editable originals. Prioritize dependable capture and delivery before adding advanced video effects or hosted collaboration.

Assume macOS first because the selected reference application and existing investigation target macOS. Validate the minimum supported macOS release during implementation. Windows and Linux capture require separate platform implementations; a portable storage interface does not establish portable capture support.

## Priorities

| Priority | Proposed improvement | Useful outcome | Acceptance reference |
| --- | --- | --- | --- |
| P0 | Area/window/display capture, copy/save/drag and lightweight annotation | Fast daily capture with correct output | A01 |
| P0 | Storage selection: local, Google Drive or both | Use the user's own storage | A02–A05 |
| P0 | Durable upload queue with progress and recovery | Network interruptions do not lose captures | A03–A04 |
| P1 | Search capture text, filenames, tags and client/workspace | Find previous work without opening every image | A06 |
| P1 | Reusable client presets for naming, colors, destination and export | Repeat a client workflow with one selection | A07 |
| P1 | Editable originals plus immutable export versions | Re-edit and restore previous versions | A08 |
| P1 | Local sensitive-text detection with review before upload | Catch likely secrets and personal data before sharing | A09 |
| P2 | Recording, then an editable video timeline and zooms | Preserve a usable first release while expanding recording | A10 |
| P2 | Documented shortcuts/URL commands and batch export | Repeatable workflows for people and automation | A11 |
| P2 | Additional providers and optional branded sharing | Extend the same library without moving it to a mandatory service | A12 |

These are product goals, not claims that all such capabilities are absent from CleanShot or that the new app already matches it. In particular, OCR, history, editing and URL automation already appear in the reference product; our proposed emphasis is searchable organization, reusable workflows and storage choice.

## Google Drive experience

Settings exposes a storage destination: **On this Mac**, **Google Drive**, or **Both**. Local capture works before any account connection. Drive mode uses a local working copy until transfer verification completes; cache cleanup is a separate, explicit preference.

The user flow is:

1. Choose Google Drive and connect the intended Google account through the browser.
2. Confirm the account identity. Create separate restricted destinations in My Drive for shareable exports and original/project backups. Changing to an existing folder can follow through an authorized Picker flow; broad Drive enumeration is not required for the first release. The product's Share action targets an individual finalized export, never its backup folder.
3. Choose exports only, or exports plus versioned editable-project archives. Set manual upload or automatic upload. The initial default is manual upload with restricted access.
4. Capture or edit normally. Save locally, enqueue the selected finalized file, then show upload progress and outcome.
5. Offer **Open in Drive**, **Copy Drive link**, **Share**, **Retry** and **Remove local copy** only when each action is supported by the current state. Copying a restricted link does not grant recipients access.
6. Share explicitly with named people or, if permitted by the account, anyone with the link. Re-read effective access before reporting success. The upload step itself does not create public access.

Keep product labels clear: **Waiting for connection**, **Uploading**, **Checking upload**, **Uploaded**, **Needs sign-in**, **Storage full**, and **Needs attention**. Detailed diagnostics belong in a support view.

## Drive implementation choices

Use the Drive API directly so Google Drive for desktop is optional. Google's narrow `drive.file` scope covers files the app creates or the user authorizes; it does not grant arbitrary access to the entire Drive. Use the installed-app OAuth flow with PKCE. Store long-lived credentials in macOS Keychain, separate from capture archives and diagnostics. The app needs its own OAuth client configuration and release verification work. These choices are grounded in Google's [scope guide](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) and [desktop authorization guide](https://developers.google.com/identity/protocols/oauth2/native-app).

Use resumable uploads for videos and interrupted transfers. Persist an opaque job identifier, pinned local file generation, remote file identity and acknowledged transfer position. Bind the job to an account and destination before dispatch. Keep resumable session URLs in protected local storage and out of diagnostics or exported project data. Query the server's confirmed offset after an ambiguous interruption. Expired sessions restart from the same pinned source and remote identity. Google's [upload guide](https://developers.google.com/workspace/drive/api/guides/manage-uploads) describes transfer mechanics. Bounded retry, backoff and a pause state are application requirements, not promises of uninterrupted connectivity.

The storage budget is the connected account's available capacity. Query the applicable quota information and handle provider errors without inventing an unlimited allowance. Drive exposes account storage information through [about](https://developers.google.com/workspace/drive/api/reference/rest/v3/about). A storage plan may have its own cost; the application does not need to impose an additional storage subscription for this design.

## Data integrity and local storage

Separate the source capture, editable project, flattened export, upload job and remote receipt. The local catalog stores relationships and OCR/search data. Do not put its live database or an open editable project into a synchronized folder.

Upload a frozen export or project archive. Each edited version gets its own version identity; its queue job cannot silently switch to different bytes halfway through a transfer. A project archive includes a versioned manifest, media dependencies and checksums. PNG/JPEG and MP4/GIF remain ordinary exports. Compatibility with CleanShot's proprietary project formats is a separate, unverified investigation.

Before the first binary-file create request, obtain and durably commit a pre-generated Drive file ID to the job. Reuse that ID after ambiguous completion or an expired session; do not generate a second ID merely because a response was lost. Inspect the existing object on conflict and compare the pinned identity and bytes before accepting it. Equal filenames and app-property search alone are insufficient deduplication. Google's [file-creation guide](https://developers.google.com/workspace/drive/api/guides/create-file) describes pre-generated IDs and conflict behavior for binary files; the [generateIds reference](https://developers.google.com/workspace/drive/api/reference/rest/v3/files/generateIds) lists `drive.file` as an accepted scope. Do not convert captures into Google Workspace document types.

After upload, re-read remote file identity, account binding, non-trashed state, size and available binary checksums. Drive's [file resource](https://developers.google.com/workspace/drive/api/reference/rest/v3/files) documents the metadata. Compare SHA-256 when available; otherwise download and compare SHA-256 before last-copy eviction. Size alone, an old receipt or a response from an earlier job generation cannot authorize cleanup. A missing or mismatched checksum keeps the local source. For acceptance tests, download every fixture and compare it to the original.

Local cleanup, remote trash and removal from the catalog are distinct actions. Local mode has no required remote destination; Both keeps local assets; Drive mode permits cache eviction only under an explicit policy. Cleanup applies to an exact verified asset generation, not an entire capture/project. An unbacked original or dependency remains local. A failed, cancelled or unverified upload retains its local source. Loss of account access preserves local captures and queued work.

If a user instead selects a folder managed by Drive for desktop, label the outcome **Saved locally**; filesystem success alone cannot establish remote completion. Google documents [streaming and mirroring](https://support.google.com/drive/answer/13401938?hl=en) as different local/cloud storage behaviors. This is an optional basic route, not a substitute for the direct integration's remote receipt.

## Sharing boundaries

A private upload is private only when effective access supports that claim. Check destination inheritance and account policy; a shared parent can broaden access. The first-release default uses the dedicated restricted app folder. If the account blocks external sharing, display that outcome and preserve the file.

Drive can provide its own viewer and permission-controlled links. A custom branded page with password-protected or expiring public access would require an additional sharing service or another provider. Do not show unsupported controls in the Drive-only experience. Google's [permission reference](https://developers.google.com/workspace/drive/api/reference/rest/v3/permissions) limits native permission expiration to user/group grants; the [sharing guide](https://developers.google.com/workspace/drive/api/guides/manage-sharing) explains inherited and direct access. Removing one grant does not establish that all other access has disappeared.

A future sharing gateway must actually mediate access to a restricted object. A decorative password page placed in front of a publicly accessible Drive link would not enforce the intended restriction. Define lifecycle, availability and cost separately before adding this service.

## Account, queue and privacy contracts added by review

**Account isolation.** Store an opaque account identifier such as Drive's user permission ID with every destination, credential reference, upload job, remote receipt and sharing intent. Verify identity before dispatch and read-back. Switching account or disconnecting pauses the old account's jobs, cancels its future dispatch and invalidates its workers' active generation. Jobs resume only against the same account or after an explicit new copy operation. Never retarget them to whichever account happens to be signed in. Account labels are visible; credentials are not.

**Transactional jobs and cancellation.** Atomically commit the account, pre-generated remote ID, source generation/hash and job state before sending bytes. A worker lease and generation token prevent two workers from dispatching the same logical job. Cancellation invalidates that token before acknowledging the UI. If remote completion arrives afterward, reconcile the owned remote ID and retain the source; do not share it, report success or evict it. Show a remote item as retained/cleanup-needed where appropriate. Never reuse the cancelled job's share intent for an edited export.

**Last-copy eviction.** Acquire a catalog lease for the exact immutable local asset, then verify its still-current remote receipt and download/read-back result immediately before cleanup. A detected changed local generation, changed remote metadata, trash, inaccessible object, account change or loss of connectivity blocks eviction. Delete only the leased cached asset and commit the catalog transition atomically/recoverably. The final remote check and local unlink cannot form an atomic cross-system transaction; external changes after the check can still invalidate the remaining archive. Keep local copies by default, describe the Drive-only cleanup tradeoff, and surface restore/access failures without claiming guaranteed permanent backup.

**Redacted export versus original backup.** The shared file is a flattened sanitized rendering with a separate identity. For text or image redaction, overwrite covered pixels rather than merely layering a translucent shape; strip original previews and sensitive metadata from that rendering. Backups can contain the original sensitive data and require separate opt-in storage. They are never covered by an export's sharing intent. Any broad effective permission on a backup destination pauses the backup until the user changes the destination or explicitly accepts the separate backup exposure. Changes in parent permissions can occur outside the app, so historical restricted status is not a permanent promise.

**Error classification.** Inspect the API error reason as well as HTTP status. On 401, allow one coordinated credential refresh; revoked/expired authorization then pauses for sign-in. Transient rate-limit/5xx/network failures use bounded backoff and server-offset reconciliation. Storage exhaustion pauses for user action; permission/policy failures surface as access errors. Do not restart sessions blindly for every 403. A session 404 triggers identity/account reconciliation before recreating the session with the same committed file ID. A missing quota field is not a measured free-space allowance. Google's [error guide](https://developers.google.com/workspace/drive/api/guides/handle-errors) distinguishes these cases.

**Project restore boundaries.** Validate the manifest and supported schema before publishing restored files. Restore into a new staging directory and enforce configured byte/member/expansion limits. Reject absolute or parent-traversal paths, symbolic links, external file references and duplicate/case-colliding normalized paths. Verify declared sizes and hashes before decoding or committing assets. Partial or rejected restores leave the existing library untouched. Concrete resource limits must be set and tested before archive import is released.

**Authorization lifecycle.** Bind each browser authorization attempt to a one-use state value, PKCE verifier and short lifetime. A loopback receiver binds only the loopback interface and accepts only the expected callback; invalid/replayed attempts do not replace a working account. Coordinate refreshes across workers, retain a previous refresh token if a valid refresh response omits a replacement, and treat token/session URLs as protected data. Release testing must exercise revoked grants, app restart and consent publication status. Google's [desktop guide](https://developers.google.com/identity/protocols/oauth2/native-app) describes callback/state requirements; its [OAuth overview](https://developers.google.com/identity/protocols/oauth2#expiration) documents refresh-token expiry, including the testing-mode lifetime.

## Architecture and build sequence

Use a native menu/shortcut and capture layer, editable image documents, a local catalog/search index, an export pipeline, a durable delivery queue and interchangeable storage providers. Local folder and Google Drive are the first providers. Cloud account and transfer state stay outside image rendering and capture code.

The storage contract must cover destination authorization, finalized-file upload, progress/recovery, remote inspection, download and provider-supported sharing. A provider advertises its actual capabilities; Drive's interface does not inherit password-link controls from a different provider.

Build sequence:

1. Complete a small capture-to-export desktop application.
2. Add local storage choice, a durable queue and direct Drive delivery using the same finalized export.
3. Add searchable history, client presets and editable project backup/restore.
4. Add recording and then advanced editing; make automation and additional providers incremental.

The future implementation backlog is in `cleanshot-drive-build-backlog.md`. It is not a claim of completed implementation.

## Acceptance and pressure testing

| ID | Required result before the feature is accepted |
| --- | --- |
| A01 | On real supported Macs, verify area/window/display pixel dimensions, multiple-display scaling, cancellation, clipboard, drag/save and annotation export. Reopen saved output. |
| A02 | Local mode works with no Google account or network. Verify account identity, destination and manual/automatic upload behavior; disconnect without breaking capture. |
| A03 | Upload PNG, a real recording and a project archive; re-query metadata, download each and compare SHA-256. A local write or HTTP success alone is insufficient. |
| A04 | Interrupt the network and app during transfer and just after server completion. Restart, recover and verify one intended remote item, exact bytes and no lost source. Exercise expired sessions, token revocation, rate limits and quota exhaustion. |
| A05 | Inspect actual permissions after upload/share/revoke. Test restricted links with an unrelated signed-out viewer, a named recipient and a policy-restricted account. Check shared-parent behavior before any private status is shown. |
| A06 | Seed known OCR text/tags/client fixtures. Check exact-match results, edits, deleted items, empty searches and restart persistence; all indexing remains local by default. |
| A07 | Apply two client presets in succession. Verify actual export naming/colors/destination and that an existing item's assigned policy is not silently replaced. |
| A08 | Archive, download and reopen a real authored project; verify editable layers and media dependencies. Corrupt or remove one member and report recovery limits without silently flattening it. |
| A09 | Use local sensitive-text fixtures, review detections and export accepted redactions. Confirm the uploaded rendering contains the redaction; disclose that the retained original may still contain sensitive content. Detection is assistive and does not promise complete coverage. |
| A10 | Verify actual audio/video alignment, capture pauses, preview/export consistency and project reopen on a Mac. Advanced zoom/timeline behavior is accepted only after fixture-based comparison. |
| A11 | Run actual commands against the built app and verify saved output, exit/result status and account/policy behavior. A documented command alone does not pass. |
| A12 | Run the same integrity/recovery fixture suite against another provider; expose only supported sharing functions and preserve the original local catalog. |
| A13 | Queue uploads for account A, start one, then switch to B or disconnect while offline. Verify no A bytes or shares reach B, old workers cannot commit success, and A's source/job remain recoverable. |
| A14 | Lose the create/final-chunk response and expire the upload session. Crash before/after each durable transition. Recover using the committed file ID; verify one intended binary file and exact bytes, or stop with the local source intact if identity cannot be reconciled. |
| A15 | Redact a fixture with a unique secret, upload the sanitized rendering and inspect its pixels, metadata and previews. Verify its sharing grants do not expose the separately stored original/project archive. Repeat with a broadly shared backup parent. |
| A16 | Cancel during final upload completion and inject source/account/remote-trash changes at each observable cleanup checkpoint. Verify detected changes and stale completions block sharing/eviction, Both retains local copies, and unbacked dependencies remain. Test crash recovery around unlink/catalog commit. Document the external-change race after the final remote check rather than promising cross-system atomicity. |
| A17 | Inject separate 401, 403 storage, 403 policy, 403 rate-limit, 404-session, 429 and 5xx outcomes. Verify the intended pause/backoff/reconciliation state and bounded request counts rather than a generic retry loop. |
| A18 | Import traversal, absolute-path, symlink, case-collision, corrupt-size/hash and oversized archives. Verify configured resource limits and that neither files outside staging nor the existing library change. |
| A19 | Exercise browser denial, wrong/replayed state, simultaneous refresh, refresh responses without a new refresh token, revoked authorization and consent testing-mode expiry. Confirm no token/session URI appears in logs, archives or ordinary job metadata. |

Current verified result: product scope, primary-source feasibility and a revised set of proposed acceptance gates. The 19 scenarios are future app acceptance requirements, not passed application tests. Remaining implementation dependencies include a working macOS build/test route, an application-specific Google OAuth client, user sign-in and real upload/read-back tests. None of those runtime or provider gates has passed in this planning/review task.
