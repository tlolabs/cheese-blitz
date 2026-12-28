// Boot the actual 4.8 WebAssembly release in a detached DOM. The dummy display
// driver runs the scene, physics and save bridge. This does not test WebGL.
'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve, join } = require('node:path');
const { JSDOM } = require('jsdom');
const { test } = require('node:test');

const outputs = resolve(__dirname, '../../outputs');
const web = join(outputs, 'cheese-blitz-v2');
const offline = join(outputs, 'Cheese-Blitz-v2.html');
const v1 = 'cheese-blitz-v1';
const v2 = 'cheese-blitz-v2';

async function boot(file, saveKey, initial) {
  const html = readFileSync(file, 'utf8');
  const scripts = [];
  const markup = html.replace(/<script(?: src="([^"]*)")?>([\s\S]*?)<\/script>/g, (_, src, code) => {
    if (src) {
      assert.notEqual(file, offline);
      assert.equal(src, 'index.js');
      scripts.push(readFileSync(join(web, src), 'utf8'));
    } else scripts.push(code);
    return '';
  });
  assert.equal(scripts.length, 3);
  const dom = new JSDOM(markup, {
    url: 'https://example.test/v2/', runScripts: 'outside-only', pretendToBeVisual: true
  });
  const { window } = dom;
  const requests = [];
  const errors = [];
  let timeout;
  try {
    for (const key of ['ReadableStream', 'Request', 'Response', 'Blob', 'TextEncoder', 'TextDecoder',
      'URL', 'DecompressionStream', 'MessageChannel', 'structuredClone', 'AbortController', 'AbortSignal']) {
      window[key] = globalThis[key];
    }
    window.console.error = (...message) => errors.push(message.join(' '));
    window.fetch = async name => {
      requests.push(name);
      assert.notEqual(file, offline);
      assert.ok(['index.wasm', 'index.pck'].includes(name));
      return new Response(readFileSync(join(web, name)));
    };
    // Satisfy the loader's feature query only. The headless engine must not draw.
    window.HTMLCanvasElement.prototype.getContext = type => type === 'webgl2' ? {} : null;
    window.matchMedia = query => ({ matches: query === '(prefers-reduced-motion: reduce)' });
    const storage = window.localStorage;
    storage.setItem(saveKey, JSON.stringify(initial));
    const exit = new Promise((done, reject) => {
      timeout = setTimeout(() => reject(Error('Game startup timed out. ' +
        (window.document.getElementById('message')?.textContent || '') + errors.join('\n'))), 15000);
      window.finish = done;
    });
    for (const script of scripts) {
      window.eval(script.replace('new Engine({...config, persistentPaths: []})',
        'new Engine({...config, persistentPaths: [], args: ["--headless", "--fixed-fps", "60", "--quit-after", "60"], onExit: window.finish})'));
    }
    assert.equal(await exit, 0);
    assert.deepEqual(errors, []);
    assert.deepEqual(requests.sort(), file === offline ? [] : ['index.pck', 'index.wasm']);
    assert.equal(window.document.getElementById('loading'), null);
    if (saveKey === v1) assert.equal(storage.getItem(v1), JSON.stringify(initial));
    const result = JSON.parse(storage.getItem(v2));
    // A browser blocking storage must still allow session-only play.
    Object.defineProperty(window, 'localStorage', { get() { throw Error('blocked'); } });
    assert.equal(window.CheeseSaves.read(), null);
    assert.equal(window.CheeseSaves.write('test'), false);
    return result;
  } finally {
    clearTimeout(timeout);
    window.close();
  }
}

const cells = Array(400).fill(0);
cells[17] = cells[37] = 1;
const temperature = Array(400).fill(0);
temperature[17] = 3.35;
const initial = { tool: 0, coins: 100, level: 0, upgrades: [0, 0, 1], cells, muted: true };

for (const [name, file] of [['DreamHost', join(web, 'index.html')], ['standalone', offline]]) {
  test(name + ' melts the cold square below a hot one and saves one reward', async () => {
    const state = await boot(file, v2, { ...initial, version: 2, temperature });
    assert.equal(state.coins, 150);
    assert.equal(state.cells[17], 0);
    assert.equal(state.cells[37], 0);
    assert.deepEqual(state.upgrades, initial.upgrades);
  });
}

test('same-origin v1 progress is imported without writing to v1', async () => {
  const state = await boot(join(web, 'index.html'), v1, initial);
  assert.equal(state.version, 2);
  assert.equal(state.coins, initial.coins);
  assert.equal(state.reduced_motion, true);
  assert.deepEqual(state.cells, initial.cells);
  assert.deepEqual(state.upgrades, initial.upgrades);
});
