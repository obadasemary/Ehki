#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT=.work/promo
mkdir -p "$OUT"
S=Sources/Ehki
swiftc -O -swift-version 6 -o "$OUT/render" tools/promo/*.swift \
  "$S"/{Qandeel,QandeelMovements,MarkShape,MarkView,IntroWords,Theme{Table,Icon,s}}.swift
