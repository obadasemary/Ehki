#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
SET="${1:?Usage: tools/echo-check/run.sh tuning|unseen|measured}"
WORK="${WORK:-$PWD/.work/echo}"
SPEEX=47354aa4ad3d67602f04d2e5d41d0b789dd49a97
FLEURS=https://huggingface.co/datasets/google/fleurs/resolve/70bb2e84b976b7e960aa89f1c648e09c59f894dd/data/ar_eg
TOOLS=tools/echo-check
OUT="$WORK/$SET"
mkdir -p "$OUT" "$WORK/fleurs" "$WORK/speex/speex"

if [ ! -d "$WORK/fleurs/dev" ]; then
  curl -fsSL -o "$WORK/fleurs/dev.tsv" "$FLEURS/dev.tsv"
  curl -fsSL "$FLEURS/audio/dev.tar.gz" | tar -xz -C "$WORK/fleurs"
fi
if [ ! -x "$WORK/others" ]; then
  raw="https://raw.githubusercontent.com/xiph/speexdsp/$SPEEX"
  for file in mdf.c fftwrap.c fftwrap.h smallft.c smallft.h preprocess.c filterbank.c filterbank.h arch.h os_support.h math_approx.h pseudofloat.h cpu_support.h rvv_cpu.h; do
    curl -fsSL -o "$WORK/speex/$file" "$raw/libspeexdsp/$file"
  done
  for file in speex_echo.h speex_preprocess.h speexdsp_types.h; do curl -fsSL -o "$WORK/speex/speex/$file" "$raw/include/speex/$file"; done
  printf '#include <stdint.h>\ntypedef int16_t spx_int16_t;\ntypedef uint16_t spx_uint16_t;\ntypedef int32_t spx_int32_t;\ntypedef uint32_t spx_uint32_t;\n' > "$WORK/speex/speex/speexdsp_config_types.h"
  clang -O3 -w -DFLOATING_POINT -DUSE_SMALLFT -DEXPORT= -I"$WORK/speex" -o "$WORK/others" $TOOLS/others.c "$WORK"/speex/{mdf,fftwrap,smallft,preprocess,filterbank}.c
fi
[ "$SET" != measured ] || [ -d "$OUT/rooms" ] || uv run -q $TOOLS/rooms.py "$OUT/rooms"
uv run -q $TOOLS/make.py "$WORK/fleurs" "$OUT" "$SET"

BUILD=(-Xswiftc -O --scratch-path "$WORK/build")
swift build --build-tests "${BUILD[@]}" 2>&1 | grep -E "error:|Build complete"
step() {
  EHKI_ECHO_FOLDER="$OUT" EHKI_ECHO_STEP="$1" EHKI_ECHO_NAME="${2:-}" \
    EHKI_COHERE="${EHKI_COHERE:-$HOME/Library/Application Support/Ehki/Models/Cohere/cohere-transcribe-2.0-Q8_0.gguf}" \
    swift test --skip-build "${BUILD[@]}" --filter EchoOnThisMac 2>&1 | grep -E "recorded an issue|Test run with|cleaned|dropped" || true
}
step record
uv run -q $TOOLS/compare.py "$WORK/others" "$OUT"
step write alone,theirs,raw & step write nlms,speex,speex-rest & step write meeting & wait
python3 $TOOLS/score.py "$OUT" raw,nlms,speex,speex-rest,meeting
step guard alone,raw
python3 $TOOLS/score.py "$OUT" raw,raw-guarded,alone-guarded
step hour
