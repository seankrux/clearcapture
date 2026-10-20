# ClearCapture — a clearer point of view

## Purpose and product truth

An original macOS screenshot app by Sean Digital. The landing page introduces capture, editable annotations, immutable originals and PNG exports, and offers a genuine installer only after the matching native artifact is built and verified. Google Drive means exporting to a selected Google Drive for desktop folder; cloud synchronization is managed by Google Drive. No OCR, recording, global shortcut, direct cloud upload or notarization claims.

## Concept

- Brand essence: clarity.
- Visual tension: monumental editorial typography against precise, compact native controls; warm paper against electric blue.
- Signature moment: a large floating capture workspace with a usable annotation selector that transforms the same visual between arrow, text and opaque redaction examples.
- Technical ambition: fast, lightweight native web interactions; smooth progressive scrolling and restrained transform animation, without a rendering framework or tracking scripts.

## Visual theme

Confident, spacious and tactile. A warm off-white canvas, dark ink typography, blue annotations and a pale-blue product stage. Offset small metadata and numbered steps give the layout an editorial rhythm. The product workspace is a browser-built illustration, clearly captioned as a preview rather than presented as a captured Mac screenshot.

## Color system

| Role | Value | Use |
|---|---|---|
| Canvas | #f8f9f5 | Main page |
| Ink | #172323 | Display and body text |
| Secondary ink | #586462 | Supporting copy |
| Accent | #2151ed | Main actions, annotations, focus |
| Soft blue | #e8eefc | Product stage |
| Border | #dce1da | Light dividers |
| Deep surface | #182b28 | Storage section |
| Soft lime | #d8edab | Storage accents |

Semantic CSS variables own colors, typography, spacing, radii and motion. All meaningful text must meet WCAG AA contrast.

## Typography

Cabinet Grotesk variable is the display and interface family. Instrument Serif italic adds a human note to a small number of key words. Both are locally hosted with their licenses. Fluid headings reach 160–180 px on large screens, while reading copy stays 17–19 px with generous leading. Headings have controlled line breaks and negative tracking. Mobile retains the same hierarchy without horizontal overflow.

## Review refinement

Seed 95 selects editorial split, Cabinet Grotesk, feedback examples/carousel, inline images and a feature marquee. GSAP pins the original-story copy on wide screens and scrubs supporting storage copy; reduced motion and mobile use static reading flow. Feedback is illustrated sample content, not customer testimony.

## Page structure

1. Compact logo/nav, feature and storage anchors, release CTA.
2. Editorial hero: “Say it with a screenshot.” Short value statement and release-aware CTA.
3. Full-width interactive workspace illustration: annotated fictional project, native-inspired chrome, three annotation examples.
4. Three numbered workflow steps: capture, make the point, share the PNG.
5. Asymmetric feature story about keeping originals and editable annotations.
6. Deep green storage chapter with a usable three-choice destination preview: Mac, Drive folder, Both.
7. Download card with exact release status, minimum OS, architecture and signing information when an artifact is available.
8. Native HTML FAQ and a small Sean Digital footer.

## Components and behavior

- Links navigate; buttons change the demo. Every control has a visible keyboard focus ring and at least a 44 px target.
- Annotation selector uses pressed button states and a polite textual status. Sample redaction fully covers fictional sample text; this is a product illustration, not a privacy test.
- Destination selector explains the chosen local export behavior. It does not connect an account or save a setting.
- Motion uses custom cubic-bezier curves and transform/opacity. Lenis is limited to fine pointers, preserves native anchor/keyboard navigation and is removed for reduced-motion preferences.
- Content remains readable without JavaScript. FAQs use native details/summary. No cursor replacement, forced intro, modal signup or invented testimonials.
- Download status has one source of truth. A DMG link is never emitted for a missing artifact. Available downloads include byte size, SHA-256, architecture and release caveats. The page must not link the vendor CleanShot DMG.

## Acceptance

- Public Vercel production URL returns the reviewed page and all assets without authentication.
- Layouts checked at 360, 390, 768, 1440 and 1920 px; no horizontal page overflow or clipped primary actions.
- Annotation and destination controls work by mouse and keyboard; focus, mobile menu, anchors and FAQ work.
- Reduced motion removes animation and smooth scrolling; JavaScript-disabled content remains useful.
- No browser console errors, missing assets or broken internal links; basic accessibility automated scan has no serious/critical findings.
- Lighthouse targets at least 90 performance/accessibility/best-practices/SEO, with measurements reported as lab results.
- DMG download, if produced, is read back from the public endpoint and matches the built SHA-256. Native signing/trust/UI acceptance are reported only when actually run.

Made by Sean Digital — www.seanguillermo.com
