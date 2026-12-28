const { test } = require('node:test');
const assert = require('node:assert/strict');
const { Game, LEVELS, TOOLS } = require('../game.js');

test('all five boards have the right dimensions and hits per piece', () => {
  const game = new Game(null);
  for (const [level, size, hits] of [[0, 20, 1], [1, 30, 1], [2, 40, 1], [3, 40, 2], [4, 40, 4]]) {
    game.start(level);
    assert.equal(game.cells.length, size ** 2);
    assert.equal(game.remaining, size ** 2);
    for (let hit = 1; hit <= hits; hit++) {
      const result = game.hit(2, 1);
      assert.deepEqual(result.changed, [size + 2]);
      assert.deepEqual(result.removed, hit === hits ? [size + 2] : []);
      assert.equal(game.cells[size + 2], hits - hit);
      assert.equal(result.reward, 0);
    }
    assert.equal(game.remaining, size ** 2 - 1);
    assert.equal(game.coins, 0);
  }
});

test('each hit matches the preview, including corners and overlapping footprints', () => {
  const game = new Game();
  assert.deepEqual(game.preview(5, 5), [105]);
  game.select(1);
  const center = [84, 85, 86, 104, 105, 106, 124, 125, 126];
  assert.deepEqual(game.preview(5, 5), center);
  assert.deepEqual(game.hit(5, 5).removed, center);
  assert.deepEqual(game.preview(5, 5), center);
  assert.deepEqual(game.hit(6, 5).changed, [87, 107, 127]);
  assert.deepEqual(game.hit(0, 0).removed, [0, 1, 2, 20, 21, 22, 40, 41, 42]);
  assert.deepEqual(game.preview(19, 19), [357, 358, 359, 377, 378, 379, 397, 398, 399]);
  game.select(2);
  assert.deepEqual(game.preview(7, 6), [127, 128, 147, 148]);
  assert.deepEqual(game.hit(7, 6).removed, [128, 147, 148]);
  assert.deepEqual(game.hit(19, 19).removed, [378, 379, 398, 399]);
  assert.equal(game.remaining, 400 - 9 - 3 - 9 - 3 - 4);
});

test('every tool can clear every level and earn exactly one reward per play', () => {
  let game = new Game();
  let total = 0;
  for (const [tool, { size: width }] of TOOLS.entries()) {
    game.select(tool);
    for (const [level, { size, hp, reward }] of LEVELS.entries()) {
      game.start(level);
      let paid = 0;
      for (let y = 0; y < size; y += width) {
        for (let x = 0; x < size; x += width) {
          const aimX = width === 3 ? Math.min(size - 1, x + 1) : x;
          const aimY = width === 3 ? Math.min(size - 1, y + 1) : y;
          for (let n = 0; n < hp; n++) paid += game.hit(aimX, aimY).reward;
        }
      }
      total += reward;
      assert.equal(paid, reward);
      assert.equal(game.coins, total);
      assert.ok(game.complete);
      assert.ok(game.cells.every(hp => hp === 0));
      game = new Game(JSON.parse(JSON.stringify(game.save())));
      assert.ok(game.complete);
      assert.deepEqual(game.hit(0, 0), { changed: [], removed: [], reward: 0 });
      assert.equal(game.coins, total);
    }
  }
});

test('upgrades cost coins, speed up each tool and improve damage without growing its footprint', () => {
  const game = new Game();
  assert.equal(game.upgrade(), false);
  for (const tool of TOOLS.keys()) {
    const rich = new Game({ coins: 500, level: 4, tool });
    const area = rich.preview(4, 4);
    let balance = 500;
    for (const price of [50, 125, 250]) {
      const old = rich.stats();
      assert.equal(rich.cost(), price);
      assert.ok(rich.upgrade());
      balance -= price;
      assert.equal(rich.coins, balance);
      assert.equal(rich.stats().damage, old.damage + 1);
      assert.ok(rich.stats().cooldown < old.cooldown);
      assert.deepEqual(rich.preview(4, 4), area);
    }
    assert.deepEqual(rich.hit(4, 4).removed, area);
    assert.equal(rich.cost(), null);
    assert.equal(rich.upgrade(), false);
    assert.equal(rich.coins, balance);
    assert.deepEqual(rich.upgrades, TOOLS.map((_, i) => i === tool ? 3 : 0));
  }
});

test('saved progress round-trips independently, including partially damaged pieces', () => {
  const game = new Game({ coins: 100, level: 4, tool: 2 });
  game.upgrade(1);
  game.hit(6, 4);
  game.select(1);
  game.hit(0, 0);
  game.hit(0, 0);
  const snapshot = game.save();
  const loaded = new Game(snapshot);
  assert.deepEqual(loaded.save(), snapshot);
  assert.equal(loaded.remaining, 1591);
  loaded.hit(6, 4);
  loaded.upgrade(0);
  assert.deepEqual(game.save(), snapshot);
  loaded.start();
  assert.equal(loaded.remaining, 1600);
  assert.equal(loaded.coins, 0);
  assert.equal(loaded.stats().damage, 2);
});

test('invalid saves and out-of-bounds actions do not create bad game state', () => {
  const fresh = new Game().save();
  for (const cells of [[], new Array(400), { length: 400 }, Array(400).fill(256)]) {
    const broken = { level: -1, tool: 3, coins: -50, upgrades: [9, 1.5, '1'], cells };
    assert.deepEqual(new Game(broken).save(), fresh);
  }
  const game = new Game();
  for (const invalid of [-1, 20, 0.5, '0', NaN, Infinity, null]) {
    assert.equal(game.start(invalid), false);
    assert.equal(game.select(invalid), false);
    assert.equal(game.upgrade(invalid), false);
    assert.deepEqual(game.hit(invalid, 0).changed, []);
    assert.deepEqual(game.hit(0, invalid).changed, []);
  }
  assert.deepEqual(game.save(), fresh);
});
