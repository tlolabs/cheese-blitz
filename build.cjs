'use strict';

// Put the entire game in one document. Keep the normal source page directly
// playable during development without a server, bundler or package install.
const fs = require('node:fs');
const path = require('node:path');
const read = name => fs.readFileSync(path.join(__dirname, name), 'utf8');
const types = { svg: 'image/svg+xml', woff2: 'font/woff2', webp: 'image/webp' };

let html = read('index.html').replace(/^ *<link rel="preload".*\n/gm, '');
html = html.replace('<link rel="stylesheet" href="style.css">', () => '<style>\n' + read('style.css') + '</style>');
const scripts = [];
html = html.replace(/ *<script src="([\w.-]+)" defer><\/script>\n/g, (_, name) => {
  scripts.push(read(name));
  return '';
});
// Inline scripts have no defer behavior, so they must follow the board markup.
html = html.replace('</body>', () => '<script>\n' + scripts.join('\n') + '</script>\n</body>');
html = html.replace(/assets\/[\w-]+\.(webp|woff2|svg)/g, (file, ext) => {
  const data = fs.readFileSync(path.join(__dirname, file)).toString('base64');
  return 'data:' + types[ext] + ';base64,' + data;
});

const licenses = ['lilita', 'nunito'].map(font => read('assets/' + font + '-LICENSE.txt'));
html = html.replace('</head>', () => '<!--\n' + licenses.join('\n') + '\n-->\n</head>');
if (html.includes('assets/') || scripts.length !== 4) throw Error('Check embedded resources');

// Link previews fetch the artwork separately. Gameplay stays self-contained.
const folder = path.join(__dirname, 'dreamhost');
fs.mkdirSync(folder, { recursive: true });
for (const file of ['cheese-blitz.jpg', 'apple-touch-icon.png']) {
  fs.copyFileSync(path.join(__dirname, file), path.join(folder, file));
}
const output = path.join(folder, 'index.html');
fs.writeFileSync(output, html);
console.log('Built ' + output + ' (' + Buffer.byteLength(html) + ' bytes)');
