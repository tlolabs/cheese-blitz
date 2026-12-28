(() => {
  'use strict';

  let enabled = true;
  let context, output, noise, pending;
  let lastTorch = -Infinity;

  function enable(value) {
    enabled = Boolean(value);
    pending = null;
    if (output) output.gain.setTargetAtTime(enabled ? 1 : 0, context.currentTime, 0.004);
  }

  // Called on a user gesture. A blocked audio device should never block play.
  async function unlock() {
    const Audio = globalThis.AudioContext || globalThis.webkitAudioContext;
    if (!enabled || !Audio) return;
    try {
      if (!context || context.state === 'closed') {
        context = new Audio();
        pending = null;
        output = context.createGain();
        output.connect(context.destination);
        lastTorch = -Infinity;
        noise = context.createBuffer(1, Math.ceil(context.sampleRate / 2), context.sampleRate);
        const data = noise.getChannelData(0);
        for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
      }
      // Touch-down can precede user activation. A pending resume must not
      // prevent a new attempt on touch-up or the next activating gesture.
      if (context.state !== 'running') {
        if (globalThis.navigator?.userActivation?.isActive === false) return;
        const current = context;
        await current.resume();
        if (current !== context || current.state !== 'running') return;
      }
      const cue = pending;
      pending = null;
      if (cue && Date.now() - cue.time < 150) play(cue.name);
    } catch {
      // Let the next user gesture retry.
    }
  }

  // Oscillators sweep in pitch, noise sweeps through a filter. Every source
  // has a short attack, a smooth decay and a scheduled stop, including on mute.
  function sweep(type, start, end, duration, volume, delay = 0, attack = 0.005) {
    const at = context.currentTime + delay;
    const gain = context.createGain();
    let source, pitch;
    if (type === 'sine' || type === 'triangle') {
      source = context.createOscillator();
      source.type = type;
      source.connect(gain);
      pitch = source.frequency;
    } else {
      source = context.createBufferSource();
      source.buffer = noise;
      const filter = context.createBiquadFilter();
      filter.type = type;
      source.connect(filter);
      filter.connect(gain);
      pitch = filter.frequency;
    }
    pitch.setValueAtTime(start, at);
    pitch.exponentialRampToValueAtTime(end, at + duration);
    gain.gain.setValueAtTime(0, at);
    gain.gain.linearRampToValueAtTime(volume, at + attack);
    gain.gain.exponentialRampToValueAtTime(0.0001, at + duration);
    gain.connect(output);
    source.start(at);
    source.stop(at + duration);
  }

  function play(name) {
    if (!enabled || !context) return;
    if (context.state !== 'running') {
      pending = { name, time: Date.now() };
      return;
    }
    pending = null;
    switch (name) {
      case 'tap':
        sweep('sine', 430, 730, 0.085, 0.075);
        break;
      case 'torch':
        if (context.currentTime - lastTorch < 0.075) return;
        lastTorch = context.currentTime;
        sweep('lowpass', 1600, 450, 0.23, 0.14, 0, 0.025);
        sweep('sine', 240 + Math.random() * 160, 790, 0.085, 0.037, 0.015);
        break;
      case 'bomb':
        sweep('triangle', 175, 42, 0.39, 0.18);
        sweep('lowpass', 2500, 160, 0.44, 0.26);
        break;
      case 'slice':
        sweep('bandpass', 550, 3300, 0.19, 0.12, 0, 0.052);
        sweep('bandpass', 2200, 480, 0.15, 0.065, 0.09, 0.028);
        break;
      case 'coin':
        sweep('sine', 980, 1950, 0.29, 0.07);
        sweep('sine', 1670, 3200, 0.15, 0.027);
        break;
      case 'win':
        sweep('sine', 380, 72, 0.2, 0.15);
        sweep('lowpass', 3300, 550, 0.45, 0.23);
        for (let i = 0; i < 10; i++) {
          sweep('bandpass', 850 + Math.random() * 2700, 550, 0.09, 0.09, 0.05 + Math.random() * 0.36);
        }
        break;
    }
  }

  globalThis.CheeseSound = { enable, unlock, play };
})();
