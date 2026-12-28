(() => {
  'use strict';

  const LEVELS = [
    { name: 'Easy',       size: 20, hp: 1, reward: 50 },
    { name: 'Medium',     size: 30, hp: 1, reward: 100 },
    { name: 'Hard',       size: 40, hp: 1, reward: 175 },
    { name: 'Super Hard', size: 40, hp: 2, reward: 300 },
    { name: 'Impossible', size: 40, hp: 4, reward: 500 },
  ];
  const TOOLS = [
    { name: 'Blowtorch', size: 1, cooldown: 55 },
    { name: 'Slingshot', size: 3, cooldown: 380 },
    { name: 'Boomerang', size: 2, cooldown: 150 },
  ];
  const PRICES = [50, 125, 250];
  const SPEED = [1, 0.8, 0.6, 0.4];

  function inRange(value, limit) {
    return Number.isInteger(value) && value >= 0 && value < limit;
  }

  class Game {
    constructor(saved) {
      this.coins = Number.isSafeInteger(saved?.coins) && saved.coins >= 0 ? saved.coins : 0;
      this.upgrades = TOOLS.map((_, index) => {
        const rank = Array.isArray(saved?.upgrades) && saved.upgrades[index];
        return inRange(rank, PRICES.length + 1) ? rank : 0;
      });
      this.tool = inRange(saved?.tool, TOOLS.length) ? saved.tool : 0;
      this.start(inRange(saved?.level, LEVELS.length) ? saved.level : 0);

      // Restore a whole valid board or keep a fresh one. Derive progress from HP
      // so a reload can never pay a completed board's reward a second time.
      const board = saved?.cells;
      const { hp } = LEVELS[this.level];
      if (Array.isArray(board) && board.length === this.cells.length &&
          this.cells.every((_, index) => inRange(board[index], hp + 1))) {
        this.cells.set(board);
        this.remaining = this.cells.reduce((sum, value) => sum + (value > 0), 0);
      }
    }

    get complete() {
      return this.remaining === 0;
    }

    start(level = this.level) {
      if (!inRange(level, LEVELS.length)) return false;
      const { size, hp } = LEVELS[level];
      this.level = level;
      this.remaining = size * size;
      this.cells = new Uint8Array(this.remaining).fill(hp);
      return true;
    }

    select(tool) {
      if (!inRange(tool, TOOLS.length)) return false;
      this.tool = tool;
      return true;
    }

    cost(tool = this.tool) {
      if (!inRange(tool, TOOLS.length)) return null;
      return PRICES[this.upgrades[tool]] ?? null;
    }

    upgrade(tool = this.tool) {
      const price = this.cost(tool);
      if (price === null || this.coins < price) return false;
      this.coins -= price;
      this.upgrades[tool]++;
      return true;
    }

    stats(tool = this.tool) {
      if (!inRange(tool, TOOLS.length)) return null;
      const rank = this.upgrades[tool];
      return { damage: rank + 1, cooldown: Math.round(TOOLS[tool].cooldown * SPEED[rank]) };
    }

    preview(x, y) {
      const { size } = LEVELS[this.level];
      if (!inRange(x, size) || !inRange(y, size)) return [];
      const width = TOOLS[this.tool].size;
      // Center odd footprints. A 2×2 cut starts at the pointer. At an edge,
      // slide the entire footprint inward so it never wraps or loses cells.
      const origin = point => Math.max(0, Math.min(size - width, point - Math.floor((width - 1) / 2)));
      const left = origin(x);
      const top = origin(y);
      const indices = [];
      for (let row = top; row < top + width; row++) {
        for (let column = left; column < left + width; column++) {
          indices.push(row * size + column);
        }
      }
      return indices;
    }

    // The input layer schedules attacks. Each hit resolves at impact.
    hit(x, y) {
      const changed = [];
      const removed = [];
      const { damage } = this.stats();
      for (const index of this.preview(x, y)) {
        if (this.cells[index] === 0) continue;
        changed.push(index);
        this.cells[index] = Math.max(0, this.cells[index] - damage);
        if (this.cells[index] === 0) removed.push(index);
      }
      this.remaining -= removed.length;
      const reward = removed.length && this.complete ? LEVELS[this.level].reward : 0;
      this.coins = Math.min(Number.MAX_SAFE_INTEGER, this.coins + reward);
      return { changed, removed, reward };
    }

    save() {
      return {
        level: this.level,
        tool: this.tool,
        coins: this.coins,
        upgrades: [...this.upgrades],
        cells: Array.from(this.cells),
      };
    }
  }

  globalThis.CheeseGame = { Game, LEVELS, TOOLS };
  if (typeof module !== 'undefined' && module.exports) module.exports = globalThis.CheeseGame;
})();
