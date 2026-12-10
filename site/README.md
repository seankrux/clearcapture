# ClearCapture website

The [ClearCapture website](https://seankrux-clearcapture.seanllms.workers.dev/) is hosted on Cloudflare Workers. It is an original editorial product page built with Vite, semantic HTML, CSS, Lenis and GSAP. Source lives alongside the native application; the website build publishes only `site/dist`, never the research artifacts or native app sources.

## Develop and verify

Requires Node 22.12+ or Node 24 and npm. Use the committed lockfile:

```bash
npm ci
npm run dev
npm test
npm run build
npm run preview -- --port 4178
```

For browser checks, install Chromium through Playwright once and run against the preview server:

```bash
npx playwright install chromium
npm run test:browser
npm run test:release-browser
```

`npm run test:release-browser` builds isolated copies for a preparing state and a synthetic available state, then runs the full suite against each. It requires the same installed dependencies and Chromium, never alters `src/release.json` and removes its temporary installer after the run.

`REVIEW_BASE_URL` selects another URL, and `REVIEW_OUTPUT` chooses the evidence directory. `PLAYWRIGHT_CHROMIUM_EXECUTABLE` optionally selects an existing test browser. Tests cover five widths, line fitting, overflow, keyboard controls, destination explanations, the expected release state, WCAG A/AA scanning, desktop pinning and reduced-motion teardown. At 390 and 1440 pixels they also disable JavaScript, block the module and remove a destination target to check the static fallback. `REVIEW_RELEASE_MANIFEST` selects an explicit expected manifest for a separately built release; by default the suite reads `src/release.json`. Available-state checks retrieve the installer over HTTP and compare its size and SHA-256 with that manifest. Screenshots and JSON are saved in the evidence directory.

## Installer publication

The committed release manifest is `src/release.json`. While its status is `preparing`, the page emits an explicit preparation state and no DMG link. The UI never points to the original CleanShot research DMG.

After a successful native Mac build and package verification, place the actual ClearCapture DMG in `public/downloads/`, set status to `available`, and fill the exact version, filename, byte size, SHA-256, architecture and signing description from that build. `npm run build` and direct `vite build` share the same validator. They require bounded numeric versions, macOS 14 or later, a version-matching owned filename, bounded single-line architecture/signing descriptions, an exact safe-integer byte count and a lowercase SHA-256. They reject external/vendor URLs, missing or symlinked files, incorrect sizes, non-UDIF payloads and hash mismatches. A preparing manifest must keep all installer fields null. The validation is a publication integrity check; it does not establish Apple trust or notarization. Run the native acceptance and release checks separately and disclose development signing accurately.

DMGs are ignored by Git. A deployment containing a DMG must include the verified file in its uploaded static build, or explicitly acquire the same artifact during an authorized build. A Git deployment alone cannot supply an ignored installer. The downloadable file's public bytes must be read back and matched to the built SHA-256 before calling the installer delivered. Synthetic marker fixtures used by the tests are publication regressions only. They are never release artifacts. `llms.txt` links to current installer availability rather than duplicating release state.

## Design and asset ownership

`../design.md` records the concept, palette, type system, seeded review direction and acceptance criteria. The workspace and illustration are original browser artwork, not a captured macOS session. The image/font source and license records are in `public/credits.txt` and `public/fonts/`. Website fonts are locally hosted. There is no analytics SDK or account form.

Destination explanations are static HTML. Their controls stay hidden and disabled until all targets and listeners are ready. If JavaScript is unavailable or the module fails, all three explanations remain readable.

Motion is progressive: fine-pointer smooth scrolling, a pinnable story on wide screens and a supporting text reveal. Mobile and reduced-motion preferences retain a static reading flow. The marquee has a pause control and does not move when JavaScript is disabled.

Made by Sean Digital — www.seanguillermo.com

## Personal Cloudflare deployment

`npm run deploy:cloudflare` builds the validated site and deploys Worker `seankrux-clearcapture` in account `7a7a08127b6d6744c838413b4473ecf1`. The Cloudflare GitHub workflow validates pull requests and deploys `main` using the repository secret `CLOUDFLARE_API_TOKEN`. Public URL: https://seankrux-clearcapture.seanllms.workers.dev. The Sean Digital team (`seanseo`) retains its Vercel project `clearcapture` with Git deployment disabled.

Cloudflare release verification ran the existing browser review against the live Worker: 72 checks passed, zero failed, including responsive layouts, release-state accuracy, accessibility, and motion. The static asset router serves the bundled 404 page for unknown paths.
