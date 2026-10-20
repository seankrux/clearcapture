# ClearCapture website

An original editorial product page built with Vite, semantic HTML, CSS, Lenis and GSAP. Source lives alongside the native application; the website build publishes only `site/dist`, never the research artifacts or native app sources. The Vercel project is `clearcapture` in the Sean Digital team (`seanseo`).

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
```

`REVIEW_BASE_URL` selects another URL, and `REVIEW_OUTPUT` chooses the evidence directory. `PLAYWRIGHT_CHROMIUM_EXECUTABLE` optionally selects an existing test browser. Tests cover five widths, line fitting, overflow, keyboard controls, destination explanations, the release state, WCAG A/AA scanning, JavaScript-disabled content, desktop pinning and reduced-motion teardown. Screenshots and JSON are saved in the evidence directory.

## Installer publication

The committed release manifest is `src/release.json`. While its status is `preparing`, the page emits an explicit preparation state and no DMG link. The UI never points to the original CleanShot research DMG.

After a successful native Mac build and package verification, place the actual ClearCapture DMG in `public/downloads/`, set status to `available`, and fill the exact version, filename, byte size, SHA-256, architecture and signing description from that build. `npm run build` rejects an external/vendor URL, missing file, incorrect size, non-UDIF payload or hash mismatch. The validation is a publication integrity check; it does not establish Apple trust or notarization. Run the native acceptance and release checks separately and disclose development signing accurately.

DMGs are ignored by Git. A deployment containing a DMG must include the verified file in its uploaded static build, or explicitly acquire the same artifact during an authorized build. A Git deployment alone cannot supply an ignored installer. The downloadable file's public bytes must be read back and matched to the built SHA-256 before calling the installer delivered.

## Design and asset ownership

`../design.md` records the concept, palette, type system, seeded review direction and acceptance criteria. The workspace and illustration are original browser artwork, not a captured macOS session. The image/font source and license records are in `public/credits.txt` and `public/fonts/`. Website fonts are locally hosted. There is no analytics SDK or account form.

Motion is progressive: fine-pointer smooth scrolling, a pinnable story on wide screens and a supporting text reveal. Mobile and reduced-motion preferences retain a static reading flow. The marquee has a pause control and does not move when JavaScript is disabled.

Made by Sean Digital — www.seanguillermo.com
