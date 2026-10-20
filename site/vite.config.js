import { defineConfig } from 'vite';
import { readFileSync } from 'node:fs';

const release = JSON.parse(readFileSync(new URL('./src/release.json', import.meta.url), 'utf8'));
const escape = (value) => String(value).replace(/[&<>"']/g, (character) => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[character]));

export default defineConfig({
  plugins: [{
    name: 'verified-release-content',
    transformIndexHtml(html) {
      const available = release.status === 'available';
      const meta = available ? `macOS ${escape(release.minimumMacOS)}+ · ${escape(release.architecture)}` : `For macOS ${escape(release.minimumMacOS)}+ · Installer in preparation`;
      const download = available
        ? `<a class="button button-primary download-button" href="${escape(release.download)}" download>Download ClearCapture ${escape(release.version)}.dmg <span aria-hidden="true">↓</span></a><p class="release-note">macOS ${escape(release.minimumMacOS)}+ · ${escape(release.architecture)} · ${(release.bytes / 1048576).toFixed(1)} MB<br>${escape(release.signing)}</p><details class="checksum"><summary>Verify this download</summary><p>SHA-256</p><code>${escape(release.sha256)}</code></details>`
        : '<div class="release-preparing"><span class="release-status"><span class="status-dot"></span>THE MAC APP IS TAKING SHAPE</span><span class="button button-pending" role="status">DMG installer in preparation <span aria-hidden="true">↗</span></span><p class="release-note">The installer is being prepared.<br>Check back here for the macOS download.</p></div>';
      let output = html.replace('<!-- release-meta -->', `<span class="hero-release">${meta}</span>`).replace('<!-- release-download -->', download);
      if (available) output = output.replace('The macOS installer is being prepared. A verified ClearCapture DMG will appear in the download section when it is available.', `ClearCapture ${escape(release.version)} is available in the download section for ${escape(release.architecture)} on macOS ${escape(release.minimumMacOS)} or later. ${escape(release.signing)}`);
      if (available) output = output.replace('View macOS release</a>', 'Get ClearCapture for Mac</a>');
      return output;
    },
  }],
  build: { sourcemap: false },
});

// Made by Sean Digital — www.seanguillermo.com
