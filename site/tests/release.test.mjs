import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, readFile, writeFile, rm, symlink } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { loadRelease } from '../scripts/release.mjs';

const fixture = Buffer.alloc(1024);
fixture.write('koly', fixture.length - 512);
const preparing = { status: 'preparing', version: '0.1.0', minimumMacOS: '14', download: null, bytes: null, sha256: null, architecture: null, signing: null };
const available = { ...preparing, status: 'available', download: '/downloads/ClearCapture-0.1.0.dmg', bytes: fixture.length, sha256: createHash('sha256').update(fixture).digest('hex'), architecture: 'Synthetic fixture only', signing: 'Synthetic fixture, no Apple trust claim' };

async function withRelease(release, operation, { bytes = fixture, link = false } = {}) {
  const root = await mkdtemp(join(tmpdir(), 'clearcapture-release-test-'));
  try {
    await mkdir(join(root, 'public/downloads'), { recursive: true });
    const manifest = join(root, 'release.json');
    const asset = join(root, 'public/downloads/ClearCapture-0.1.0.dmg');
    await writeFile(manifest, JSON.stringify(release));
    if (bytes) {
      await writeFile(link ? join(root, 'payload.dmg') : asset, bytes);
      if (link) await symlink(join(root, 'payload.dmg'), asset);
    }
    return await operation({ root, manifest, publicDirectory: join(root, 'public'), asset });
  } finally { await rm(root, { recursive: true, force: true }); }
}
async function rejects(release, message, options) {
  await withRelease(release, (paths) => assert.rejects(loadRelease(paths), message), options);
}

test('preparing release accepts complete common metadata and no asset claims', async () => {
  await withRelease(preparing, async (paths) => assert.deepEqual(await loadRelease(paths), preparing));
});
test('available synthetic fixture passes byte, UDIF marker and hash checks', async () => {
  await withRelease(available, async (paths) => assert.deepEqual(await loadRelease(paths), available));
});
test('both states reject missing or malformed version metadata', async () => {
  for (const status of ['preparing', 'available']) {
    for (const version of [undefined, null, 1, '', '1', '0.1.0\n', '1.0-beta', '01.0', '1.'.repeat(40)]) {
      await rejects({ ...(status === 'available' ? available : preparing), version }, /Invalid release version/);
    }
  }
});
test('both states require a bounded supported minimum macOS version', async () => {
  for (const status of ['preparing', 'available']) {
    for (const minimumMacOS of [undefined, null, 14, '', '13.9', '14+', '14\n', '14.0.0.0', '00014']) {
      await rejects({ ...(status === 'available' ? available : preparing), minimumMacOS }, /Invalid minimum macOS/);
    }
  }
});
test('valid supported dotted versions remain publishable', async () => {
  for (const [version, minimumMacOS] of [['1.2', '14.7.1'], ['10.20.30.40', '15'], ['0.1.0', '16.2']]) {
    await withRelease({ ...preparing, version, minimumMacOS }, async (paths) => assert.equal((await loadRelease(paths)).version, version));
  }
});
test('malformed release JSON identifies its manifest and preserves the parser error', async () => {
  await withRelease(preparing, async (paths) => {
    await writeFile(paths.manifest, '{');
    await assert.rejects(loadRelease(paths), (error) => {
      assert.equal(error.message, `Invalid release JSON in ${paths.manifest}`);
      assert.ok(error.cause instanceof SyntaxError);
      return true;
    });
  });
});

