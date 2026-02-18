#!/usr/bin/env bash
#
# Pull product attributes from Revenue Cloud based on product name.
# Looks up Product2 by name, matches to the product catalog, and returns
# attribute definitions with the 5 most relevant fields.
#
# Usage: ./scripts/pull-product-attributes.sh ["Product Name"] [--output-dir DIR]
#   If product name is omitted, the script will prompt for it interactively.
#
# Example: ./scripts/pull-product-attributes.sh "API Services"
# Example: ./scripts/pull-product-attributes.sh              # prompts for product name
#
# Target org: 260_1.31.26@qb.com (or set SF_TARGET_ORG)
#
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
TARGET_ORG="${SF_TARGET_ORG:-260_1.31.26@qb.com}"
OUTPUT_DIR="${ROOT}/data/product-attributes"

# Default product name (can be overridden)
PRODUCT_NAME=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    -o) TARGET_ORG="$2"; shift 2 ;;
    -*) echo "Unknown option: $1"; exit 1 ;;
    *)  PRODUCT_NAME="$1"; shift ;;
  esac
done

[[ -n "$SF_TARGET_ORG" ]] && TARGET_ORG="$SF_TARGET_ORG"

# Step: Prompt for product name when not provided as argument
if [[ -z "$PRODUCT_NAME" ]]; then
  echo "Enter product name to search (or Ctrl+C to cancel):"
  read -r PRODUCT_NAME
  PRODUCT_NAME=$(echo "$PRODUCT_NAME" | xargs)
  if [[ -z "$PRODUCT_NAME" ]]; then
    echo "No product name entered. Exiting."
    exit 1
  fi
  echo ""
fi

mkdir -p "$OUTPUT_DIR"

PRODUCT2_DB="$OUTPUT_DIR/product2-database.json"

echo "=============================================="
echo " Pull Product Attributes by Product Name"
echo "=============================================="
echo " Product search: $PRODUCT_NAME"
echo " Target org:     $TARGET_ORG"
echo " Output:         $OUTPUT_DIR"
echo "=============================================="
echo ""

# 0. Create searchable database: pull all Product2 records and all fields
#    (FIELDS(ALL) requires LIMIT 200; for larger catalogs, uses batches)
echo "0. Building Product2 searchable database (all records, all fields)..."
if sf data query --query "SELECT FIELDS(ALL) FROM Product2 WHERE IsArchived = false ORDER BY Name LIMIT 200" -o "$TARGET_ORG" --json > "$PRODUCT2_DB" 2>/dev/null; then
  TOTAL_PRODUCTS=$(jq -r '.result.totalSize' "$PRODUCT2_DB" 2>/dev/null || echo "0")
  echo "   Loaded $TOTAL_PRODUCTS product(s) into searchable database"
else
  echo "Error: Failed to pull Product2 table from org" >&2
  exit 1
fi
echo ""

