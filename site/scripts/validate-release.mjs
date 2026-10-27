import { loadRelease } from './release.mjs';

const release = await loadRelease();
console.log(release.status === 'available'
  ? `Verified ClearCapture ${release.version} installer: ${release.sha256}`
  : 'Installer in preparation; no DMG link will be published.');
