"""Copies the app's own texts into strings.js, so the pictures show what people really read."""
import json, pathlib, re
here = pathlib.Path(__file__).resolve().parent
root = next(p for p in here.parents if (p / 'Resources').is_dir())
out = {}
for lang in ('ar', 'de'):
    text = (root / f'Resources/{lang}.lproj/Localizable.strings').read_text()
    out[lang] = {json.loads(f'"{k}"'): json.loads(f'"{v}"') for k, v in re.findall(r'^"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";', text, re.M)}
(here / 'strings.js').write_text('const STR = ' + json.dumps(out, ensure_ascii=False, indent=0) + ';\n')
(here / 'themes.js').write_text('const THEMES = ' + (here / 'themes.json').read_text() + ';\n')
