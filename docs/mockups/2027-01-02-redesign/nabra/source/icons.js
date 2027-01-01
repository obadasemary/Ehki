// node icons.js : writes every icon file. Small sizes have their own drawing, not a shrunken big one.
const fs = require('fs'), path = require('path'), m = require('./mark.js'), out = path.join(__dirname, '../icon');
fs.mkdirSync(out, { recursive: true });
const art = {
  1024: [824, .80, m.lines(m.NIGHT)],
  64: [54, .85, m.lines(m.NIGHT, { n: 11, w: 2.4, body: .42, bars: m.BARS[3], bw: 5.6, alpha: 1 })],
  32: [28, .87, m.solid({ ...m.NIGHT, sharp: 1 }, { hole: [31, 18.5, 21] })],
  16: [15, .9, m.solid({ ...m.NIGHT, sharp: 1 }, { hole: [32, 21, 21], bw: 7, bars: [[-11.5, 4], [0, 11], [11.5, 4]] })] };
for (const [s, [tile, share, body]] of Object.entries(art)) {
  const c = s / 2, e = (s - tile) / 2;
  fs.writeFileSync(`${out}/ehki-${s}.svg`, `<svg xmlns="http://www.w3.org/2000/svg" width="${s}" height="${s}" viewBox="0 0 ${s} ${s}"><defs><radialGradient id="night" cx=".4" cy=".28" r=".85"><stop offset="0" stop-color="#244282"/><stop offset="1" stop-color="#0A1226"/></radialGradient></defs><rect x="${e}" y="${e}" width="${tile}" height="${tile}" rx="${tile * .225}" fill="url(#night)"/><rect x="${e + tile * .002}" y="${e + tile * .002}" width="${tile * .996}" height="${tile * .996}" rx="${tile * .223}" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width="${tile * .004}"/><g transform="translate(${c} ${c}) scale(${(tile * share / 2 / 45.6).toFixed(4)})">${body}</g></svg>\n`);
}
const mono = require('./mono.js');
for (const st of ['idle', 'recording', 'thinking']) fs.writeFileSync(`${out}/menubar-${st}.svg`, mono.mono(m, st, '#000', 18).replace(' aria-hidden="true"', '') + '\n');
