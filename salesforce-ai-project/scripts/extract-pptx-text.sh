#!/usr/bin/env bash
# Extract all text from a .pptx file (by slide) for translation.
# Usage: ./scripts/extract-pptx-text.sh [path/to/file.pptx]
# Output: writes to data/pptx-extracted-text.txt

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
OUTPUT_DIR="${ROOT}/data"
PPTX="${1:-$ROOT/Revenue Management 機能解説 - Revenue Management Intelligence.pptx}"
OUTPUT_FILE="${OUTPUT_DIR}/pptx-extracted-text.txt"

[[ ! -f "$PPTX" ]] && { echo "File not found: $PPTX"; exit 1; }
mkdir -p "$OUTPUT_DIR"

echo "Extracting text from: $PPTX"
echo "Output: $OUTPUT_FILE"
echo ""

{
  echo "=== Extracted text for translation (slide by slide) ==="
  echo ""

  for i in $(seq 1 99); do
    XML="ppt/slides/slide${i}.xml"
    SLIDE_TEXT=$(unzip -p "$PPTX" "$XML" 2>/dev/null) || break
    echo "--- Slide $i ---"
    ( echo "$SLIDE_TEXT" | grep -oE '<a:t>[^<]*</a:t>' | sed 's/<[^>]*>//g' | while read -r line; do
      [[ -n "$line" ]] && echo "$line"
    done ) || true
    echo ""
  done
} > "$OUTPUT_FILE"

echo "Done. Total lines: $(wc -l < "$OUTPUT_FILE")"
