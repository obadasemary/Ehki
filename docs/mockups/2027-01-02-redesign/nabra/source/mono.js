// Menu bar: one colour. Idle is open with a resting voice, recording is filled with the voice cut out, thinking is two halves.
function mono(m, st, c, px = 18, turn = 0) {
  const id = 'cut' + Math.random().toString(36).slice(2, 8), all = '<rect x="-60" y="-60" width="120" height="120" fill="#fff"/>';
  let b;
  if (st == 'idle') b = m.solid({ one: c }, { hole: [32, 22, 21], bars: [[-13, .1], [0, .1], [13, .1]], bw: 10 });
  if (st == 'recording') b = `<mask id="${id}">${all}${m.bars('#000', [[-17, 7], [0, 18], [17, 7]], 9)}</mask><path mask="url(#${id})" d="${m.outline(m.silhouette(1, 2))}" fill="${c}"/>`;
  if (st == 'thinking') b = `<mask id="${id}">${all}<path d="M14 -60L-14 60" stroke="#000" stroke-width="10"/></mask><g transform="rotate(${turn})"><g mask="url(#${id})">${m.solid({ one: c }, { hole: [32, 22, 21], bars: 0 })}</g></g>`;
  return m.svg(px, b, 47);
}
if (typeof module !== 'undefined') module.exports = { mono };
