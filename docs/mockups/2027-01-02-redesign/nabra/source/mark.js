// The Nabra mark. 29 tilted ellipses share one centre; what they all leave open is the almond where the voice sits.
const TAU = Math.PI * 2, rad = d => d * Math.PI / 180;
const loop = (t, o = {}) => {
  const p = t * TAU + (o.phase || 0), s = o.swell ?? 1;
  return { rx: 35 + 10 * s * Math.cos(p), ry: 25 + 12 * s * Math.sin(p), a: -68 + 115 * t + (o.turn || 0) };
};
const reach = (e, th) => { const u = th - rad(e.a); return 1 / Math.hypot(Math.cos(u) / e.rx, Math.sin(u) / e.ry); };
const edge = (th, outer, o) => {
  let r = outer ? 0 : 99;
  for (let i = 0; i <= 90; i++) { const v = reach(loop(i / 90, o), th); r = outer ? Math.max(r, v) : Math.min(r, v); }
  return r;
};
const outline = (f, n = 180) => { let d = ''; for (let i = 0; i < n; i++) { const th = i / n * TAU, r = f(th); d += (i ? 'L' : 'M') + (r * Math.cos(th)).toFixed(2) + ' ' + (r * Math.sin(th)).toFixed(2); } return d + 'Z'; };
const almond = (rx, ry, a, k = 1.72) => th => { const u = th - rad(a); return Math.pow(Math.pow(Math.abs(Math.cos(u)) / rx, k) + Math.pow(Math.abs(Math.sin(u)) / ry, k), -1 / k); };
// The solid form: same silhouette with its corners eased, same tilted opening made wider.
const soft = th => { let s = 0; for (let i = -4; i <= 4; i++) s += edge(th + i * .032, true) * (5 - Math.abs(i)); return s / 25; };
const silhouette = (push = 1, grow = 0) => th => 41.5 + (soft(th) - 41.5) * push + grow;
const BARS = { 5: [[-12, 2.5], [-6, 6.5], [0, 11.5], [6, 5], [12, 2.5]], 3: [[-9, 4.5], [0, 10], [9, 4.5]] };
const bars = (c, list, w) => `<g stroke="${c}" stroke-width="${w}" stroke-linecap="round">${list.map(([x, h]) => `<path d="M${x} ${-h}V${h}"/>`).join('')}</g>`;
let markId = 0;
const ramp = (id, p, x1 = -44, y1 = 12, x2 = 44, y2 = -12) => `<linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}"><stop offset="0" stop-color="${p.en}"/><stop offset="${p.sharp ? .36 : .5}" stop-color="${p.sharp ? p.en2 || p.mid : p.mid}"/>${p.sharp ? `<stop offset=".64" stop-color="${p.ar2 || p.mid}"/>` : ''}<stop offset="1" stop-color="${p.ar}"/></linearGradient>`;
// Large: every line. n lines of width w.
function lines(p, o = {}) {
  const id = 'mk' + markId++, n = o.n || 29, w = o.w || 1.28; let g = '';
  for (let i = 0; i < n; i++) { const e = loop(i / (n - 1), o); g += `<ellipse rx="${e.rx.toFixed(2)}" ry="${e.ry.toFixed(2)}" transform="rotate(${e.a.toFixed(2)})"/>`; }
  return `<defs>${ramp(id, p)}</defs>${o.body ? `<path fill-rule="evenodd" d="${outline(th => edge(th, true))}${outline(th => edge(th, false))}" fill="url(#${id})" opacity="${o.body}"/>` : ''}<g fill="none" stroke="url(#${id})" stroke-width="${w}" opacity="${o.alpha || .9}">${g}</g>${bars(p.voice, o.bars || BARS[5], o.bw || 3.9)}`;
}
// Small: the solid form.
function solid(p, o = {}) {
  const id = 'mk' + markId++, h = o.hole || [30.5, 17.5, 21], f = p.one || `url(#${id})`;
  return `<defs>${p.one ? '' : ramp(id, p)}</defs><path fill-rule="evenodd" d="${outline(silhouette(o.push, o.grow))}${outline(almond(...h))}" fill="${f}"/>${o.bars === 0 ? '' : bars(p.voice || p.one, o.bars || BARS[3], o.bw || 5.4)}`;
}
const svg = (px, body, box = 50, x = '') => `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="${-box} ${-box} ${2 * box} ${2 * box}" ${x} aria-hidden="true">${body}</svg>`;
const NIGHT = { en: '#3FE3FF', mid: '#86AEFF', ar: '#B77BFF', voice: '#F0FBFF', en2: '#5CC4FF', ar2: '#9D92FF' };
const DAY = { en: '#008FC4', mid: '#4B6BE8', ar: '#8B35DE', voice: '#232654', en2: '#2C7FDC', ar2: '#6F50E3' };
if (typeof module !== 'undefined') module.exports = { lines, solid, svg, NIGHT, DAY, BARS, outline, silhouette, almond, edge, bars, ramp };
