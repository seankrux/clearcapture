import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../src/main.js', import.meta.url), 'utf8');
const setup = source.match(/const reducedMotion = [\s\S]*?(?=\nconst sheet = )/)?.[0];
assert.ok(setup, 'Find the website motion setup in main.js');

class MediaQuery extends EventTarget {
  constructor(matches) {
    super();
    this.matches = matches;
  }

  change(matches) {
    this.matches = matches;
    this.dispatchEvent(new Event('change'));
  }
}

function startPage({ reduced = false, fine = true } = {}) {
  const window = new EventTarget();
  const reducedMotion = new MediaQuery(reduced);
  const finePointer = new MediaQuery(fine);
  const instances = [];
  const queries = new Map([
    ['(prefers-reduced-motion: reduce)', reducedMotion],
    ['(pointer: fine)', finePointer],
  ]);
  window.matchMedia = (query) => {
    assert.ok(queries.has(query), 'Read a supported media query');
    return queries.get(query);
  };
  const ScrollTrigger = { update() {} };
  class Lenis {
    constructor(options) {
      assert.equal(options.autoRaf, true);
      assert.equal(options.anchors, true);
      this.destroyed = 0;
      instances.push(this);
    }

    on(name, callback) {
      assert.equal(name, 'scroll');
      assert.equal(callback, ScrollTrigger.update);
    }

    destroy() {
      this.destroyed += 1;
    }
  }
  runInNewContext(setup, { window, Lenis, ScrollTrigger }, { filename: 'site/src/main.js' });
  const dispatch = (type, persisted) => {
    const event = Object.assign(new Event(type), { persisted });
    window.dispatchEvent(event);
  };
  return { instances, reducedMotion, finePointer, dispatch };
}

test('initial pageshow keeps the original smooth-scrolling instance', () => {
  const page = startPage();
  page.dispatch('pageshow', false);
  assert.deepEqual(page.instances.map((instance) => instance.destroyed), [0]);
});

test('two cache restores restart smooth scrolling and each pagehide tears it down', () => {
  const page = startPage();
  for (const cycle of [1, 2]) {
    page.dispatch('pagehide', true);
    assert.deepEqual(page.instances.map((instance) => instance.destroyed), Array(cycle).fill(1));
    page.dispatch('pageshow', true);
    assert.deepEqual(
      page.instances.map((instance) => instance.destroyed),
      [...Array(cycle).fill(1), 0],
      'a cache restore should make one fresh Lenis instance',
    );
  }
});

test('a cache restore respects reduced motion and coarse pointers', () => {
  const page = startPage();
  page.dispatch('pagehide', true);
  page.reducedMotion.matches = true;
  page.dispatch('pageshow', true);
  assert.deepEqual(page.instances.map((instance) => instance.destroyed), [1]);
  page.dispatch('pagehide', true);
  page.reducedMotion.matches = false;
  page.finePointer.matches = false;
  page.dispatch('pageshow', true);
  assert.deepEqual(page.instances.map((instance) => instance.destroyed), [1]);
  page.finePointer.change(true);
  assert.deepEqual(page.instances.map((instance) => instance.destroyed), [1, 0]);
  page.reducedMotion.change(true);
  assert.deepEqual(page.instances.map((instance) => instance.destroyed), [1, 1]);
});