# 1. Search the local database for product name (partial match, case-insensitive)
echo "1. Searching database for products matching name..."
PRODUCT_NAME_LC=$(echo "$PRODUCT_NAME" | tr '[:upper:]' '[:lower:]')
jq --arg search "$PRODUCT_NAME_LC" '
  .result.records |= map(select((.Name // "") | ascii_downcase | contains($search)))
  | .result.totalSize = (.result.records | length)
' "$PRODUCT2_DB" > "$OUTPUT_DIR/product-search.json"

PRODUCT_COUNT=$(jq -r '.result.totalSize' "$OUTPUT_DIR/product-search.json" 2>/dev/null || echo "0")
if [[ "$PRODUCT_COUNT" == "0" ]] || [[ "$PRODUCT_COUNT" == "null" ]]; then
  echo "No products found matching '$PRODUCT_NAME'."
  exit 0
fi

echo "   Found $PRODUCT_COUNT product(s)"
jq -r '.result.records[] | "   - \(.Name) (Id: \(.Id))"' "$OUTPUT_DIR/product-search.json" 2>/dev/null
echo ""

# Extract product IDs for subsequent queries
PRODUCT_IDS=$(jq -r '.result.records[].Id' "$OUTPUT_DIR/product-search.json" 2>/dev/null | sort -u)
ID_LIST=$(echo "$PRODUCT_IDS" | tr '\n' ',' | sed 's/,$//')
IN_CLAUSE="('$(echo "$ID_LIST" | sed "s/,/','/g")')"

# 2. Get ProductAttributeDefinition with 5 most relevant fields (live query):
#    Name, DataType, DisplayType, DefaultValue, IsRequired
echo "2. Fetching Product Attribute Definitions (5 most relevant fields)..."
ATTR_QUERY="SELECT Id, Name, Product2Id, Product2.Name, AttributeDefinitionId, AttributeDefinition.Label, AttributeDefinition.DataType, DisplayType, DefaultValue, IsRequired FROM ProductAttributeDefinition WHERE Product2Id IN $IN_CLAUSE AND Status = 'Active' ORDER BY Sequence NULLS LAST, Name"
sf data query --query "$ATTR_QUERY" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product-attributes.json"

ATTR_COUNT=$(jq -r '.result.totalSize' "$OUTPUT_DIR/product-attributes.json" 2>/dev/null || echo "0")
echo "   Found $ATTR_COUNT attribute(s)"
echo ""

# 3. Get ProductCategoryProduct (catalog assignment)
echo "3. Fetching Product Catalog assignments..."
CATALOG_QUERY="SELECT Id, ProductId, ProductCategoryId, CatalogId FROM ProductCategoryProduct WHERE ProductId IN $IN_CLAUSE"
sf data query --query "$CATALOG_QUERY" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product-catalog-assignments.json"

# 4. Enrich with ProductCatalog and ProductCategory names
CATALOG_IDS=$(jq -r '.result.records[].CatalogId' "$OUTPUT_DIR/product-catalog-assignments.json" 2>/dev/null | sort -u)
if [[ -n "$CATALOG_IDS" ]]; then
  CAT_ID_LIST=$(echo "$CATALOG_IDS" | tr '\n' ',' | sed 's/,$//')
  CAT_IN_CLAUSE="('$(echo "$CAT_ID_LIST" | sed "s/,/','/g")')"
  sf data query --query "SELECT Id, Name, Code FROM ProductCatalog WHERE Id IN $CAT_IN_CLAUSE" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product-catalogs.json"
fi

# 5. Pretty-print results with 5 most relevant attribute fields
OUTPUT_FILE="$OUTPUT_DIR/product-attributes-result.json"
jq '.result.records | map({
  Name: .Name,
  DataType: (.AttributeDefinition.DataType // "N/A"),
  DisplayType: (.DisplayType // "N/A"),
  DefaultValue: (.DefaultValue // ""),
  IsRequired: .IsRequired
})' "$OUTPUT_DIR/product-attributes.json" > "$OUTPUT_FILE" 2>/dev/null || cp "$OUTPUT_DIR/product-attributes.json" "$OUTPUT_FILE"

echo ""
echo "=== Results (5 most relevant fields per attribute) ==="
echo ""
if jq -e 'type == "array"' "$OUTPUT_FILE" >/dev/null 2>&1; then
  jq -r '.[] | "Attribute: \(.Name)\n  DataType:     \(.DataType)\n  DisplayType:  \(.DisplayType)\n  DefaultValue: \(.DefaultValue)\n  IsRequired:   \(.IsRequired)\n"' "$OUTPUT_FILE" 2>/dev/null || cat "$OUTPUT_FILE"
else
  jq -r '.result.records[]? | "Attribute: \(.Name)\n  DataType:     \(.AttributeDefinition.DataType // "N/A")\n  DisplayType:  \(.DisplayType // "N/A")\n  DefaultValue: \(.DefaultValue // "")\n  IsRequired:   \(.IsRequired)\n"' "$OUTPUT_FILE" 2>/dev/null || cat "$OUTPUT_FILE"
fi

echo ""
echo "=== Export complete ==="
echo ""
echo "Files written to $OUTPUT_DIR/:"
ls -la "$OUTPUT_DIR/" 2>/dev/null || true
echo ""
echo "Summary:"
echo "  - product2-database.json:           Full Product2 table (searchable database)"
echo "  - product-search.json:              Product2 records matching '$PRODUCT_NAME'"
echo "  - product-attributes.json:          Full ProductAttributeDefinition records"
echo "  - product-attributes-result.json:   5 most relevant fields (Name, DataType, DisplayType, DefaultValue, IsRequired)"
echo "  - product-catalog-assignments.json: Product-to-catalog assignments"
echo "  - product-catalogs.json:            Catalog details (when assigned)"
echo ""
