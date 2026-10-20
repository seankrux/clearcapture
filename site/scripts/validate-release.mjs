import { readFile, stat } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { resolve, sep } from 'node:path';

const release = JSON.parse(await readFile(new URL('../src/release.json', import.meta.url), 'utf8'));
if (!['preparing', 'available'].includes(release.status)) throw new Error('Invalid release status');
if (release.status === 'preparing') {
  if (release.download !== null) throw new Error('An unreleased installer cannot have a download URL');
  console.log('Installer in preparation; no DMG link will be published.');
} else {
  if (!/^\/downloads\/ClearCapture-[\w.-]+\.dmg$/.test(release.download ?? '')) throw new Error('Use an owned ClearCapture DMG');
  if (!/^[a-f0-9]{64}$/.test(release.sha256 ?? '')) throw new Error('Missing valid installer SHA-256');
  if (!release.architecture || !release.signing) throw new Error('Missing architecture or signing details');
  const root = resolve(new URL('../public', import.meta.url).pathname);
  const file = resolve(root, `.${release.download}`);
  if (!file.startsWith(`${root}${sep}`)) throw new Error('Installer path escapes public assets');
  const info = await stat(file);
  if (info.size !== release.bytes || info.size < 512) throw new Error('Installer size mismatch');
  const bytes = await readFile(file);
  if (bytes.subarray(-512, -508).toString() !== 'koly') throw new Error('Installer is not a UDIF disk image');
  if (createHash('sha256').update(bytes).digest('hex') !== release.sha256) throw new Error('Installer hash mismatch');
  console.log(`Verified ClearCapture ${release.version} installer: ${release.sha256}`);
}

// Made by Sean Digital — www.seanguillermo.com
