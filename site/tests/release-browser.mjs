import { execFile, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { cp, mkdir, mkdtemp, readFile, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { preview } from 'vite';

const source = fileURLToPath(new URL('..', import.meta.url));
const output = resolve(process.env.REVIEW_OUTPUT || './release-review-evidence');
await mkdir(output, { recursive: true });
const fixture = Buffer.alloc(1024);
fixture.write('koly', fixture.length - 512);
const current = JSON.parse(await readFile(join(source, 'src/release.json'), 'utf8'));
const preparing = { ...current, status: 'preparing', download: null, bytes: null, sha256: null, architecture: null, signing: null };
const temporary = await mkdtemp(join(tmpdir(), 'clearcapture-browser-states-'));
const available = { ...preparing, status: 'available', version: '99.0.0', download: '/downloads/ClearCapture-99.0.0.dmg', bytes: fixture.length, sha256: createHash('sha256').update(fixture).digest('hex'), architecture: 'Synthetic fixture only', signing: 'Synthetic fixture. No signing or notarization.' };
const reports = [];
try {
  for (const release of [preparing, available]) {
    const root = join(temporary, release.status);
    const evidence = join(output, release.status);
    await mkdir(evidence, { recursive: true });
    await cp(source, root, { recursive: true, filter(path) {
      const top = relative(source, path).split(sep)[0];
      return !['node_modules', 'dist', '.vercel'].includes(top) && path !== output && !path.startsWith(`${output}${sep}`);
    } });
    await symlink(join(source, 'node_modules'), join(root, 'node_modules'));
    const manifest = join(root, 'src/release.json');
    await writeFile(manifest, JSON.stringify(release, null, 2));
    if (release.status === 'available') {
      await mkdir(join(root, 'public/downloads'), { recursive: true });
      await writeFile(join(root, 'public', release.download.slice(1)), fixture);
    }
    const vite = join(source, 'node_modules/vite/bin/vite.js');
    const build = spawnSync(process.execPath, [vite, 'build'], { cwd: root, encoding: 'utf8' });
    await writeFile(join(evidence, 'build.log'), `${build.stdout || ''}${build.stderr || ''}`);
    if (build.status !== 0) throw new Error(`${release.status} fixture build failed; see ${evidence}/build.log`);
    const server = await preview({ root, preview: { host: '127.0.0.1', port: 0, strictPort: true } });
    try {
      const [previewURL] = server.resolvedUrls?.local ?? [];
      if (!previewURL) throw new Error(`${release.status} fixture preview did not start`);
      const baseURL = previewURL.replace(/\/$/, '');
      await writeFile(join(evidence, 'preview.log'), `Listening on ${baseURL}\n`);
      const review = await new Promise((done) => {
        execFile(process.execPath, [join(root, 'tests/browser-review.mjs')], {
          cwd: root,
          env: { ...process.env, REVIEW_BASE_URL: baseURL, REVIEW_RELEASE_MANIFEST: manifest, REVIEW_OUTPUT: evidence },
        }, (error, stdout, stderr) => done({ error, stdout, stderr }));
      });
      await writeFile(join(evidence, 'browser.log'), review.stdout + review.stderr);
      const report = JSON.parse(await readFile(join(evidence, 'browser-review.json'), 'utf8'));
      reports.push({ status: release.status, synthetic: release.status === 'available', passed: report.passed, failed: report.failed, evidence });
      if (review.error) throw new Error(`${release.status} fixture browser checks failed; see ${evidence}/browser-review.json`);
    } finally {
      await server.close();
    }
  }
} finally {
  await rm(temporary, { recursive: true, force: true });
  await writeFile(join(output, 'release-states.json'), JSON.stringify({ timestamp: new Date().toISOString(), syntheticInstallerOnly: true, reports }, null, 2));
}
console.log(JSON.stringify(reports, null, 2));
