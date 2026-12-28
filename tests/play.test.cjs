const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { setTimeout: wait } = require('node:timers/promises');
const { JSDOM, VirtualConsole } = require('jsdom');
const { Image, createCanvas, loadImage } = require('@napi-rs/canvas');

const root = resolve(__dirname, '..');
const read = file => readFileSync(resolve(root, file), 'utf8');
const key = 'cheese-blitz-v1';

// Run the actual page scripts in a detached DOM. No server, browser or screen.
async function openGame(t, saved, packaged = false, sharedStorage = null) {
  const errors = [];
  const virtualConsole = new VirtualConsole().on('jsdomError', error => errors.push(error.detail || error));
  const { window } = new JSDOM(read(packaged ? 'dreamhost/index.html' : 'index.html'), {
    url: 'https://example.test/games/cheese/', runScripts: 'outside-only', pretendToBeVisual: true, virtualConsole,
  });
  t.after(() => {
    window.close();
    assert.deepEqual(errors, []);
  });
  if (sharedStorage) Object.defineProperty(window, 'localStorage', { value: sharedStorage });
  const { document, localStorage } = window;
  const find = selector => document.querySelector(selector);
  if (saved) localStorage.setItem(key, JSON.stringify(saved));
  window.matchMedia = () => ({ matches: false });
  const imageData = src => packaged ? Buffer.from(src.split(',')[1], 'base64') : readFileSync(resolve(root, src));
  window.Image = class extends Image {
    set src(path) { super.src = imageData(path); }
  };
  const boom = find('[data-tool="2"] img');
  const sprite = await loadImage(imageData(boom.getAttribute('src')));
  Object.defineProperty(boom, 'naturalWidth', { value: sprite.width });
  const backing = new Map([[boom, sprite]]);
  window.HTMLCanvasElement.prototype.getContext = function (kind) {
    if (!backing.has(this)) {
      const canvas = createCanvas(this.width, this.height);
      backing.set(this, canvas);
      const ctx = canvas.getContext(kind);
      const draw = ctx.drawImage.bind(ctx);
      ctx.drawImage = (src, ...args) => draw(backing.get(src) || src, ...args);
    }
    return backing.get(this).getContext(kind);
  };
  const menu = find('#menu');
  menu.showModal = () => { menu.open = true; };
  menu.close = () => { menu.open = false; menu.dispatchEvent(new window.Event('close')); };
  const board = find('#cheese');
  board.getBoundingClientRect = () => new window.DOMRect(30, 40, 400, 400);
  board.setPointerCapture = id => { board.capture = id; };
  board.hasPointerCapture = id => board.capture === id;
  board.releasePointerCapture = () => { delete board.capture; };
  for (const script of document.scripts) window.eval(packaged ? script.textContent : read(script.getAttribute('src')));

  function point(type, x, y, pointerType = 'mouse') {
    const event = new window.MouseEvent('pointer' + type, {
      bubbles: true, cancelable: true, buttons: type === 'up' ? 0 : 1, clientX: 30 + x, clientY: 40 + y,
    });
    Object.assign(event, { pointerId: 1, pointerType, isPrimary: true });
    board.dispatchEvent(event);
  }
  function tap(x, y, pointerType) { point('down', x, y, pointerType); point('up', x, y, pointerType); }
  function count(left, total = 400) {
    assert.equal(find('#count').textContent.replace(/[,\s]/g, ''), left + '/' + total);
    assert.equal(Number(find('#meter').getAttribute('aria-valuenow')), left);
    assert.equal(Number(find('#meter').getAttribute('aria-valuemax')), total);
  }
  function click(selector) {
    const button = find(selector);
    assert.ok(button, 'Missing ' + selector);
    button.click();
  }
  return { point, tap, count, click, find, menu, window, state: () => JSON.parse(localStorage.getItem(key)) };
}

