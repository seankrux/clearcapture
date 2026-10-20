# Independent capture app: improvements and optional Google Drive storage

Status: proposed product specification, 20 October 2026. No independent application or Drive adapter has been implemented. The delivered CleanShot X 5.0.1 DMG remains the original vendor application. This specification extends the reconstruction blueprint into an original application design.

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
2. Confirm the account identity. Create a dedicated app folder in My Drive as the initial destination. Changing to an existing folder can follow through an authorized Picker flow; broad Drive enumeration is not required for the first release.
3. Choose exports only, or exports plus versioned editable-project archives. Set manual upload or automatic upload. The initial default is manual upload with restricted access.
4. Capture or edit normally. Save locally, enqueue the selected finalized file, then show upload progress and outcome.
5. Offer **Open in Drive**, **Copy Drive link**, **Share**, **Retry** and **Remove local copy** only when each action is supported by the current state. Copying a restricted link does not grant recipients access.
6. Share explicitly with named people or, if permitted by the account, anyone with the link. Re-read effective access before reporting success. The upload step itself does not create public access.

Keep product labels clear: **Waiting for connection**, **Uploading**, **Checking upload**, **Uploaded**, **Needs sign-in**, **Storage full**, and **Needs attention**. Detailed diagnostics belong in a support view.

## Drive implementation choices

Use the Drive API directly so Google Drive for desktop is optional. Google's narrow `drive.file` scope covers files the app creates or the user authorizes; it does not grant arbitrary access to the entire Drive. Use the installed-app OAuth flow with PKCE. Store long-lived credentials in macOS Keychain, separate from capture archives and diagnostics. The app needs its own OAuth client configuration and release verification work. These choices are grounded in Google's [scope guide](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) and [desktop authorization guide](https://developers.google.com/identity/protocols/oauth2/native-app).

Use resumable uploads for videos and interrupted transfers. Persist an opaque job identifier, pinned local file generation, remote file identity and acknowledged transfer position. Query the server's confirmed offset after an ambiguous interruption. Expired sessions restart from the same pinned source, with reconciliation before another file is created. Google's [upload guide](https://developers.google.com/workspace/drive/api/guides/manage-uploads) describes these mechanisms. Bounded retry, backoff and a pause state are application requirements, not promises of uninterrupted connectivity.

The storage budget is the connected account's available capacity. Query the applicable quota information and handle provider errors without inventing an unlimited allowance. Drive exposes account storage information through [about](https://developers.google.com/workspace/drive/api/reference/rest/v3/about). A storage plan may have its own cost; the application does not need to impose an additional storage subscription for this design.

## Data integrity and local storage

Separate the source capture, editable project, flattened export, upload job and remote receipt. The local catalog stores relationships and OCR/search data. Do not put its live database or an open editable project into a synchronized folder.

Upload a frozen export or project archive. Each edited version gets its own version identity; its queue job cannot silently switch to different bytes halfway through a transfer. A project archive includes a versioned manifest, media dependencies and checksums. PNG/JPEG and MP4/GIF remain ordinary exports. Compatibility with CleanShot's proprietary project formats is a separate, unverified investigation.

Reconcile ambiguous completion using the persisted remote identity or app metadata before retrying creation. Equal filenames are not sufficient identity. After upload, re-read remote file identity, size and available binary checksums. Drive's [file resource](https://developers.google.com/workspace/drive/api/reference/rest/v3/files) documents these fields. A missing or mismatched checksum prevents automatic removal of the last local copy; download and compare when needed. For acceptance tests, download the uploaded fixture and match its SHA-256 to the original.

Local cleanup, remote trash and removal from the catalog are distinct actions. Drive mode can evict a verified cached export under the user's policy. A failed, cancelled or unverified upload retains its local source. Loss of account access preserves local captures and queued work.

If a user instead selects a folder managed by Drive for desktop, label the outcome **Saved locally**; filesystem success alone cannot establish remote completion. Google documents [streaming and mirroring](https://support.google.com/drive/answer/13401938?hl=en) as different local/cloud storage behaviors. This is an optional basic route, not a substitute for the direct integration's remote receipt.

## Sharing boundaries

A private upload is private only when effective access supports that claim. Check destination inheritance and account policy; a shared parent can broaden access. The first-release default uses the dedicated restricted app folder. If the account blocks external sharing, display that outcome and preserve the file.

Drive can provide its own viewer and permission-controlled links. A custom branded page with password-protected or expiring public access would require an additional sharing service or another provider. Do not show unsupported controls in the Drive-only experience. Google's [permission reference](https://developers.google.com/workspace/drive/api/reference/rest/v3/permissions) limits native permission expiration to user/group grants; the [sharing guide](https://developers.google.com/workspace/drive/api/guides/manage-sharing) explains inherited and direct access. Removing one grant does not establish that all other access has disappeared.

A future sharing gateway must actually mediate access to a restricted object. A decorative password page placed in front of a publicly accessible Drive link would not enforce the intended restriction. Define lifecycle, availability and cost separately before adding this service.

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

Current verified result: product scope, primary-source feasibility and proposed acceptance gates. Remaining implementation dependencies include a working macOS build/test route, an application-specific Google OAuth client, user sign-in and real upload/read-back tests. None of those runtime or provider gates has passed in this planning task.