test('rejects invalid release state or root data', async () => {
  for (const value of [null, [], {}, { ...preparing, status: 'released' }]) await rejects(value, /Invalid release status/);
});
test('preparing release rejects every active or omitted asset claim', async () => {
  for (const field of ['download', 'bytes', 'sha256', 'architecture', 'signing']) {
    await rejects({ ...preparing, [field]: available[field] }, /active asset metadata/);
    const incomplete = { ...preparing }; delete incomplete[field];
    await rejects(incomplete, /active asset metadata/);
  }
});
test('download must be the owned local filename matching the release version', async () => {
  for (const download of [undefined, 'https://example.com/CleanShot.dmg', '/downloads/ClearCapture-other.dmg', '/downloads/../ClearCapture-0.1.0.dmg', '/downloads/ClearCapture-0.1.0.dmg?x=1']) {
    await rejects({ ...available, download }, /owned ClearCapture DMG matching/);
  }
});
test('rejects a missing installer', async () => rejects(available, /ENOENT/, { bytes: null }));
test('rejects a symlinked installer even when its bytes match', async () => rejects(available, /regular file without symbolic links/, { link: true }));
test('rejects an installer reached through a symlinked downloads directory', async () => {
  await withRelease(available, async (paths) => {
    await rm(join(paths.root, 'public/downloads'), { recursive: true });
    await mkdir(join(paths.root, 'elsewhere'));
    await writeFile(join(paths.root, 'elsewhere/ClearCapture-0.1.0.dmg'), fixture);
    await symlink(join(paths.root, 'elsewhere'), join(paths.root, 'public/downloads'));
    await assert.rejects(loadRelease(paths), /regular file without symbolic links/);
  });
});
test('rejects a directory in place of the installer', async () => {
  await withRelease(available, async (paths) => {
    await rm(paths.asset);
    await mkdir(paths.asset);
    await assert.rejects(loadRelease(paths), /regular file/);
  });
});
test('installer byte count must be a safe positive integer and match disk bytes', async () => {
  for (const bytes of [null, '1024', 0, 511, 1024.5, Number.MAX_SAFE_INTEGER + 1]) {
    await rejects({ ...available, bytes }, /Invalid installer byte size/);
  }
  await rejects({ ...available, bytes: fixture.length + 1 }, /size mismatch/);
});
test('installer architecture and signing descriptions are bounded single lines', async () => {
  for (const field of ['architecture', 'signing']) {
    for (const value of [undefined, null, {}, 42, '', ' ', ' arm64', 'arm64\n', 'one\ntwo', 'a\u2028b', 'x'.repeat(241)]) {
      await rejects({ ...available, [field]: value }, /architecture or signing/);
    }
  }
});
test('installer SHA-256 is exact lowercase hex and matches the bytes', async () => {
  for (const sha256 of [undefined, 1, 'a'.repeat(63), 'A'.repeat(64)]) await rejects({ ...available, sha256 }, /valid installer SHA-256/);
  await rejects({ ...available, sha256: 'a'.repeat(64) }, /hash mismatch/);
});
test('rejects a non-UDIF payload', async () => rejects(available, /not a UDIF/, { bytes: Buffer.alloc(fixture.length) }));
test('CLI imports the same validator and rejects malformed metadata', async () => {
  await withRelease({ ...available, version: undefined }, async ({ root, manifest }) => {
    await mkdir(join(root, 'scripts'));
    await mkdir(join(root, 'src'));
    for (const file of ['release.mjs', 'validate-release.mjs']) {
      await writeFile(join(root, 'scripts', file), await readFile(new URL(`../scripts/${file}`, import.meta.url)));
    }
    await writeFile(join(root, 'src/release.json'), await readFile(manifest));
    const result = spawnSync(process.execPath, [join(root, 'scripts/validate-release.mjs')], { encoding: 'utf8' });
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /Invalid release version/);
  });
});
test('direct Vite build cannot bypass release validation', async () => {
  await withRelease({ ...available, minimumMacOS: undefined }, async ({ root, manifest }) => {
    await mkdir(join(root, 'scripts'));
    await mkdir(join(root, 'src'));
    await writeFile(join(root, 'package.json'), '{"type":"module"}');
    await writeFile(join(root, 'vite.config.js'), await readFile(new URL('../vite.config.js', import.meta.url)));
    await writeFile(join(root, 'scripts/release.mjs'), await readFile(new URL('../scripts/release.mjs', import.meta.url)));
    await writeFile(join(root, 'src/release.json'), await readFile(manifest));
    await symlink(new URL('../node_modules', import.meta.url).pathname, join(root, 'node_modules'));
    const result = spawnSync(process.execPath, [new URL('../node_modules/vite/bin/vite.js', import.meta.url).pathname, 'build'], { cwd: root, encoding: 'utf8' });
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /Invalid minimum macOS version/);
  });
});