test('single-file game includes all its assets and clears a full board with a continuous stroke', async t => {
  const { point, find, click, menu, count, window, state } = await openGame(t, null, true);
  const document = window.document;
  assert.equal(document.querySelectorAll('script[src],link[rel="stylesheet"]').length, 0);
  assert.ok(document.styleSheets[0].cssRules.length > 0);
  assert.doesNotMatch(document.documentElement.innerHTML, /assets\//);
  for (const img of document.images) assert.match(img.src, /^data:image\//);
  click('#help');
  assert.equal(find('#dialog-title').textContent, 'How to play');
  click('#dismiss');
  point('down', 10, 10);
  for (let row = 0; row < 20; row++) {
    const y = 10 + row * 20;
    point('move', row % 2 ? 390 : 10, y);
    point('move', row % 2 ? 10 : 390, y);
  }
  point('up', 10, 390);
  count(0);
  assert.equal(state().coins, 50);
  await wait(530);
  assert.ok(menu.open);
  assert.equal(find('#dismiss').hidden, true);
  const restored = await openGame(t, state(), true);
  assert.ok(restored.menu.open);
  restored.click('[data-action="replay"]');
  restored.count(400);
  assert.equal(restored.state().coins, 50);
});

test('restarting with a projectile in flight leaves a fresh undamaged board', async t => {
  const { click, tap, state, count } = await openGame(t);
  click('[data-tool="1"]');
  tap(180, 150);
  click('#restart');
  click('[data-action="start"]');
  await wait(180);
  count(400);
  assert.ok(state().cells.every(n => n === 1));
});

test('dragging the torch, bombing and slicing update the visible counters', async t => {
  const { point, tap, count, click, find } = await openGame(t);
  count(400);
  point('down', 10, 10);
  point('move', 90, 10);
  await wait(90);
  point('up', 90, 10);
  count(395);
  click('[data-tool="1"]');
  assert.equal(find('[data-tool="1"]').getAttribute('aria-pressed'), 'true');
  tap(210, 210);
  await wait(180);
  count(386);
  click('[data-tool="2"]');
  tap(399, 399);
  await wait(180);
  count(382);
  assert.equal(find('#coins').textContent, '0');
  click('#shop');
  assert.equal(find('[data-action="buy"]').disabled, true);
});

test('a keyboard switch mid-flight resolves the original shot exactly once', async t => {
  const { tap, click, count, find, window } = await openGame(t);
  click('[data-tool="1"]');
  tap(10, 10);
  window.dispatchEvent(new window.KeyboardEvent('keydown', { key: '3' }));
  await wait(180);
  count(391);
  assert.equal(find('[data-tool="2"]').getAttribute('aria-pressed'), 'true');
  for (let i = 0; i < 3; i++) {
    window.dispatchEvent(new window.KeyboardEvent('keydown', { key: 'ArrowRight' }));
  }
  const board = find('#cheese');
  for (const type of ['keydown', 'keyup']) {
    board.dispatchEvent(new window.KeyboardEvent(type, { key: ' ', bubbles: true }));
  }
  await wait(180);
  count(387);
});

test('changing difficulty, canceling a restart and restoring saved progress', async t => {
  const { click, tap, count, menu, state } = await openGame(t);
  click('#next');
  count(900, 900);
  tap(12, 12);
  count(899, 900);
  click('#restart');
  assert.ok(menu.open);
  click('#dismiss');
  count(899, 900);
  click('#level');
  click('[data-action="pick"][data-index="4"]');
  click('[data-action="start"]');
  count(1600, 1600);
  tap(5, 5);
  count(1600, 1600);
  click('#sound');
  assert.equal(state().cells[0], 3);
  const restored = await openGame(t, state());
  assert.equal(restored.find('#level-name').textContent, 'Impossible');
  assert.equal(restored.find('#sound').getAttribute('aria-pressed'), 'false');
  restored.tap(5, 5);
  await wait(240); // The app batches writes for 200ms.
  assert.equal(restored.state().cells[0], 2);
});

test('the last piece earns one reward, buys an upgrade and carries it to the next level', async t => {
  const cells = Array(400).fill(0);
  cells[0] = 1;
  const { tap, click, find, state, count } = await openGame(t, { cells });
  count(1);
  tap(10, 10);
  await wait(600);
  count(0);
  assert.equal(find('#coins').textContent, '50');
  click('[data-action="shop"]');
  click('[data-action="buy"][data-index="0"]');
  assert.equal(state().coins, 0);
  assert.deepEqual(state().upgrades, [1, 0, 0]);
  click('#dismiss');
  click('[data-action="advance"]');
  count(900, 900);
  const restored = await openGame(t, state());
  restored.count(900, 900);
  assert.equal(restored.find('#coins').textContent, '0');
  assert.match(restored.find('[data-tool="0"] small').textContent, /2/);
});

test('holding on the last Impossible piece pays 500 once and allows a new difficulty', async t => {
  const cells = Array(1600).fill(0);
  cells[1599] = 4;
  const { point, count, state, window, click, menu } = await openGame(t, { level: 4, cells }, true);
  count(1, 1600);
  point('down', 395, 395);
  for (let i = 0; i < 40 && !menu.open; i++) await wait(30);
  point('up', 395, 395);
  assert.ok(menu.open);
  count(0, 1600);
  assert.equal(state().coins, 500);
  window.dispatchEvent(new window.Event('pagehide'));
  assert.equal(state().coins, 500);
  click('[data-action="levels"]');
  click('[data-action="pick"][data-index="0"]');
  count(400);
  assert.equal(state().coins, 500);
  assert.equal(state().level, 0);
});

test('closing an idle tab cannot undo a win in another tab', async t => {
  const cells = Array(400).fill(0);
  cells[0] = 1;
  const idle = await openGame(t, { cells }, true);
  const playing = await openGame(t, null, true, idle.window.localStorage);
  playing.tap(10, 10);
  assert.equal(playing.state().coins, 50);
  idle.window.dispatchEvent(new idle.window.Event('pagehide'));
  assert.equal(playing.state().coins, 50);
  assert.equal(playing.state().cells[0], 0);
});

test('a queued save cannot overwrite another tab even before its storage event arrives', async t => {
  const g = await openGame(t, null, true);
  g.tap(10, 10);
  const newer = JSON.stringify({ coins: 300, level: 4 });
  g.window.localStorage.setItem(key, newer);
  g.window.dispatchEvent(new g.window.Event('pagehide'));
  assert.equal(g.window.localStorage.getItem(key), newer);
  assert.ok(g.menu.open);
  assert.ok(g.find('[data-action="reload"]'));
});

test('unreadable storage allows play without writing over an unknown save', async t => {
  let writes = 0;
  const storage = {
    getItem() { throw new Error('storage is unavailable'); },
    setItem() { writes++; },
  };
  const g = await openGame(t, null, true, storage);
  g.tap(10, 10);
  g.count(399);
  g.window.dispatchEvent(new g.window.Event('pagehide'));
  g.click('#help');
  assert.match(g.find('#content').textContent, /storage is off/);
  g.click('#dismiss');
  g.click('#sound');
  assert.equal(writes, 0);
});

test('a storage change interrupts an in-flight shot and a restored tab checks the save', async t => {
  const g = await openGame(t, { tool: 1 }, true);
  g.tap(10, 10);
  const newer = JSON.stringify({ coins: 100 });
  g.window.localStorage.setItem(key, newer);
  g.window.dispatchEvent(new g.window.StorageEvent('storage', { key, newValue: newer }));
  assert.ok(g.menu.open);
  await wait(240);
  g.count(400);
  assert.equal(g.state().coins, 100);
  const restored = await openGame(t, null, true, g.window.localStorage);
  assert.equal(restored.find('#coins').textContent, '100');
  restored.window.dispatchEvent(new restored.window.Event('pageshow'));
  assert.equal(restored.menu.open, false);
  restored.window.localStorage.removeItem(key);
  restored.window.dispatchEvent(new restored.window.Event('pageshow'));
  assert.ok(restored.find('[data-action="reload"]'));
});

test('holding the slingshot after moving off a cleared target continues firing', async t => {
  const { point, tap, count } = await openGame(t, { tool: 1 }, true);
  tap(10, 10);
  point('down', 10, 10);
  point('move', 190, 190);
  await wait(650);
  point('up', 190, 190);
  count(382);
});

test('a second torch stroke during cooldown includes its first cell exactly once', async t => {
  const { window, point, tap, count, state } = await openGame(t, { level: 3 }, true);
  window.performance.now = () => 100;
  tap(5, 5);
  point('down', 5, 15);
  point('move', 45, 15);
  point('up', 45, 15);
  window.dispatchEvent(new window.Event('pagehide'));
  count(1600, 1600);
  assert.deepEqual(state().cells.slice(40, 46), [1, 1, 1, 1, 1, 2]);
});

test('a near-miss touch can reach the last corner piece on a small board', async t => {
  const cells = Array(1600).fill(0);
  cells[1599] = 1;
  const g = await openGame(t, { level: 2, cells }, true);
  g.find('#cheese').getBoundingClientRect = () => new g.window.DOMRect(30, 40, 256, 256);
  g.tap(240, 250);
  g.tap(240, 250, 'pen');
  g.tap(230, 250, 'touch');
  g.count(1, 1600);
  let attempts = 0;
  g.window.CheeseSound.unlock = () => { attempts++; };
  g.tap(240, 250, 'touch');
  g.count(0, 1600);
  assert.equal(g.state().coins, 175);
  assert.equal(attempts, 2, 'retry audio on release even if the press completed the game');
});

test('touch follows the nearest piece only on the first miss and keeps drags precise', async t => {
  const cells = Array(1600).fill(0);
  for (const i of [409, 411, 412, 453]) cells[i] = 1;
  const g = await openGame(t, { level: 2, cells }, true);
  g.point('down', 108, 105, 'touch');
  g.count(3, 1600);
  g.point('move', 135, 105, 'touch');
  g.point('up', 135, 105, 'touch');
  g.window.dispatchEvent(new g.window.Event('pagehide'));
  assert.deepEqual([409, 411, 412, 453].map(i => g.state().cells[i]), [1, 0, 0, 1]);
});

test('an assisted torch stroke follows the original row and hits each piece once', async t => {
  const cells = Array(1600).fill(2);
  cells[410] = 0;
  cells[490] = 0;
  const g = await openGame(t, { level: 3, cells }, true);
  g.window.performance.now = () => 100;
  // First touch is closest to the piece above it, then travels horizontally.
  g.point('down', 105, 101, 'touch');
  g.point('move', 145, 101, 'touch');
  g.point('up', 145, 101, 'touch');
  // Second touch targets a piece directly in the path of the drag.
  g.point('down', 109, 125, 'touch');
  g.point('move', 145, 125, 'touch');
  g.point('up', 145, 125, 'touch');
  g.window.dispatchEvent(new g.window.Event('pagehide'));
  const saved = g.state().cells;
  assert.deepEqual(saved.slice(370, 375), [1, 2, 2, 2, 2]);
  assert.deepEqual(saved.slice(410, 415), [0, 1, 1, 1, 1]);
  assert.deepEqual(saved.slice(490, 495), [0, 1, 1, 1, 1]);
});

test('touch never shifts a bomb or slice that already covers cheese', async t => {
  for (const tool of [1, 2]) {
    const cells = Array(1600).fill(0);
    cells[411] = cells[412] = 1;
    const g = await openGame(t, { level: 2, tool, cells }, true);
    g.tap(105, 105, 'touch');
    g.window.dispatchEvent(new g.window.Event('pagehide'));
    assert.deepEqual(g.state().cells.slice(411, 413), [0, 1]);
  }
});

test('a steady assisted hold stays on its target until lifted', async t => {
  const cells = Array(1600).fill(0);
  cells[411] = 2;
  cells[409] = 1;
  const g = await openGame(t, { level: 3, cells }, true);
  g.point('down', 108, 105, 'touch');
  g.point('move', 107, 106, 'touch');
  await wait(150);
  g.point('up', 107, 106, 'touch');
  g.window.dispatchEvent(new g.window.Event('pagehide'));
  g.count(1, 1600);
  assert.deepEqual(g.state().cells.slice(409, 412), [1, 0, 0]);
});
