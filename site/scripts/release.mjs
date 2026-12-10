import { readFile, readdir, lstat, realpath, open } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const assetFields = ['download', 'sha256', 'bytes', 'architecture', 'signing'];
const versionPattern = /^(?:0|[1-9]\d{0,4})(?:\.(?:0|[1-9]\d{0,4})){1,3}$/;
const systemPattern = /^(?:0|[1-9]\d{0,4})(?:\.(?:0|[1-9]\d{0,4})){0,2}$/;

function boundedLine(value, limit) {
  return typeof value === 'string' && value === value.trim() && value.length > 0
    && value.length <= limit && !/[\p{Cc}\p{Cf}\u2028\u2029]/u.test(value);
}

export async function loadRelease({
  manifest = fileURLToPath(new URL('../src/release.json', import.meta.url)),
  publicDirectory = fileURLToPath(new URL('../public', import.meta.url)),
} = {}) {
  const release = JSON.parse(await readFile(manifest, 'utf8'));
  if (!release || Array.isArray(release) || typeof release !== 'object'
      || !['preparing', 'available'].includes(release.status)) throw new Error('Invalid release status');
  if (typeof release.version !== 'string' || !versionPattern.test(release.version)) throw new Error('Invalid release version');
  if (typeof release.minimumMacOS !== 'string' || !systemPattern.test(release.minimumMacOS)
      || Number(release.minimumMacOS.split('.')[0]) < 14) throw new Error('Invalid minimum macOS version');
  if (release.status === 'preparing') {
    if (assetFields.some((field) => release[field] !== null)) throw new Error('An unreleased installer cannot have active asset metadata');
    const downloads = resolve(publicDirectory, 'downloads');
    const staged = await readdir(downloads, { recursive: true }).catch((error) => {
      if (error.code !== 'ENOENT' || error.path !== downloads) throw error;
      return [];
    });
    const installer = staged.find((name) => name.toLowerCase().endsWith('.dmg'));
    if (installer) {
      const relativePath = installer.split(sep).join('/');
      throw new Error(`Release is preparing. Move ${JSON.stringify(relativePath)} out of public/downloads before building.`);
    }
    return release;
  }
  if (release.download !== `/downloads/ClearCapture-${release.version}.dmg`) throw new Error('Use an owned ClearCapture DMG matching the release version');
  if (typeof release.sha256 !== 'string' || !/^[a-f0-9]{64}$/.test(release.sha256)) throw new Error('Missing valid installer SHA-256');
  if (!Number.isSafeInteger(release.bytes) || release.bytes < 512) throw new Error('Invalid installer byte size');
  if (!boundedLine(release.architecture, 80) || !boundedLine(release.signing, 240)) throw new Error('Invalid architecture or signing details');

  const root = await realpath(publicDirectory);
  const file = resolve(root, `.${release.download}`);
  if (!file.startsWith(`${root}${sep}`)) throw new Error('Installer path escapes public assets');
  const info = await lstat(file);
  if (!info.isFile() || info.isSymbolicLink() || await realpath(file) !== file) throw new Error('Installer must be a regular file without symbolic links');
  if (info.size !== release.bytes) throw new Error('Installer size mismatch');
  const handle = await open(file, 'r');
  try {
    const trailer = Buffer.alloc(512);
    const { bytesRead } = await handle.read(trailer, 0, trailer.length, info.size - trailer.length);
    if (bytesRead !== trailer.length || trailer.subarray(0, 4).toString('ascii') !== 'koly') throw new Error('Installer is not a UDIF disk image');
    const hash = createHash('sha256');
    for await (const chunk of handle.createReadStream({ start: 0, autoClose: false })) hash.update(chunk);
    if (hash.digest('hex') !== release.sha256) throw new Error('Installer hash mismatch');
  } finally { await handle.close(); }
  return release;
}
