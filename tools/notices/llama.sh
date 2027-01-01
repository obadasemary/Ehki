#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT="$PWD"
TAG="$(sed -n 's|^LLAMA_URL=.*/download/\([^/]*\)/.*|\1|p' scripts/engines.sh)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
git clone -q --depth 1 --branch "$TAG" -c advice.detachedHead=false https://github.com/ggml-org/llama.cpp "$TMP/llama"
SSL="$(sed -n 's/.*BORINGSSL_VERSION "\([^"]*\)".*/\1/p' "$TMP/llama/vendor/cpp-httplib/CMakeLists.txt")"
curl -fsSL "https://boringssl.googlesource.com/boringssl/+/refs/tags/$SSL/LICENSE?format=TEXT" | base64 -d > "$TMP/boringssl"
curl -fsSL https://raw.githubusercontent.com/jquesnelle/yarn/master/LICENSE > "$TMP/yarn"
curl -fsSL https://raw.githubusercontent.com/ARM-software/optimized-routines/master/LICENSE > "$TMP/arm"
curl -fsSL https://raw.githubusercontent.com/remarkjs/remark-math/main/license > "$TMP/remark-math"
cd "$TMP/llama/ui/apps/chat"
npm ci --ignore-scripts --no-audit --no-fund --silent
cp "$ROOT/tools/notices/listed.mjs" .
/usr/bin/python3 - "$TMP/modules" <<'PY'
import sys
text = open('vite.config.ts').read()
last = '\t\t\trelativizeBasePlugin()\n'
assert text.count(last) == 1
text = text.replace(last, last.rstrip('\n') + ",\n\t\t\tlisted('" + sys.argv[1] + "')\n")
open('vite.config.ts', 'w').write("import { listed } from './listed.mjs';\n" + text)
PY
npx svelte-kit sync > /dev/null 2>&1
npx vite build > "$TMP/build.log" 2>&1 || { tail -20 "$TMP/build.log" >&2; exit 1; }
find dist/_app/immutable/entry -name 'start.*.js' -o -name 'payload.*.js' | while read -r file; do
  grep -aq "$(basename "$file")" "$ROOT/Vendor/llama/libllama-server-impl.dylib" || { echo "This page is not the one inside llama-server: $(basename "$file")" >&2; exit 1; }
done
/usr/bin/python3 "$ROOT/tools/notices/llama.py" "$TMP" "$TAG" "$ROOT/Licenses"
