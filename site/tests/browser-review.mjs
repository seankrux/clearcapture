import { chromium, expect } from '@playwright/test';
import AxeBuilder from '@axe-core/playwright';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { resolve } from 'node:path';

const baseURL = (process.env.REVIEW_BASE_URL || 'http://127.0.0.1:4178').replace(/\/$/, '');
const output = resolve(process.env.REVIEW_OUTPUT || './review-evidence');
const release = JSON.parse(await readFile(process.env.REVIEW_RELEASE_MANIFEST || new URL('../src/release.json', import.meta.url), 'utf8'));
if (!['preparing', 'available'].includes(release.status)) throw new Error('Explicit expected release state is required');
await mkdir(output, { recursive: true });
const launch = { headless: true };
if (process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE) launch.executablePath = process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE;
if (process.env.PLAYWRIGHT_NO_SANDBOX === '1') launch.args = ['--no-sandbox'];
const browser = await chromium.launch(launch);
const checks = [];
const metrics = [];
const motionSnapshots = [];
async function check(name, operation) {
  try { await operation(); checks.push({ name, passed: true }); }
  catch (error) { checks.push({ name, passed: false, error: error.message }); }
}
try {
for (const width of [360, 390, 768, 1440, 1920]) {
  const context = await browser.newContext({ viewport: { width, height: 1000 }, reducedMotion: 'reduce' });
  const page = await context.newPage();
  page.setDefaultTimeout(6000);
  const errors = [];
  const missing = [];
  page.on('pageerror', (error) => errors.push(error.message));
  page.on('console', (message) => { if (message.type() === 'error') errors.push(message.text()); });
  page.on('response', (response) => { if (response.status() >= 400) missing.push({ url: response.url(), status: response.status() }); });
  await page.goto(baseURL, { waitUntil: 'networkidle' });
  await page.evaluate(() => document.fonts.ready);
  const layout = await page.evaluate(() => {
    const heading = document.querySelector('h1');
    const box = heading.getBoundingClientRect();
    return {
      overflow: document.documentElement.scrollWidth - innerWidth,
      headingWidth: box.width,
      lineWidths: [...document.querySelectorAll('.hero-line')].map((element) => { const range = document.createRange(); range.selectNodeContents(element); return range.getBoundingClientRect().width; }),
      dense: getComputedStyle(document.querySelector('.workflow-grid')).gridAutoFlow,
      smallButtons: [...document.querySelectorAll('button')].filter((button) => button.getClientRects().length).filter((button) => { const r = button.getBoundingClientRect(); return r.width < 43.9 || r.height < 43.9; }).map((button) => button.getAttribute('aria-label') || button.textContent),
    };
  });
  metrics.push({ width, ...layout });
  await check(`${width}: no horizontal page overflow`, () => expect(layout.overflow).toBe(0));
  await check(`${width}: headline fits two controlled lines`, () => { expect(layout.lineWidths).toHaveLength(2); for (const line of layout.lineWidths) expect(line).toBeLessThanOrEqual(layout.headingWidth + 1); });
  await check(`${width}: dense three-item workflow grid`, async () => { expect(layout.dense).toContain('dense'); await expect(page.locator('.workflow-item')).toHaveCount(3); });
  await check(`${width}: visible buttons have 44 px targets`, () => expect(layout.smallButtons).toEqual([]));
  await check(`${width}: annotation selection and keyboard activation`, async () => {
    await page.getByRole('button', { name: 'Preview text annotation', exact: true }).click();
    await expect(page.locator('.capture-sheet')).toHaveAttribute('data-annotation', 'text');
    await page.getByRole('button', { name: 'Preview redaction', exact: true }).focus();
    await page.keyboard.press('Space');
    await expect(page.locator('.capture-sheet')).toHaveAttribute('data-annotation', 'redact');
    await expect(page.locator('#annotation-status')).toContainText('Cover the private details');
    await expect(page.locator('[data-tool][aria-pressed=true]')).toHaveCount(1);
  });
  await check(`${width}: storage selector changes its explanation`, async () => {
    await page.getByRole('button', { name: 'The best of both', exact: true }).focus();
    await page.keyboard.press('Enter');
    await expect(page.locator('.destination-panel:not([hidden]) p')).toContainText('Each local save is checked separately');
    await page.getByRole('button', { name: 'On this Mac', exact: true }).focus();
    await page.keyboard.press('Space');
    await expect(page.locator('.destination-panel:not([hidden]) p')).toContainText('local ClearCapture library');
    await page.getByRole('button', { name: 'Google Drive folder', exact: true }).click();
    await expect(page.locator('[data-destination][aria-pressed=true]')).toHaveCount(1);
  });
  await check(`${width}: FAQ works by keyboard`, async () => {
    const summary = page.locator('.faq-list summary').first();
    await summary.focus(); await page.keyboard.press('Enter');
    await expect(page.locator('.faq-list details').first()).toHaveAttribute('open', '');
    await expect(page.locator('.faq-list details').first().locator('p')).toBeVisible();
    await page.keyboard.press('Enter');
  });
  await check(`${width}: release state has no false installer link`, async () => {
    await expect(page.locator('.hero-release')).toContainText(`macOS ${release.minimumMacOS}+`);
    if (release.status === 'available') {
      await expect(page.locator('.release-preparing')).toHaveCount(0);
      const download = page.locator('a[href$=".dmg"]');
      await expect(download).toHaveCount(1);
      await expect(download).toHaveAttribute('href', release.download);
      await expect(download).toHaveAttribute('download', '');
      await expect(download).toContainText(`ClearCapture ${release.version}.dmg`);
      await page.locator('.checksum summary').click();
      await expect(page.locator('.checksum code')).toHaveText(release.sha256);
      await expect(page.locator('#release-faq')).toContainText(`ClearCapture ${release.version} is available`);
      await expect(page.locator('.download-copy .release-note')).toContainText(release.signing);
    } else {
      await expect(page.locator('.release-preparing')).toBeVisible();
      await expect(page.locator('a[href$=".dmg"]')).toHaveCount(0);
      await expect(page.locator('#release-faq')).toContainText('installer is being prepared');
    }
    expect(await page.content()).not.toMatch(/(?:macOS |ClearCapture )undefined/);
    expect(await page.content()).not.toContain('CleanShot-X-5.0.1');
  });
  if (width <= 760) {
    await check(`${width}: mobile menu opens and closes with Escape`, async () => {
      await page.getByRole('button', { name: 'Open navigation', exact: true }).click();
      await expect(page.locator('#mobile-nav')).toBeVisible();
      await page.keyboard.press('Escape');
      await expect(page.locator('#mobile-nav')).toBeHidden();
      await expect(page.getByRole('button', { name: 'Open navigation', exact: true })).toBeFocused();
    });
    await check(`${width}: mobile menu closes when Tab leaves the header`, async () => {
      const toggle = page.locator('.menu-toggle');
      const nav = page.locator('#mobile-nav');
      const links = nav.getByRole('link');
      await toggle.press('Enter');
      try {
        await links.first().focus();
        await page.keyboard.press('Tab');
        await expect(links.nth(1)).toBeFocused();
        await expect(nav).toBeVisible();
        await links.last().focus();
        await page.keyboard.press('Tab');
        await expect(page.locator('.hero-action a')).toBeFocused();
        expect(await nav.isVisible()).toBe(false);
        expect(await toggle.getAttribute('aria-expanded')).toBe('false');
      } finally {
        if (await nav.isVisible()) await page.keyboard.press('Escape');
      }
    });
    await check(`${width}: mobile download navigation works`, async () => {
      await page.getByRole('button', { name: 'Open navigation', exact: true }).click();
      await page.locator('#mobile-nav').getByRole('link', { name: 'macOS download', exact: true }).click();
      await expect(page).toHaveURL(/#download$/);
      await expect(page.locator('#mobile-nav')).toBeHidden();
    });
  } else {
    await check(`${width}: feedback carousel cycles annotation examples`, async () => {
      await page.getByRole('button', { name: 'Next feedback example', exact: true }).click();
      await expect(page.locator('.capture-sheet')).toHaveAttribute('data-annotation', 'arrow');
      await page.getByRole('button', { name: 'Previous feedback example', exact: true }).click();
      await expect(page.locator('.capture-sheet')).toHaveAttribute('data-annotation', 'redact');
    });
  }
  await check(`${width}: marquee can be paused`, async () => {
    await page.getByRole('button', { name: 'Pause moving feature text', exact: true }).click();
    await expect(page.getByRole('button', { name: 'Resume moving feature text', exact: true })).toHaveAttribute('aria-pressed', 'true');
  });
  await page.locator('[data-tool="arrow"]').click();
  await page.evaluate(() => window.scrollTo(0, 0));
  await page.screenshot({ path: `${output}/desktop-${width}.png`, fullPage: true });
  if (width === 1440 || width === 390) {
    await page.screenshot({ path: `${output}/hero-${width}.png` });
    const accessibility = await new AxeBuilder({ page }).withTags(['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa']).analyze();
    await writeFile(`${output}/axe-${width}.json`, JSON.stringify(accessibility, null, 2));
    await check(`${width}: automated WCAG A/AA scan`, () => expect(accessibility.violations.map(({ id, impact, nodes }) => ({ id, impact, nodes: nodes.map((node) => node.target) }))).toEqual([]));
  }
  await check(`${width}: no page errors or failed asset responses`, () => { expect(errors).toEqual([]); expect(missing).toEqual([]); });
  await context.close();
}

for (const width of [390, 1440]) {
  for (const fallback of ['JavaScript disabled', 'module blocked', 'invalid destination target']) {
    const context = await browser.newContext({ viewport: { width, height: 1000 }, javaScriptEnabled: fallback !== 'JavaScript disabled', reducedMotion: 'reduce' });
    const plain = await context.newPage();
    if (fallback === 'module blocked') await plain.route('**/*.js', (route) => route.abort());
    if (fallback === 'invalid destination target') await plain.route(`${baseURL}/`, async (route) => {
      const response = await route.fetch();
      const body = (await response.text()).replace('id="destination-both"', 'id="destination-unavailable"');
      await route.fulfill({ response, body });
    });
    await plain.goto(baseURL, { waitUntil: 'networkidle' });
    await check(`${width}: ${fallback} retains static storage explanations without dead choices`, async () => {
      await expect(plain.locator('.destination-options')).toBeHidden();
      await expect(plain.locator('[data-destination]:enabled')).toHaveCount(0);
      for (const key of ['local', 'drive', 'both']) await expect(plain.locator(`[data-destination-panel="${key}"]`)).toBeVisible();
      await expect(plain.locator('[data-destination-panel="local"]')).toContainText('local ClearCapture library');
      await expect(plain.locator('[data-destination-panel="drive"]')).toContainText('Google Drive handles synchronization');
      await expect(plain.locator('[data-destination-panel="both"]')).toContainText('Each local save is checked separately');
      expect(await plain.evaluate(() => document.documentElement.scrollWidth - innerWidth)).toBe(0);
    });
    if (fallback !== 'invalid destination target') await check(`${width}: ${fallback} retains content, navigation and native FAQ`, async () => {
      await expect(plain.locator('h1')).toBeVisible();
      await expect(plain.getByRole('link', { name: 'The good stuff', exact: true })).toBeVisible();
      await plain.locator('.faq-list summary').first().click();
      await expect(plain.locator('.faq-list details').first().locator('p')).toBeVisible();
      expect(await plain.locator('.marquee-track').evaluate((element) => getComputedStyle(element).animationName)).toBe('none');
    });
    await plain.locator('.storage-card').screenshot({ path: `${output}/storage-${fallback.replaceAll(' ', '-')}-${width}.png` });
    await context.close();
  }
}
const publication = await browser.newContext();
await check('machine-readable product copy links current availability without duplicated release state', async () => {
  const response = await publication.request.get(`${baseURL}/llms.txt`);
  expect(response.ok()).toBe(true);
  const text = await response.text();
  expect(text).toContain('https://seankrux-clearcapture.seanllms.workers.dev/#download');
  expect(text).toContain('Current installer availability');
  expect(text).not.toMatch(/installer is in preparation|No downloadable ClearCapture|macOS \d/i);
});
if (release.status === 'available') await check('available installer HTTP bytes match the explicit fixture manifest', async () => {
  const response = await publication.request.get(new URL(release.download, baseURL).href);
  expect(response.status()).toBe(200);
  const bytes = await response.body();
  expect(bytes.length).toBe(release.bytes);
  expect(createHash('sha256').update(bytes).digest('hex')).toBe(release.sha256);
});
await publication.close();

const animated = await browser.newPage({ viewport: { width: 1440, height: 1000 }, reducedMotion: 'no-preference' });
await animated.goto(baseURL, { waitUntil: 'networkidle' });
await animated.evaluate(() => document.fonts.ready);
await check('Desktop motion: original story pins during its gallery', async () => {
  await animated.evaluate(() => { const element = document.querySelector('.originals'); const top = element.getBoundingClientRect().top + scrollY; window.scrollTo(0, (top - 110 + top + element.offsetHeight - innerHeight + 80) / 2); });
  await expect(animated.locator('.original-copy')).toHaveCSS('position', 'fixed');
  await expect(animated.locator('.original-copy')).toHaveCSS('opacity', '1');
  await expect(animated.locator('.original-art')).toHaveCSS('opacity', '1');
  await animated.screenshot({ path: `${output}/motion-pinned.png` });
});
await check('Reduced motion: pinning and animated text are reverted', async () => {
  const snapshot = () => animated.evaluate(() => ({
    time: performance.now(),
    reduced: matchMedia('(prefers-reduced-motion: reduce)').matches,
    wideMotion: matchMedia('(min-width: 1101px) and (prefers-reduced-motion: no-preference)').matches,
    position: getComputedStyle(document.querySelector('.original-copy')).position,
    inline: document.querySelector('.original-copy').getAttribute('style') || '',
    pinSpacers: document.querySelectorAll('.pin-spacer').length,
    scrubOpacity: getComputedStyle(document.querySelector('.scrub-word')).opacity,
    marqueeAnimation: getComputedStyle(document.querySelector('.marquee-track')).animationName,
  }));
  motionSnapshots.push({ phase: 'before preference change', ...await snapshot() });
  await animated.emulateMedia({ reducedMotion: 'reduce' });
  await expect.poll(async () => {
    const { time, ...state } = await snapshot();
    motionSnapshots.push({ phase: 'waiting for teardown', time, ...state });
    return state;
  }, { timeout: 15000, message: 'Reduced motion must remove the pin, spacer and inline motion styles' }).toEqual({
    reduced: true, wideMotion: false, position: 'static', inline: '', pinSpacers: 0, scrubOpacity: '1', marqueeAnimation: 'none',
  });
});
await animated.close();
} catch (error) {
  checks.push({ name: 'Browser review completion', passed: false, error: error.stack });
} finally { await browser.close(); }
const report = { baseURL, expectedRelease: release, timestamp: new Date().toISOString(), browser: 'Chromium', checks, metrics, motionSnapshots, passed: checks.filter((check) => check.passed).length, failed: checks.filter((check) => !check.passed).length };
await writeFile(`${output}/browser-review.json`, JSON.stringify(report, null, 2));
console.log(JSON.stringify({ passed: report.passed, failed: report.failed, failures: checks.filter((check) => !check.passed) }, null, 2));
if (report.failed) process.exitCode = 1;

// Made by Sean Digital — www.seanguillermo.com
