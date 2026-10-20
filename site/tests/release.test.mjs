import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';

const validator = await readFile(new URL('../scripts/validate-release.mjs', import.meta.url), 'utf8');
async function run(release, fixture) {
  const root = await mkdtemp(join(tmpdir(), 'clearcapture-release-test-'));
  try {
    await mkdir(join(root, 'scripts')); await mkdir(join(root, 'src')); await mkdir(join(root, 'public/downloads'), { recursive: true });
    await writeFile(join(root, 'scripts/validate-release.mjs'), validator);
    await writeFile(join(root, 'src/release.json'), JSON.stringify(release));
    if (fixture) await writeFile(join(root, 'public/downloads/ClearCapture-test.dmg'), fixture);
    return spawnSync(process.execPath, [join(root, 'scripts/validate-release.mjs')], { encoding: 'utf8' });
  } finally { await rm(root, { recursive: true, force: true }); }
}
const available = { status: 'available', download: '/downloads/ClearCapture-test.dmg', bytes: 1024, sha256: 'a'.repeat(64), architecture: 'test fixture', signing: 'test fixture' };
test('preparation state publishes no installer URL', async () => assert.equal((await run({ status: 'preparing', download: null })).status, 0));
test('preparation state rejects an active installer URL', async () => assert.notEqual((await run({ status: 'preparing', download: available.download })).status, 0));
test('rejects a vendor installer or external download URL', async () => assert.match((await run({ ...available, download: 'https://example.com/CleanShot.dmg' })).stderr, /owned ClearCapture DMG/));
test('rejects a missing installer', async () => assert.notEqual((await run(available)).status, 0));
test('rejects a mismatched file size', async () => assert.match((await run(available, Buffer.alloc(512))).stderr, /size mismatch/));
test('rejects a non-DMG payload', async () => assert.match((await run(available, Buffer.alloc(1024))).stderr, /not a UDIF/));
test('rejects a mismatched hash even when the UDIF marker is present', async () => {
  const fixture = Buffer.alloc(1024); fixture.write('koly', 512);
  assert.match((await run(available, fixture)).stderr, /hash mismatch/);
});

// Made by Sean Digital — www.seanguillermo.com
