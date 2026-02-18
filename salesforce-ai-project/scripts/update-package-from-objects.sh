#!/usr/bin/env bash
#
# Updates package.xml CustomObject section with all objects from objects.json.
# Run: sf org list metadata --metadata-type CustomObject --output-file objects.json
# Then: ./scripts/update-package-from-objects.sh
#
set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
OBJECTS_JSON="$ROOT/objects.json"
PACKAGE_XML="$ROOT/manifest/package.xml"

if [[ ! -f "$OBJECTS_JSON" ]]; then
  echo "Error: objects.json not found. Run first: sf org list metadata --metadata-type CustomObject --output-file objects.json"
  exit 1
fi

# Extract fullName values, sort, dedupe
OBJECTS=$(jq -r '.[].fullName' "$OBJECTS_JSON" | sort -u)

# Build members XML
MEMBERS_XML="    <members>*</members>"
while IFS= read -r name; do
  [[ -z "$name" ]] && continue
  MEMBERS_XML="$MEMBERS_XML"$'\n'"    <members>$name</members>"
done <<< "$OBJECTS"

# Count objects
COUNT=$(echo "$OBJECTS" | grep -c . || true)

# Create new CustomObject block
CUSTOM_OBJECT_BLOCK="  <!-- All custom + standard objects (generated from objects.json) -->
  <types>
${MEMBERS_XML}
    <name>CustomObject</name>
  </types>"

# Use awk to replace the CustomObject block in package.xml
awk -v block="$CUSTOM_OBJECT_BLOCK" '
  /<!-- All custom.*objects.*-->/ { in_custom=1; print block; next }
  in_custom && /<name>CustomObject<\/name>/ { in_custom=0; next }
  in_custom { next }
  { print }
' "$PACKAGE_XML" > "$PACKAGE_XML.tmp" && mv "$PACKAGE_XML.tmp" "$PACKAGE_XML"

echo "Updated $PACKAGE_XML with $COUNT CustomObject members."
