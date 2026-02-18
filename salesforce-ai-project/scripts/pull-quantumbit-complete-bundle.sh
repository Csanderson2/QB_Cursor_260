#!/usr/bin/env bash
#
# Pull QuantumBit Complete Solution and all related products and groups in its bundle structure.
# Exports Product2, ProductRelatedComponent, and ProductComponentGroup data to JSON.
#
# Usage: ./scripts/pull-quantumbit-complete-bundle.sh [--output-dir DIR]
#
# Target org: 260_1.31.26@qb.com (or set SF_TARGET_ORG)
#
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
TARGET_ORG="${SF_TARGET_ORG:-260_1.31.26@qb.com}"
OUTPUT_DIR="${ROOT}/data/quantumbit-complete"

QUANTUMBIT_COMPLETE_ID="01tWs00000CJATPIA5"

while [[ $# -gt 0 ]]; do
  case $1 in
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    -o) TARGET_ORG="$2"; shift 2 ;;
    *) echo "Unknown: $1"; shift ;;
  esac
done

[[ -n "$SF_TARGET_ORG" ]] && TARGET_ORG="$SF_TARGET_ORG"

mkdir -p "$OUTPUT_DIR"

echo "=============================================="
echo " Pull QuantumBit Complete Solution Bundle"
echo " Target org: $TARGET_ORG"
echo " Output: $OUTPUT_DIR"
echo "=============================================="
echo ""

# 1. Get root product (QuantumBit Complete Solution)
echo "1. Fetching QuantumBit Complete Solution (Product2)..."
sf data query --query "SELECT Id, Name, ProductCode, Description, IsActive, IsArchived, CreatedDate, LastModifiedDate FROM Product2 WHERE Id = '$QUANTUMBIT_COMPLETE_ID'" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product2-root.json"

# 2. Get all ProductComponentGroups for the bundle
echo "2. Fetching Product Component Groups..."
sf data query --query "SELECT Id, Name, ParentProductId, ParentGroupId, MinBundleComponents, MaxBundleComponents, Sequence, Code, Description FROM ProductComponentGroup WHERE ParentProductId = '$QUANTUMBIT_COMPLETE_ID' ORDER BY Sequence" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product-component-groups.json"

# 3. Get all ProductRelatedComponents (bundle structure) with group info
echo "3. Fetching Bundle Components (ProductRelatedComponent)..."
sf data query --query "SELECT Id, ParentProductId, ChildProductId, ProductComponentGroupId, Sequence, MinQuantity, MaxQuantity, Quantity, IsComponentRequired, IsDefaultComponent, IsQuantityEditable FROM ProductRelatedComponent WHERE ParentProductId = '$QUANTUMBIT_COMPLETE_ID' ORDER BY Sequence NULLS LAST" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product-related-components.json"

# 4. Get all child product IDs and fetch full Product2 records for each
echo "4. Fetching related Product2 records (bundle components)..."
CHILD_IDS=$(jq -r '.result.records[].ChildProductId' "$OUTPUT_DIR/product-related-components.json" 2>/dev/null | sort -u)
if [[ -n "$CHILD_IDS" ]]; then
  # Build SOQL IN clause: ('id1','id2','id3')
  ID_LIST=$(echo "$CHILD_IDS" | tr '\n' ',' | sed 's/,$//')
  IN_CLAUSE="('$(echo "$ID_LIST" | sed "s/,/','/g")')"
  sf data query --query "SELECT Id, Name, ProductCode, Description, IsActive, IsArchived, CreatedDate, LastModifiedDate FROM Product2 WHERE Id IN $IN_CLAUSE" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product2-components.json"
else
  echo '{"result":{"records":[],"totalSize":0}}' > "$OUTPUT_DIR/product2-components.json"
fi

# 5. Retrieve Product2, ProductRelatedComponent, ProductComponentGroup metadata
echo "5. Retrieving Product2 metadata..."
sf project retrieve start -m "CustomObject:Product2" -o "$TARGET_ORG" 2>/dev/null || true

echo ""
echo "=== Export complete ==="
echo ""
echo "Files written to $OUTPUT_DIR/:"
ls -la "$OUTPUT_DIR/"
echo ""
echo "Summary:"
echo "  - product2-root.json: QuantumBit Complete Solution (root product)"
echo "  - product2-components.json: All bundle component products"
echo "  - product-component-groups.json: Option groups (Software, Consumption, Training, etc.)"
echo "  - product-related-components.json: Bundle structure (parent-child relationships)"
echo ""
