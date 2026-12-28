(() => {
  'use strict';

  const { LEVELS, TOOLS } = CheeseGame;
  const TAU = 2 * Math.PI;
  const reduced = window.matchMedia('(prefers-reduced-motion: reduce)');

  function rounded(ctx, x, y, w, h, radius) {
    ctx.beginPath();
    if (ctx.roundRect) ctx.roundRect(x, y, w, h, radius);
    else ctx.rect(x, y, w, h);
  }

  // The intact cheese is cached. On a hit, only the changed tiles and newly
  // exposed edges need to be painted again. Moving sprites use a separate layer.
  class Board {
    constructor(game, canvas, overlay) {
      this.game = game;
      this.art = canvas.getContext('2d');
      this.fx = overlay.getContext('2d');
      this.width = canvas.width;
      this.pad = (overlay.width - canvas.width) / 2;
      this.fx.translate(this.pad, this.pad);
      this.sheet = document.createElement('canvas');
      this.sheet.width = this.sheet.height = this.width;
      this.texture = new Image();
      this.texture.onload = () => this.paint();
      this.texture.src = 'assets/cheese.webp';
      this.boomerang = document.querySelector('[data-tool="2"] img');
      this.frame = 0;
      this.reset();
    }

    reset() {
      this.events = [];
      this.aim = null;
      this.paint();
      this.redraw();
    }

    paint() {
      const { size, hp } = LEVELS[this.game.level];
      this.size = size;
      this.hp = hp;
      const w = this.width;
      const tile = this.tile = w / size;
      const ctx = this.sheet.getContext('2d');
      ctx.fillStyle = '#ffda23';
      ctx.fillRect(0, 0, w, w);
      if (this.texture.naturalWidth) ctx.drawImage(this.texture, 0, 0, w, w);
      const light = ctx.createLinearGradient(0, 0, w * .52, w);
      light.addColorStop(0, '#fff9b13f');
      light.addColorStop(.45, '#ffbd0012');
      light.addColorStop(1, '#ff85003a');
      ctx.fillStyle = light;
      ctx.fillRect(0, 0, w, w);

      // Shallow scores make the grid readable over both the surface and holes.
      const line = tile * .046;
      for (let y = 0; y < w; y += tile) {
        for (let x = 0; x < w; x += tile) {
          rounded(ctx, x + line, y + line, tile - line, tile - line, tile * .135);
          ctx.lineWidth = line * 1.15;
          ctx.strokeStyle = '#fffba448';
          ctx.stroke();
          rounded(ctx, x, y, tile, tile, tile * .12);
          ctx.strokeStyle = '#b95a032e';
          ctx.lineWidth = line;
          ctx.stroke();
        }
      }
      this.art.clearRect(0, 0, w, w);
      this.game.cells.forEach((value, i) => { if (value) this.paintCell(i); });
    }

    update(changed) {
      const cells = new Set(changed);
      const n = this.size;
      for (const i of changed) {
        if (i % n) cells.add(i - 1);
        if ((i + 1) % n) cells.add(i + 1);
        if (i >= n) cells.add(i - n);
        if (i < n * (n - 1)) cells.add(i + n);
      }
      cells.forEach(i => this.paintCell(i));
    }

    paintCell(i) {
      const { cells } = this.game;
      const n = this.size, t = this.tile;
      const x = (i % n) * t, y = Math.floor(i / n) * t;
      const ctx = this.art;
      if (!cells[i]) {
        ctx.clearRect(x, y, t, t);
        return;
      }
      ctx.drawImage(this.sheet, x, y, t, t, x, y, t, t);
      const damage = this.hp - cells[i];
      if (damage) {
        ctx.fillStyle = 'rgba(184, 55, 8, ' + damage * .17 + ')';
        ctx.fillRect(x, y, t, t);
        ctx.save();
        ctx.translate(x + t / 2, y + t / 2);
        ctx.rotate((i % 4) * Math.PI / 2);
        ctx.scale(t, t);
        for (let d = 0; d < damage; d++) {
          ctx.rotate(Math.PI * .5);
          ctx.beginPath();
          ctx.moveTo(-.21, -.5);
          ctx.lineTo(.04, -.2);
          ctx.lineTo(-.08, -.15);
          ctx.lineTo(.18, .24);
          ctx.lineTo(.04, -.08);
          ctx.lineTo(.18, -.15);
          ctx.lineTo(-.08, -.5);
          ctx.fillStyle = '#803004';
          ctx.fill();
        }
        ctx.restore();
      }
      const rim = t * .095;
      ctx.fillStyle = '#fffc9a';
      if (!cells[i - n]) ctx.fillRect(x, y, t, rim);
      if (!x || !cells[i - 1]) ctx.fillRect(x, y, rim * .78, t);
      ctx.fillStyle = '#f28b05';
      if (i % n === n - 1 || !cells[i + 1]) ctx.fillRect(x + t - rim, y, rim, t);
      if (!cells[i + n]) ctx.fillRect(x, y + t - rim, t, rim);
    }

    target(point) {
      const first = this.game.preview(point.x, point.y)[0];
      const width = TOOLS[this.game.tool].size * this.tile;
      return {
        x: (first % this.size) * this.tile + width / 2,
        y: Math.floor(first / this.size) * this.tile + width / 2,
        width
      };
    }

    pointAt(point) {
      this.aim = point && this.target(point);
      this.redraw();
    }

    animate(type, target, duration) {
      if (reduced.matches) return;
      this.events.push({ type, target, start: performance.now(), duration, seed: Math.random() });
      this.redraw();
    }

    redraw() {
      if (!this.frame) this.frame = requestAnimationFrame(now => {
        this.frame = 0;
        const ctx = this.fx;
        const side = ctx.canvas.width;
        ctx.clearRect(-this.pad, -this.pad, side, side);
        if (this.aim) {
          const { x, y, width } = this.aim;
          rounded(ctx, x - width / 2, y - width / 2, width, width, 6);
          ctx.fillStyle = '#fffef44a';
          ctx.fill();
          ctx.lineWidth = 9;
          ctx.strokeStyle = '#65240e';
          ctx.stroke();
          ctx.lineWidth = 4;
          ctx.strokeStyle = '#fffce2';
          ctx.stroke();
        }
        this.events = this.events.filter(effect => {
          const t = Math.max(0, (now - effect.start) / effect.duration);
          if (t >= 1) return false;
          ctx.save();
          const { x, y, width } = effect.target;
          ctx.translate(x, y);
          this.sprite(effect.type, t, width, effect.seed);
          ctx.restore();
          return true;
        });
        if (this.events.length) this.redraw();
      });
    }

    sprite(type, t, width, seed) {
      const ctx = this.fx;
      if (type === 'bomb') {
        ctx.translate((1 - t) * 205, (1 - t) * 235 - Math.sin(Math.PI * t) * 131);
        ctx.rotate(t * -2);
        ctx.lineWidth = 8;
        ctx.strokeStyle = '#411b0a';
        ctx.beginPath();
        ctx.arc(0, 0, 36, 0, TAU);
        ctx.fillStyle = '#323143';
        ctx.fill();
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(-13, -13, 8, 0, TAU);
        ctx.fillStyle = '#fff';
        ctx.fill();
        ctx.fillStyle = '#ff6a0e';
        ctx.fillRect(-6, -56, 12, 20);
        ctx.fillStyle = '#fffe68';
        ctx.fillRect(-11, -70, 22, 22);
        return;
      }
      if (type === 'fly' && this.boomerang.naturalWidth) {
        // The first third of the arc ends at the contact point.
        const u = t * 3 - 1;
        ctx.translate(176 * u, 103 * u * u - 65 * u);
        ctx.rotate(t * 3 * TAU);
        ctx.globalAlpha = Math.min(1, (1 - t) * 3);
        ctx.drawImage(this.boomerang, -64, -64, 128, 128);
        return;
      }
      if (type === 'fly') return;
      ctx.globalAlpha = 1 - t;
      if (type === 'melt') {
        ctx.save();
        ctx.translate(0, -70 * t);
        ctx.scale(1 - .38 * t, 1 + .55 * t);
        ctx.beginPath();
        ctx.moveTo(-23, 8);
        ctx.bezierCurveTo(-45, -21, -5, -30, -13, -69);
        ctx.quadraticCurveTo(10, -55, 13, -31);
        ctx.lineTo(23, -48);
        ctx.bezierCurveTo(45, -8, 14, 34, -23, 8);
        ctx.fillStyle = '#ff6b0a';
        ctx.fill();
        ctx.beginPath();
        ctx.ellipse(0, -8, 14, 23, 0, 0, TAU);
        ctx.fillStyle = '#fff871';
        ctx.fill();
        ctx.restore();
      } else if (type === 'blast') {
        const radius = (width * .78 + 47) * Math.sqrt(t);
        ctx.beginPath();
        for (let i = 0; i < 24; i++) {
          const r = radius * (i % 2 ? 1 : .57);
          ctx.lineTo(Math.cos(i * TAU / 24) * r, Math.sin(i * TAU / 24) * r);
        }
        ctx.closePath();
        ctx.fillStyle = '#fff68a';
        ctx.fill();
        ctx.lineWidth = 14;
        ctx.strokeStyle = '#ff6915';
        ctx.stroke();
      } else {
        ctx.beginPath();
        ctx.ellipse(0, 0, width * (.9 + .48 * t), width * .32, -.69, -.25, Math.PI * 1.2);
        ctx.lineWidth = 11 * (1 - t);
        ctx.strokeStyle = '#fff';
        ctx.stroke();
      }
      const amount = type === 'blast' ? 19 : type === 'slice' ? 10 : 4;
      for (let i = 0; i < amount; i++) {
        const angle = TAU * (i / amount + seed);
        const distance = (58 + width * .8) * Math.sqrt(t) * (1 + .27 * (i % 3));
        ctx.save();
        ctx.translate(Math.cos(angle) * distance, Math.sin(angle) * distance + 97 * t * t);
        ctx.rotate(t * 8 + angle);
        ctx.fillStyle = i % 2 ? '#fff674' : '#ffb713';
        ctx.strokeStyle = '#c05609';
        ctx.lineWidth = 3;
        ctx.fillRect(-8, -7, 16, 15);
        ctx.strokeRect(-8, -7, 16, 15);
        ctx.restore();
      }
    }
  }
  globalThis.CheeseBoard = Board;
})();
