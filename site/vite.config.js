import { defineConfig } from 'vite';
import { loadRelease } from './scripts/release.mjs';

const escape = (value) => String(value).replace(/[&<>"']/g, (character) => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[character]));

export default defineConfig(async () => {
  const release = await loadRelease();
  const available = release.status === 'available';
  const slots = {
    action: available ? 'Get ClearCapture for Mac' : 'View macOS release',
    meta: `<span class="hero-release">${available ? `macOS ${escape(release.minimumMacOS)}+ · ${escape(release.architecture)}` : `For macOS ${escape(release.minimumMacOS)}+ · Installer in preparation`}</span>`,
    requirements: `ClearCapture requires macOS ${escape(release.minimumMacOS)} or later.`,
    faq: available
      ? `ClearCapture ${escape(release.version)} is available in the download section for ${escape(release.architecture)} on macOS ${escape(release.minimumMacOS)} or later. ${escape(release.signing)}`
      : 'The macOS installer is being prepared. A verified ClearCapture DMG will appear in the download section when it is available.',
    download: available
      ? `<a class="button button-primary download-button" href="${escape(release.download)}" download>Download ClearCapture ${escape(release.version)}.dmg <span aria-hidden="true">↓</span></a><p class="release-note">macOS ${escape(release.minimumMacOS)}+ · ${escape(release.architecture)} · ${(release.bytes / 1_000_000).toFixed(1)} MB<br>${escape(release.signing)}</p><details class="checksum"><summary>Verify this download</summary><p>SHA-256</p><code>${escape(release.sha256)}</code></details>`
      : '<div class="release-preparing"><span class="release-status"><span class="status-dot"></span>THE MAC APP IS TAKING SHAPE</span><span class="button button-pending" role="status">DMG installer in preparation <span aria-hidden="true">↗</span></span><p class="release-note">The installer is being prepared.<br>Check back here for the macOS download.</p></div>',
  };
  return {
    plugins: [{
      name: 'verified-release-content',
      transformIndexHtml(html) {
        for (const [name, value] of Object.entries(slots)) {
          const marker = `<!-- release-${name} -->`;
          if (html.split(marker).length !== 2) throw new Error(`Expected one ${marker} slot`);
          html = html.replace(marker, () => value);
        }
        return html;
      },
    }],
    build: { sourcemap: false },
  };
});
