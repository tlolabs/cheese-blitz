const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { runInNewContext } = require('node:vm');

const source = readFileSync(resolve(__dirname, '../sound.js'), 'utf8');

function audioHarness() {
  const requests = [];
  const starts = [];
  const clock = { time: 0 };
  const navigator = {};
  const param = {
    setTargetAtTime() {}, setValueAtTime() {}, linearRampToValueAtTime() {}, exponentialRampToValueAtTime() {},
  };
  const context = {
    state: 'suspended', sampleRate: 8000, currentTime: 0,
    createGain: () => ({ connect() {}, gain: param }),
    createBuffer: () => ({ getChannelData: () => [] }),
    createOscillator: () => ({ connect() {}, frequency: param, start: at => starts.push(at), stop() {} }),
    resume() {
      const request = Promise.withResolvers();
      requests.push(request);
      return request.promise;
    },
  };
  const sandbox = {
    navigator, Date: { now: () => clock.time },
    AudioContext: class { constructor() { return context; } },
  };
  runInNewContext(source, sandbox);
  return { sound: sandbox.CheeseSound, requests, starts, context, navigator, clock };
}

test('a later gesture can resume sound while the first request is pending and play the cue once', async () => {
  const { sound, requests, starts, context } = audioHarness();
  const first = sound.unlock();
  sound.play('tap');
  const second = sound.unlock();
  assert.equal(requests.length, 2);
  context.state = 'running';
  requests[1].resolve();
  await second;
  assert.equal(starts.length, 1);
  requests[0].resolve();
  await first;
  assert.equal(starts.length, 1);
});

test('a touch without activation waits for the release and only the latest cue plays', async () => {
  const { sound, navigator, requests, starts, context } = audioHarness();
  navigator.userActivation = { isActive: false };
  await sound.unlock();
  sound.play('tap');
  sound.play('coin');
  assert.equal(requests.length, 0);
  navigator.userActivation.isActive = true;
  const release = sound.unlock();
  context.state = 'running';
  requests[0].resolve();
  await release;
  assert.equal(starts.length, 2); // Coin uses two oscillators.
});

test('a rejected resume can retry without replaying an expired cue', async () => {
  const { sound, requests, starts, context, clock } = audioHarness();
  const first = sound.unlock();
  sound.play('tap');
  requests[0].reject(new Error('Audio blocked'));
  await first;
  clock.time += 151;
  const retry = sound.unlock();
  context.state = 'running';
  requests[1].resolve();
  await retry;
  assert.equal(starts.length, 0);
  sound.play('tap');
  assert.equal(starts.length, 1);
});

test('muting drops a queued cue even if sound is re-enabled before resume finishes', async () => {
  const { sound, requests, starts, context } = audioHarness();
  const first = sound.unlock();
  sound.play('tap');
  sound.enable(false);
  await sound.unlock();
  sound.play('tap');
  assert.equal(requests.length, 1);
  sound.enable(true);
  context.state = 'running';
  requests[0].resolve();
  await first;
  assert.equal(starts.length, 0);
  sound.play('tap');
  assert.equal(starts.length, 1);
});
