"""Contrast of every text and graphic pair in every theme. Text needs 4.5, graphics 3."""
import json, pathlib
T = json.loads((pathlib.Path(__file__).parent / 'themes.json').read_text())
TEXT = [('ink', 'page'), ('ink', 'rail'), ('ink', 'card'), ('ink', 'wash'), ('dim', 'page'), ('dim', 'card'), ('link', 'page'), ('link', 'card'), ('link', 'wash'),
        ('page', 'ink'), ('danger', 'card'), ('danger', 'page'), ('warning', 'warningWash'), ('good', 'page'), ('good', 'card')]
SHAPE = [(f, b) for f in ('english', 'arabic', 'blend', 'accent', 'voice') for b in ('page', 'card')]
def lum(h):
    v = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    v = [x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4 for x in v]
    return .2126 * v[0] + .7152 * v[1] + .0722 * v[2]
def ratio(a, b):
    x, y = sorted((lum(a), lum(b)), reverse=True)
    return (x + .05) / (y + .05)
bad = n = 0
for name, theme in T.items():
    for mode in ('light', 'dark'):
        c, low = theme[mode], {}
        for kind, pairs, need in (('text', TEXT, 4.5), ('shape', SHAPE, 3)):
            got = [(ratio(c[f], c[b]), f, b) for f, b in pairs]
            low[kind] = min(got)
            n += len(got)
            for r, f, b in got:
                if r < need: bad += 1; print(f'  LOW {name} {mode}: {f} on {b} = {r:.2f}, needs {need}')
        print(f"{name:10} {mode:5} lowest text {low['text'][0]:.2f} ({low['text'][1]} on {low['text'][2]}), lowest shape {low['shape'][0]:.2f} ({low['shape'][1]} on {low['shape'][2]})")
print(f'{n} pairs, {bad} too low')
raise SystemExit(bad > 0)
