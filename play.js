(() => {
  'use strict';
  const { Game, LEVELS, TOOLS } = CheeseGame;
  const sound = CheeseSound;
  const byId = id => document.getElementById(id);
  const canvas = byId('cheese');
  const menu = byId('menu');
  const content = byId('content');
  const buttons = [...document.querySelectorAll('.tool')];
  const storageKey = 'cheese-blitz-v1';
  const touch = matchMedia('(pointer: coarse)').matches;
  const reduceMotion = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const coin = '<img src="assets/coin.svg" alt="Coins">';
  const icons = buttons.map(button => button.querySelector('img').outerHTML);
  const descriptions = [
    'Melt one square at a time. Hold and drag to draw a trail.',
    'Shoot a bomb that explodes on contact in a 3 × 3 area.',
    'Slice through a 2 × 2 area with each throw.'
  ];

  let saved, stored = null, storageFailed = false;
  try { stored = localStorage.getItem(storageKey); } catch { storageFailed = true; }
  try { saved = JSON.parse(stored); } catch { /* Discard malformed saves. */ }
  const game = new Game(saved);
  const board = new CheeseBoard(game, canvas, byId('effects'));
  let muted = saved?.muted === true;
  let saveTimer, winTimer;
  let aim = null, held = null, shot = null;
  let readyAt = 0, repeatTimer, buffered = null;
  let page, destination;

  // A tab can become stale while idle or in the back/forward cache.
  function saveIsCurrent() {
    if (page === 'changed') return false;
    try {
      if (localStorage.getItem(storageKey) === stored) return true;
    } catch {
      storageFailed = true;
      return false;
    }
    clearTimeout(saveTimer);
    saveTimer = null;
    clearTimeout(winTimer);
    clearTimeout(shot?.timer);
    shot = null;
    openPage('changed');
    return false;
  }

  function save() {
    clearTimeout(saveTimer);
    saveTimer = null;
    // Allow session-only play when we cannot safely read the previous save.
    if (!saveIsCurrent()) return page !== 'changed';
    try {
      const next = JSON.stringify({ ...game.save(), muted });
      if (next !== stored) {
        localStorage.setItem(storageKey, next);
        stored = next;
      }
      storageFailed = false;
    } catch {
      storageFailed = true;
    }
    return true;
  }

  function queueSave() {
    if (!saveTimer) saveTimer = setTimeout(save, 200);
  }

  function progress() {
    const total = game.cells.length;
    byId('meter').setAttribute('aria-valuemax', total);
    byId('meter').setAttribute('aria-valuenow', game.remaining);
    byId('count').textContent = game.remaining + ' / ' + total;
    byId('bar').style.width = game.remaining / total * 100 + '%';
  }

  function render() {
    const level = LEVELS[game.level];
    byId('level').dataset.level = game.level;
    byId('level-name').textContent = level.name;
    byId('level-size').textContent = level.size + ' × ' + level.size;
    byId('prize').textContent = level.reward;
    const balance = game.coins.toLocaleString('en-US');
    byId('coins').textContent = balance;
    byId('coins').style.fontSize = balance.length > 3 ? Math.min(.81, 3.8 / balance.length) + 'em' : '';
    buttons.forEach((button, i) => {
      button.setAttribute('aria-pressed', i === game.tool);
      button.querySelector('small').textContent = 'Lv. ' + (1 + game.upgrades[i]);
      button.title = descriptions[i];
    });
    const verb = touch ? 'Tap' : 'Click';
    byId('hint').textContent = [
      verb + ' or drag to melt the cheese!',
      verb + ' to blast a 3 × 3 area!',
      verb + ' to slice a 2 × 2 area!'
    ][game.tool];
    progress();
  }

  function syncSound() {
    byId('sound').setAttribute('aria-pressed', !muted);
    byId('sound').title = muted ? 'Turn sound on' : 'Mute sound';
    byId('sound').querySelector('use').setAttribute('href', muted ? '#mute' : '#volume');
    sound.enable(!muted);
  }

  function setAim(point) {
    aim = point;
    board.pointAt(point);
  }

  function release() {
    held = null;
    if (!buffered) clearTimeout(repeatTimer);
  }

  function clearInput() {
    buffered = null;
    release();
    setAim(null);
  }

  // Resolve each projectile once, including when opening a menu mid-flight.
  // An impact always belongs to the tool and board it launched from.
  function land() {
    if (!shot) return;
    const { point, target, timer } = shot;
    clearTimeout(timer);
    shot = null;
    const hit = game.hit(point.x, point.y);
    if (!hit.changed.length) return;
    sound.play(['torch', 'bomb', 'slice'][game.tool]);
    board.animate(['melt', 'blast', 'slice'][game.tool], target, game.tool === 0 ? 225 : 330);
    board.update(hit.changed);
    progress();
    queueSave();
    if (hit.reward) {
      clearInput();
      render();
      if (!save()) return;
      byId('announce').textContent = 'Level cleared! You earned ' + hit.reward + ' coins.';
      winTimer = setTimeout(() => {
        sound.play('win');
        openPage('win');
      }, reduceMotion ? 0 : 420);
    }
  }

  function fire(point) {
    const target = board.target(point);
    const delay = reduceMotion ? 0 : [0, 114, 53][game.tool];
    shot = { point, target };
    readyAt = performance.now() + game.stats().cooldown;
    if (delay) {
      board.animate(game.tool === 1 ? 'bomb' : 'fly', target, game.tool === 1 ? delay : delay * 3);
      shot.timer = setTimeout(land, delay);
    } else {
      land();
    }
  }

  function hasCheese(point) {
    return game.preview(point.x, point.y).some(i => game.cells[i]);
  }

  function sameCell(a, b) {
    return a && b && a.x === b.x && a.y === b.y;
  }

  function repeat() {
    clearTimeout(repeatTimer);
    if (menu.open || game.complete) return;
    const current = held !== null && aim;
    let point = buffered || current;
    if (!point) return;
    if (performance.now() >= readyAt && !shot) {
      buffered = null;
      // An empty queued target must not stop a hold that moved onto cheese.
      if (!hasCheese(point)) {
        if (!current || current === point || !hasCheese(current)) return;
        point = current;
      }
      fire(point);
    }
    if (buffered || (held !== null && aim)) {
      repeatTimer = setTimeout(repeat, Math.max(12, readyAt - performance.now()));
    }
  }

  function press(source, point) {
    if (held !== null || game.complete || menu.open || !point) return;
    sound.unlock();
    held = source;
    setAim(point);
    buffered = point;
    repeat();
  }

  // Sample the whole torch stroke even if the pointer crosses several squares
  // between events. Holding still uses the tool's repeat rate on tough cheese.
  function move(point) {
    const previous = aim;
    if (sameCell(previous, point)) {
      aim = point;
      return;
    }
    setAim(point);
    if (held === null || !point) return;
    if (game.tool === 0) {
      // A new stroke can begin during the previous stroke's cooldown.
      if (buffered && !sameCell(buffered, point) && hasCheese(buffered)) fire(buffered);
      buffered = null;
      // Trace the finger's path from its actual contact, skipping the assisted hit.
      const from = previous?.touchOrigin || previous;
      const dx = from ? point.x - from.x : 0;
      const dy = from ? point.y - from.y : 0;
      const steps = Math.max(1, Math.abs(dx), Math.abs(dy));
      for (let i = steps - 1; i >= 0 && !game.complete; i--) {
        const x = Math.round(point.x - dx * i / steps);
        const y = Math.round(point.y - dy * i / steps);
        if (previous?.touchOrigin && previous.x === x && previous.y === y) continue;
        if (game.cells[y * LEVELS[game.level].size + x]) fire({ x, y });
      }
    }
    repeat();
  }

  function pointerCell(event) {
    const box = canvas.getBoundingClientRect();
    const n = LEVELS[game.level].size;
    const px = event.clientX - box.left, py = event.clientY - box.top;
    const x = Math.floor(px * n / box.width), y = Math.floor(py * n / box.height);
    if (!(x >= 0 && x < n && y >= 0 && y < n)) return null;
    const point = { x, y };
    const w = box.width / n, h = box.height / n;
    const radius = 16;
    if (event.pointerType !== 'touch' || w >= radius) return point;

    // Assist only an initial miss on a small screen. Keep a stationary hold
    // on the same piece and let drags follow the finger without snapping.
    if (event.type !== 'pointerdown') return sameCell(aim?.touchOrigin, point) ? aim : point;
    if (hasCheese(point)) return point;
    let nearest = point, distance = radius ** 2;
    game.cells.forEach((hp, index) => {
      if (!hp) return;
      const col = index % n, row = Math.floor(index / n);
      const d = ((col + .5) * w - px) ** 2 + ((row + .5) * h - py) ** 2;
      if (d <= distance) {
        distance = d;
        nearest = { x: col, y: row, touchOrigin: point };
      }
    });
    return nearest;
  }

  canvas.addEventListener('pointerdown', event => {
    if (event.button !== 0 || held !== null || game.complete || menu.open) return;
    event.preventDefault();
    canvas.setPointerCapture(event.pointerId);
    press(event.pointerId, pointerCell(event));
  });
  canvas.addEventListener('pointermove', event => {
    if (menu.open || game.complete || (held !== null && held !== event.pointerId)) return;
    move(pointerCell(event));
  });
  canvas.addEventListener('pointerup', event => {
    // Touch and pen input may unlock audio only when the contact ends.
    if (event.pointerType === 'touch' || event.pointerType === 'pen') sound.unlock();
    if (held !== event.pointerId) return;
    move(pointerCell(event));
    release();
    if (event.pointerType !== 'mouse') setAim(null);
  });
  canvas.addEventListener('pointerleave', () => { if (held === null) setAim(null); });
  for (const type of ['pointercancel', 'lostpointercapture']) {
    canvas.addEventListener(type, event => { if (held === event.pointerId) clearInput(); });
  }
  canvas.addEventListener('contextmenu', event => event.preventDefault());

  function selectTool(index) {
    land();
    if (game.complete) return;
    const point = aim;
    clearInput();
    if (index !== game.tool) readyAt = 0;
    game.select(index);
    setAim(point);
    render();
    queueSave();
    byId('announce').textContent = TOOLS[index].name + '. ' + descriptions[index];
  }

  const arrows = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] };
  function center() {
    const mid = Math.floor(LEVELS[game.level].size / 2);
    return { x: mid, y: mid };
  }
  window.addEventListener('keydown', event => {
    if (event.altKey || event.metaKey || event.ctrlKey || menu.open || game.complete) return;
    if (['1', '2', '3'].includes(event.key)) {
      if (!event.repeat) {
        sound.unlock();
        sound.play('tap');
        selectTool(Number(event.key) - 1);
      }
      return;
    }
    if (arrows[event.key]) {
      event.preventDefault();
      if (held !== null && held !== 'keys') return;
      canvas.focus({ preventScroll: true });
      const [dx, dy] = arrows[event.key];
      const { x, y } = aim || center();
      const bound = v => Math.min(LEVELS[game.level].size - 1, Math.max(0, v));
      move({ x: bound(x + dx), y: bound(y + dy) });
    } else if ((event.key === ' ' || event.key === 'Enter') && event.target === canvas) {
      event.preventDefault();
      if (!event.repeat) press('keys', aim || center());
    }
  });
  window.addEventListener('keyup', event => {
    if (held === 'keys' && (event.key === ' ' || event.key === 'Enter')) release();
  });
  canvas.addEventListener('focus', () => { if (!aim && !game.complete) setAim(center()); });
  canvas.addEventListener('blur', () => { if (held === 'keys' || held === null) clearInput(); });
  window.addEventListener('blur', clearInput);
  function suspend() {
    clearInput();
    land();
    if (saveTimer || storageFailed) save();
  }
  window.addEventListener('pagehide', suspend);
  window.addEventListener('pageshow', saveIsCurrent);
  window.addEventListener('storage', event => {
    if (event.key === storageKey || event.key === null) saveIsCurrent();
  });
  document.addEventListener('visibilitychange', () => { if (document.hidden) suspend(); });

  function start(index) {
    clearTimeout(winTimer);
    clearInput();
    readyAt = 0;
    game.start(index);
    menu.close();
    board.reset();
    render();
    if (!save()) return;
    byId('announce').textContent = LEVELS[game.level].name + ' board ready.';
  }

  function requestLevel(index) {
    if (game.complete) return;
    const current = LEVELS[game.level];
    if (game.cells.some(hp => hp !== current.hp)) {
      destination = index;
      openPage('confirm');
    } else {
      start(index);
    }
  }

  function action(name, label, color = 'green') {
    return '<button class="press ' + color + '" data-action="' + name + '">' + label + '</button>';
  }

  function shopMarkup() {
    const rows = TOOLS.map(({ name }, i) => {
      const cost = game.cost(i);
      const { damage, cooldown } = game.stats(i);
      const level = game.upgrades[i] + 1;
      const canBuy = cost !== null && cost <= game.coins;
      const label = cost === null ? 'Max' : coin + cost;
      const price = cost === null ? 'at max level' : 'for ' + cost + ' coins';
      return `<div class="upgrade">
        ${icons[i]}
        <div><strong>${name}</strong> <small>Lv. ${level}</small>
          <p>${damage} damage · ${cooldown} ms</p></div>
        <button class="press green" data-action="buy" data-index="${i}"
          aria-label="Upgrade ${name} ${price}" ${canBuy ? '' : 'disabled'}>${label}</button>
      </div>`;
    });
    return `<div class="money shop-coins">${coin}${game.coins.toLocaleString('en-US')}</div>
      <p>Each upgrade adds 1 damage and shortens the time between hits.</p>
      ${rows.join('')}<p class="note">Clear a board to earn coins. Keep your upgrades across all difficulties.</p>
      <div class="actions">${action('close', 'Done')}</div>`;
  }

  function openPage(name) {
    clearInput();
    page = name;
    const level = LEVELS[game.level];
    let title, html;
    if (name === 'changed') {
      title = 'Progress changed';
      html = `<p>Your saved game changed in another tab. Reload to play from the latest save.</p>
        <div class="actions">${action('reload', 'Reload game')}</div>`;
    } else if (name === 'help') {
      title = 'How to play';
      html = `<p>Clear every square of cheese to earn coins. Choose a tool, then click or tap the cheese. Hold to keep firing.</p>
        ${TOOLS.map((tool, i) => `<div class="instruction">${icons[i]}<div><strong>${tool.name}</strong>
          <p>${descriptions[i]}</p></div></div>`).join('')}
        <p class="keyboard">Use 1, 2, 3 to switch tools, arrow keys to aim and Space to fire.</p>
        <p class="note">${storageFailed ? 'Browser storage is off. Progress lasts for this session.' : 'This game saves in this browser on this device.'}</p>
        <div class="actions">${action('close', 'Got it!')}</div>`;
    } else if (name === 'levels') {
      title = 'Difficulty';
      html = LEVELS.map(({ name, hp, size, reward }, i) =>
        `<button class="press level-option" data-action="pick" data-index="${i}" aria-current="${i === game.level}">
          <span>${name}<small>${size} × ${size} · ${hp === 1 ? 'Full' : hp === 2 ? 'Half' : 'Quarter'} damage</small></span>
          <span class="money">${coin}${reward}</span>
        </button>`).join('');
    } else if (name === 'confirm') {
      const same = destination === game.level;
      title = same ? 'Restart level?' : 'Switch to ' + LEVELS[destination].name + '?';
      html = `<p>This will reset your current cheese. You’ll keep your coins and upgrades.</p>
        <div class="actions">${action('close', 'Cancel', '')}${action('start', same ? 'Restart' : 'Switch')}</div>`;
    } else if (name === 'shop') {
      title = 'Upgrades';
      html = shopMarkup();
    } else if (name === 'win') {
      title = 'Cheese cleared!';
      const next = LEVELS[game.level + 1];
      html = `<img class="win-art" src="${byId('mouse').getAttribute('src')}" alt="">
        <p>${level.name} complete!</p>
        <div class="money prize">${coin}+${level.reward}</div>
        <div class="actions">${action('replay', 'Play again', next ? '' : 'green')}
        ${next ? action('advance', 'Next · ' + next.name) : action('levels', 'Choose level', '')}</div>
        <button class="win-shop" data-action="shop">Upgrades</button>`;
    }
    byId('dialog-title').textContent = title;
    content.innerHTML = html;
    byId('dismiss').hidden = name === 'win' || name === 'changed';
    if (!menu.open) menu.showModal();
    menu.scrollTop = 0;
    const focus = content.querySelector('[data-action="advance"], [aria-current="true"]')
      || content.querySelector('button:not(:disabled)');
    focus?.focus({ preventScroll: true });
  }

  function closePage() {
    if (page === 'changed') return;
    if (game.complete) {
      if (page !== 'win') openPage('win');
    } else {
      menu.close();
    }
  }

  function tap() {
    sound.unlock();
    sound.play('tap');
  }

  content.addEventListener('click', event => {
    const button = event.target.closest('[data-action]');
    if (!button || button.disabled) return;
    const index = Number(button.dataset.index);
    if (button.dataset.action === 'buy') {
      if (game.upgrade(index)) {
        sound.unlock();
        sound.play('coin');
        render();
        if (!save()) return;
        content.innerHTML = shopMarkup();
        const next = content.querySelector('[data-index="' + index + '"]');
        (next.disabled ? content.querySelector('[data-action="close"]') : next).focus({ preventScroll: true });
        byId('announce').textContent = TOOLS[index].name + ' upgraded to level ' + (game.upgrades[index] + 1);
      }
      return;
    }
    tap();
    switch (button.dataset.action) {
      case 'reload': window.location.reload(); break;
      case 'close': closePage(); break;
      case 'pick':
        if (game.complete) start(index);
        else if (index === game.level) closePage();
        else requestLevel(index);
        break;
      case 'start': start(destination); break;
      case 'replay': start(game.level); break;
      case 'advance': start(game.level + 1); break;
      case 'levels': openPage('levels'); break;
      case 'shop': openPage('shop'); break;
    }
  });
  menu.addEventListener('cancel', event => { event.preventDefault(); closePage(); });
  menu.addEventListener('click', event => {
    if (event.target !== menu) return;
    const rect = menu.getBoundingClientRect();
    if (event.clientX < rect.left || event.clientX > rect.right ||
        event.clientY < rect.top || event.clientY > rect.bottom) closePage();
  });
  byId('dismiss').addEventListener('click', () => { tap(); closePage(); });

  function bind(button, callback) {
    button.addEventListener('click', () => {
      land();
      if (game.complete || menu.open) return;
      tap();
      callback();
    });
  }
  buttons.forEach((button, i) => bind(button, () => selectTool(i)));
  bind(byId('prev'), () => requestLevel((game.level + LEVELS.length - 1) % LEVELS.length));
  bind(byId('next'), () => requestLevel((game.level + 1) % LEVELS.length));
  bind(byId('level'), () => openPage('levels'));
  bind(byId('restart'), () => requestLevel(game.level));
  bind(byId('help'), () => openPage('help'));
  bind(byId('shop'), () => openPage('shop'));
  byId('sound').addEventListener('click', () => {
    muted = !muted;
    syncSound();
    if (!muted) tap();
    save();
  });

  syncSound();
  render();
  if (game.complete) openPage('win');
})();
