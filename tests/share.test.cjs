const test = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { JSDOM } = require('jsdom');
const { loadImage } = require('@napi-rs/canvas');

const root = resolve(__dirname, '..');
const site = 'https://cheese.tlolabs.com/';
for (const folder of ['.', 'dreamhost']) {
  test(folder + '/index.html exposes the sharing card without JavaScript', async t => {
    const read = file => readFileSync(resolve(root, folder, file));
    const html = read('index.html');
    assert.ok(html.length < 1_000_000, 'Keep the page within the Messages preview size limit');
    const { window } = new JSDOM(html);
    t.after(() => window.close());
    const head = window.document.head;
    const og = key => head.querySelector('meta[property="og:' + key + '"]').content;
    assert.equal(head.querySelector('link[rel="canonical"]').getAttribute('href'), site);
    assert.equal(og('url'), site);
    assert.equal(og('title'), 'Cheese Blitz!');
    assert.ok(og('description').trim());
    assert.ok(og('image:alt').trim());
    assert.equal(og('image:type'), 'image/jpeg');

    const icon = head.querySelector('link[rel="apple-touch-icon"]');
    assert.equal(og('image'), site + 'cheese-blitz.jpg');
    assert.equal(icon.getAttribute('href'), site + 'apple-touch-icon.png');
    if (folder === 'dreamhost') {
      for (const file of ['cheese-blitz.jpg', 'apple-touch-icon.png']) {
        assert.deepEqual(read(file), readFileSync(resolve(root, file)));
      }
    }
    const preview = await loadImage(read('cheese-blitz.jpg'));
    assert.ok(preview.width >= 900);
    assert.equal(preview.width, Number(og('image:width')));
    assert.equal(preview.height, Number(og('image:height')));
    const touch = await loadImage(read('apple-touch-icon.png'));
    assert.equal(icon.getAttribute('sizes'), touch.width + 'x' + touch.height);
    assert.deepEqual([touch.width, touch.height], [180, 180]);
  });
}
