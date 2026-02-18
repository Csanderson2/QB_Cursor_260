#!/usr/bin/env bash
#
# Link QuantumBit Complete Solution bundle (products, components, groups) to a
# vertical derived from the URL you provide. Product and group names come
# ONLY from the source URL you paste (JSON-LD, headings, nav, sections).
#
# Step 0: Load Fortune 1000 vertical taxonomy (industries grouped into high-level
# verticals). This taxonomy informs vertical inference and product naming.
#
# If too few names are found on the page, the script generates additional names
# from the taxonomy's vertical-specific naming themes.
#
# Prerequisite: Run pull-quantumbit-complete-bundle.sh first.
# Usage: ./scripts/link-quantumbit-to-hls-vertical.sh [--no-pull] [--source-url URL] [--output-dir DIR]
#
# Target org: 260_1.31.26@qb.com (or set SF_TARGET_ORG)
#
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
TARGET_ORG="${SF_TARGET_ORG:-260_1.31.26@qb.com}"
OUTPUT_DIR="${ROOT}/data/quantumbit-complete"
TAXONOMY_FILE="${ROOT}/data/fortune1000-verticals.conf"
DO_PULL=true
SOURCE_URL=""
# Placeholder shown in prompt; replaced with the URL the user pastes when they run the script
DEFAULT_SOURCE_URL="https://your-company.com/products"

# IDs from QuantumBit org structure
QUANTUMBIT_COMPLETE_ID="01tWs00000CJATPIA5"
QB_SOFTWARE_CATALOG_ID="0ZSWs000000pnGPOAY"

# Vertical name placeholder; set from URL after SOURCE_URL is known
VERTICAL_NAME=""

while [[ $# -gt 0 ]]; do
  case $1 in
    --no-pull)      DO_PULL=false; shift ;;
    --source-url)   SOURCE_URL="$2"; shift 2 ;;
    --output-dir)   OUTPUT_DIR="$2"; shift 2 ;;
    -o)             TARGET_ORG="$2"; shift 2 ;;
    *)              echo "Unknown: $1"; shift ;;
  esac
done

[[ -n "$SF_TARGET_ORG" ]] && TARGET_ORG="$SF_TARGET_ORG"

# ---- Step 0: Load Fortune 1000 vertical taxonomy ----
# Groups Fortune 1000 sectors/industries into high-level verticals. Informs vertical
# inference and product naming. Max 100 verticals.
echo "Step 0: Loading Fortune 1000 vertical taxonomy..."
VERTICAL_NAME="General"
VERTICAL_NAMES_THEMES=""
if [[ -f "$TAXONOMY_FILE" ]]; then
  TAXONOMY_COUNT=$(grep -c '^NAME=' "$TAXONOMY_FILE" 2>/dev/null || echo 0)
  echo "   Loaded $TAXONOMY_COUNT verticals from $TAXONOMY_FILE"
else
  echo "   Warning: Taxonomy file not found at $TAXONOMY_FILE; using built-in fallback."
fi
echo ""

# Prompt for source URL if not provided (and stdin is a TTY).
if [[ -z "$SOURCE_URL" ]]; then
  if [[ -t 0 ]]; then
    echo "Enter URL for source material (page with product catalog / products and services the business sells):"
    echo -n "[$DEFAULT_SOURCE_URL]: "
    read -r SOURCE_URL
    # Use pasted URL; if user just pressed Enter, keep placeholder as the value to use
    [[ -z "$SOURCE_URL" ]] && SOURCE_URL="$DEFAULT_SOURCE_URL"
  else
    [[ -z "$SOURCE_URL" ]] && SOURCE_URL="$DEFAULT_SOURCE_URL"
  fi
fi
echo "Using source material from: $SOURCE_URL"

# Infer vertical from URL and page content using Fortune 1000 taxonomy
if [[ -n "$SOURCE_URL" ]] && [[ -f "$TAXONOMY_FILE" ]]; then
  URL_LOWER=$(echo "$SOURCE_URL" | tr '[:upper:]' '[:lower:]')
  PAGE_SNIPPET=""
  if command -v curl >/dev/null 2>&1; then
    PAGE_SNIPPET=$(curl -sL -m 8 "$SOURCE_URL" 2>/dev/null | head -c 12000 | tr '[:upper:]' '[:lower:]') || true
  fi
  COMBINED="$URL_LOWER $PAGE_SNIPPET"
  CURR_NAME=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^NAME=(.+)$ ]]; then
      CURR_NAME="${BASH_REMATCH[1]}"
      continue
    fi
    if [[ "$line" =~ ^KEYWORDS=(.*)$ ]]; then
      KEYWORDS="${BASH_REMATCH[1]}"
      if [[ -n "$KEYWORDS" ]]; then
        IFS='|' read -ra KWS <<< "$KEYWORDS"
        for kw in "${KWS[@]}"; do
          kw_trimmed=$(echo "$kw" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
          [[ -z "$kw_trimmed" ]] && continue
          if echo "$COMBINED" | grep -qi "$kw_trimmed"; then
            VERTICAL_NAME="$CURR_NAME"
            break 2
          fi
        done
      fi
    fi
  done < "$TAXONOMY_FILE" 2>/dev/null || true

  # Get NAMES for matched vertical
  CURR_NAME=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^NAME=(.+)$ ]]; then
      CURR_NAME="${BASH_REMATCH[1]}"
      continue
    fi
    if [[ "$line" =~ ^NAMES=(.*)$ ]] && [[ "$CURR_NAME" == "$VERTICAL_NAME" ]]; then
      VERTICAL_NAMES_THEMES=$(echo "${BASH_REMATCH[1]}" | tr '|' '\n' | grep -v '^$')
      break
    fi
  done < "$TAXONOMY_FILE" 2>/dev/null || true
elif [[ -n "$SOURCE_URL" ]]; then
  URL_LOWER=$(echo "$SOURCE_URL" | tr '[:upper:]' '[:lower:]')
  PAGE_SNIPPET=$(curl -sL -m 8 "$SOURCE_URL" 2>/dev/null | head -c 12000 | tr '[:upper:]' '[:lower:]') || true
  COMBINED="$URL_LOWER $PAGE_SNIPPET"
  case "$COMBINED" in
    *agriculture*|*farming*|*forage*|*hay*|*baler*) VERTICAL_NAME="Agriculture" ;;
    *landscap*|*tree*care*|*arborist*|*excavat*|*stump*) VERTICAL_NAME="Landscaping and Equipment" ;;
    *health*|*pharma*|*medical*|*biotech*|*healthcare*) VERTICAL_NAME="Health and Life Sciences" ;;
    *retail*|*ecommerce*|*shop*|*store*) VERTICAL_NAME="Retail" ;;
    *financial*|*bank*|*insurance*|*wealth*) VERTICAL_NAME="Financial Services" ;;
    *technology*|*software*|*cloud*|*saas*) VERTICAL_NAME="Technology" ;;
    *) VERTICAL_NAME="General" ;;
  esac
  VERTICAL_NAMES_THEMES=$'Professional Services\nCustomer Support\nProduct Solutions\nTechnical Services\nConsulting\nImplementation\nTraining Programs\nSupport Services\nAccount Management\nProject Management\nBusiness Solutions\nEnterprise Services'
fi

if [[ -z "$VERTICAL_NAMES_THEMES" ]] && [[ -f "$TAXONOMY_FILE" ]]; then
  CURR_NAME=""
  while IFS= read -r line; do
    if [[ "$line" =~ ^NAME=(.+)$ ]]; then CURR_NAME="${BASH_REMATCH[1]}"; fi
    if [[ "$line" =~ ^NAMES=(.*)$ ]] && [[ "$CURR_NAME" == "$VERTICAL_NAME" ]]; then
      VERTICAL_NAMES_THEMES=$(echo "${BASH_REMATCH[1]}" | tr '|' '\n' | grep -v '^$')
      break
    fi
  done < "$TAXONOMY_FILE" 2>/dev/null || true
fi
[[ -z "$VERTICAL_NAMES_THEMES" ]] && VERTICAL_NAMES_THEMES=$'Professional Services\nCustomer Support\nProduct Solutions\nTechnical Services\nConsulting\nImplementation\nTraining Programs\nSupport Services'

echo "Vertical (from Fortune 1000 taxonomy): $VERTICAL_NAME"
echo ""

if [[ "$DO_PULL" == "true" ]]; then
  echo "Running pull-quantumbit-complete-bundle.sh first..."
  SF_TARGET_ORG="$TARGET_ORG" "$SCRIPT_DIR/pull-quantumbit-complete-bundle.sh" --output-dir "$OUTPUT_DIR"
  echo ""
fi

if [[ ! -f "$OUTPUT_DIR/product2-root.json" ]] || [[ ! -f "$OUTPUT_DIR/product-related-components.json" ]] || [[ ! -f "$OUTPUT_DIR/product-component-groups.json" ]]; then
  echo "Error: Required data files not found. Run pull-quantumbit-complete-bundle.sh first."
  exit 1
fi

echo "=============================================="
echo " Link QuantumBit Complete to $VERTICAL_NAME"
echo " Target org: $TARGET_ORG"
echo "=============================================="
echo ""

# 0. Fetch all products (root + components) so we have current Id and Name
echo "0. Fetching all products (root + components)..."
ROOT_ID=$(jq -r '.result.records[0].Id // empty' "$OUTPUT_DIR/product2-root.json" 2>/dev/null)
COMPONENT_IDS=$(jq -r '.result.records[].ChildProductId' "$OUTPUT_DIR/product-related-components.json" 2>/dev/null | sort -u)
ALL_IDS="$ROOT_ID"
[[ -n "$COMPONENT_IDS" ]] && ALL_IDS=$(echo -e "$ROOT_ID\n$COMPONENT_IDS" | sort -u)
ID_LIST=$(echo "$ALL_IDS" | tr '\n' ',' | sed 's/,$//')
IN_CLAUSE="('$(echo "$ID_LIST" | sed "s/,/','/g")')"
sf data query --query "SELECT Id, Name, ProductCode, Description FROM Product2 WHERE Id IN $IN_CLAUSE" -o "$TARGET_ORG" --json > "$OUTPUT_DIR/product2-all.json"
PRODUCT_COUNT=$(jq '.result.records | length' "$OUTPUT_DIR/product2-all.json" 2>/dev/null || echo 0)
echo "   Fetched $PRODUCT_COUNT products"
echo ""

# 1. Create or find ProductCategory for this vertical
VERTICAL_ESC=$(echo "$VERTICAL_NAME" | sed "s/'/'\\\\''/g")
VERTICAL_SOQL=$(echo "$VERTICAL_NAME" | sed "s/'/''/g")
echo "1. Creating/finding ProductCategory: $VERTICAL_NAME..."
HLS_CATEGORY_ID=$(sf data query --query "SELECT Id FROM ProductCategory WHERE Name = '$VERTICAL_SOQL' AND CatalogId = '$QB_SOFTWARE_CATALOG_ID' LIMIT 1" -o "$TARGET_ORG" --json 2>/dev/null | jq -r '.result.records[0].Id // empty')

if [[ -z "$HLS_CATEGORY_ID" ]]; then
  VERTICAL_DESC="Products and services for $VERTICAL_NAME. Source: $SOURCE_URL"
  VERTICAL_DESC_ESC=$(echo "$VERTICAL_DESC" | sed "s/'/'\\\\''/g")
  sf data create record --sobject ProductCategory \
    --values "Name='$VERTICAL_ESC' CatalogId='$QB_SOFTWARE_CATALOG_ID' Description='$VERTICAL_DESC_ESC'" \
    -o "$TARGET_ORG" > /dev/null 2>&1
  HLS_CATEGORY_ID=$(sf data query --query "SELECT Id FROM ProductCategory WHERE Name = '$VERTICAL_SOQL' AND CatalogId = '$QB_SOFTWARE_CATALOG_ID' LIMIT 1" -o "$TARGET_ORG" --json 2>/dev/null | jq -r '.result.records[0].Id')
  echo "   Created ProductCategory: $HLS_CATEGORY_ID"
else
  echo "   Found existing ProductCategory: $HLS_CATEGORY_ID"
fi
echo ""

# 2. Collect all Product IDs (root + components)
ROOT_ID=$(jq -r '.result.records[0].Id // empty' "$OUTPUT_DIR/product2-root.json" 2>/dev/null)
COMPONENT_IDS=$(jq -r '.result.records[].ChildProductId' "$OUTPUT_DIR/product-related-components.json" 2>/dev/null | sort -u)
ALL_PRODUCT_IDS="$ROOT_ID"
[[ -n "$COMPONENT_IDS" ]] && ALL_PRODUCT_IDS=$(echo -e "$ROOT_ID\n$COMPONENT_IDS" | sort -u)

# 3. Create ProductCategoryProduct for each product (link to vertical category)
echo "2. Linking products to $VERTICAL_NAME category..."
LINKED=0
SKIPPED=0
for PRODUCT_ID in $ALL_PRODUCT_IDS; do
  [[ -z "$PRODUCT_ID" ]] && continue
  EXISTING=$(sf data query --query "SELECT Id FROM ProductCategoryProduct WHERE ProductId = '$PRODUCT_ID' AND ProductCategoryId = '$HLS_CATEGORY_ID' LIMIT 1" -o "$TARGET_ORG" --json 2>/dev/null | jq -r '.result.records[0].Id // empty')
  if [[ -n "$EXISTING" ]]; then
    ((SKIPPED++)) || true
  else
    sf data create record --sobject ProductCategoryProduct \
      --values "ProductId='$PRODUCT_ID' ProductCategoryId='$HLS_CATEGORY_ID' IsPrimaryCategory=false" \
      -o "$TARGET_ORG" > /dev/null 2>&1
    ((LINKED++)) || true
  fi
done
echo "   Linked: $LINKED products | Already linked: $SKIPPED"
echo ""

# 4. Build product name pool ONLY from source URL (no built-in fallback).
# If too few names are found, generate related names based on vertical + found names.
echo "3. Fetching URL and extracting products/services catalog..."
PRODUCT_NAME_POOL=""
CANDIDATES_FILE=$(mktemp)
trap 'rm -f "$CANDIDATES_FILE"' EXIT

if command -v curl >/dev/null 2>&1; then
  RAW=$(curl -sL -m 20 -A "Mozilla/5.0 (compatible; CatalogExtractor/1.0)" "$SOURCE_URL" 2>/dev/null) || true
  if [[ -n "$RAW" ]]; then
    # ---- 1) JSON-LD: schema.org Product, ItemList, Organization, offers ----
    JSONLD_BLOCKS=$(echo "$RAW" | grep -oE '<script[^>]*type="application/ld\+json"[^>]*>[^<]*</script>' | sed 's/<script[^>]*>//;s/<\/script>//' | sed 's/<!\[CDATA\[//;s/\]\]>//')
    if [[ -n "$JSONLD_BLOCKS" ]]; then
      echo "$JSONLD_BLOCKS" | while IFS= read -r block; do
        [[ -z "$block" ]] && continue
        echo "$block" | jq -r '
          (if type == "array" then .[] else . end) |
          (if .["@graph"] then .["@graph"][] else . end) |
          .name // empty,
          (.["itemListElement"]?[]? | .name // .item?.name // empty),
          (.["mainEntity"]?[]? | .name // empty),
          (.["offers"]?[]? | .name // empty),
          (.["hasOfferCatalog"]? | .name // .["itemListElement"]?[]? | .name // empty)
        ' 2>/dev/null | grep -v '^$'
      done >> "$CANDIDATES_FILE" 2>/dev/null
      echo "$JSONLD_BLOCKS" | grep -oE '"name"[[:space:]]*:[[:space:]]*"[^"]{2,60}"' | sed 's/.*"name"[[:space:]]*:[[:space:]]*"//;s/"$//' >> "$CANDIDATES_FILE" 2>/dev/null
    fi

    # ---- 2) <title> and meta description ----
    echo "$RAW" | grep -oE '<title[^>]*>[^<]+</title>' | sed 's/<[^>]*>//g' | sed 's/&nbsp;/ /g; s/&amp;/\&/g; s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' >> "$CANDIDATES_FILE" 2>/dev/null
    echo "$RAW" | grep -oE '<meta[^>]+name="description"[^>]+content="[^"]+' | sed 's/.*content="//;s/".*//' | sed 's/&nbsp;/ /g; s/&amp;/\&/g' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' >> "$CANDIDATES_FILE" 2>/dev/null

    # ---- 3) Headings h1/h2/h3 ----
    echo "$RAW" | sed 's/<script[^>]*>.*<\/script>//gi; s/<style[^>]*>.*<\/style>//gi' | grep -oE '<h[123][^>]*>[^<]+</h[123]>' | sed 's/<[^>]*>//g' | sed 's/&nbsp;/ /g; s/&amp;/\&/g; s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/\x27/g' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' >> "$CANDIDATES_FILE" 2>/dev/null

    # ---- 4) Links in nav / product-like sections ----
    echo "$RAW" | sed 's/<script[^>]*>.*<\/script>//gi; s/<style[^>]*>.*<\/style>//gi' | grep -oE '<a[^>]*>[^<]+</a>' | sed 's/<[^>]*>//g' | sed 's/&nbsp;/ /g; s/&amp;/\&/g' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | grep -E '^[A-Za-z0-9].{2,55}$' >> "$CANDIDATES_FILE" 2>/dev/null

    # ---- 5) List items and body text phrases ----
    echo "$RAW" | sed 's/<script[^>]*>.*<\/script>//gi; s/<style[^>]*>.*<\/style>//gi' | sed 's/<[^>]*>/\n/g' | sed 's/&nbsp;/ /g; s/&amp;/\&/g; s/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/\x27/g' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | grep -E '^[A-Za-z0-9].{3,60}$' >> "$CANDIDATES_FILE" 2>/dev/null

    # ---- Filter: 2-60 chars, exclude nav/boilerplate, dedupe ----
    EXTRACTED=$(grep -v '^$' "$CANDIDATES_FILE" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | grep -E '^[A-Za-z0-9 &.,\-()\/]+$' | grep -vE '^(Login|Sign|Menu|Search|Submit|Click|Cookie|Privacy|Terms|Copyright|All Rights|http|www\.|English|Request Demo|Am I eligible|Careers|Contact|About|Home)' | awk 'length>=2 && length<=60' | sort -u | head -40)
    if [[ -n "$EXTRACTED" ]]; then
      LINE_COUNT=$(echo "$EXTRACTED" | wc -l | tr -d ' ')
      PRODUCT_NAME_POOL="$EXTRACTED"
      echo "   Extracted $LINE_COUNT product/service names from source URL."
    fi
  fi
fi

# If pool is empty or too small, generate names from Fortune 1000 taxonomy (vertical-specific themes)
POOL_LINES=$(echo "$PRODUCT_NAME_POOL" | grep -v '^$' | wc -l | tr -d ' ')
NEEDED=25
if [[ "$POOL_LINES" -lt "$NEEDED" ]]; then
  echo "   Found $POOL_LINES names; generating $((NEEDED - POOL_LINES)) additional names from vertical \"$VERTICAL_NAME\" (Fortune 1000 taxonomy)..."
  GENERATED="$VERTICAL_NAMES_THEMES"
  # Combine found names with taxonomy-based names, dedupe, take first 25
  PRODUCT_NAME_POOL=$(echo -e "${PRODUCT_NAME_POOL}\n${GENERATED}" | grep -v '^$' | sort -u | head -"$NEEDED")
fi
PRODUCT_INDEX=0
# Sort so root product is first, then rest by Id
RECORDS_JSON=$(jq -c '[.result.records[]] | sort_by(if .Id == "'"$QUANTUMBIT_COMPLETE_ID"'" then 0 else 1 end, .Id)' "$OUTPUT_DIR/product2-all.json" 2>/dev/null)
RECORD_COUNT=$(echo "$RECORDS_JSON" | jq 'length')
while [[ "$PRODUCT_INDEX" -lt "$RECORD_COUNT" ]]; do
  rec=$(echo "$RECORDS_JSON" | jq -c ".[$PRODUCT_INDEX]")
  PID=$(echo "$rec" | jq -r '.Id')
  CURR_NAME=$(echo "$rec" | jq -r '.Name // ""')
  [[ -z "$PID" ]] && { ((PRODUCT_INDEX++)); continue; }
  # Get next unique name from pool (1-based line number)
  LINE_NUM=$((PRODUCT_INDEX + 1))
  HLS_NAME=$(echo "$PRODUCT_NAME_POOL" | sed -n "${LINE_NUM}p")
  if [[ -z "$HLS_NAME" ]]; then
    # Fallback: generate a unique name based on vertical
    HLS_NAME="$VERTICAL_NAME Product $((PRODUCT_INDEX + 1))"
  fi
  HLS_NAME_ESC=$(echo "$HLS_NAME" | sed "s/'/'\\\\''/g")
  if [[ "$PID" == "$QUANTUMBIT_COMPLETE_ID" ]]; then
    ROOT_DESC="Product and service names from source material. Source: $SOURCE_URL"
    ROOT_DESC_ESC=$(echo "$ROOT_DESC" | sed "s/'/'\\\\''/g")
    sf data update record --sobject Product2 --record-id "$PID" \
      -v "Name='$HLS_NAME_ESC' Family='$VERTICAL_ESC' Description='$ROOT_DESC_ESC'" \
      -o "$TARGET_ORG"
    echo "   Root -> \"$HLS_NAME\""
  else
    sf data update record --sobject Product2 --record-id "$PID" \
      -v "Name='$HLS_NAME_ESC' Family='$VERTICAL_ESC'" \
      -o "$TARGET_ORG" > /dev/null 2>&1 || true
    echo "   Component -> \"$HLS_NAME\""
  fi
  ((PRODUCT_INDEX++))
done
echo ""

# 5. Update ProductComponentGroup: unique names by position (Sequence); names from pool or source URL.
echo "4. Updating Product Component Groups with unique names and descriptions..."
GROUP_NAMES_RAW=$(echo "$PRODUCT_NAME_POOL" | head -5)
GROUP_NAMES=()
while read -r line; do
  [[ -n "$line" ]] && GROUP_NAMES+=("$line")
done <<< "$GROUP_NAMES_RAW"
GROUP_DESCS=(
  "Product and service group. Source: $SOURCE_URL"
  "Product and service group. Source: $SOURCE_URL"
  "Product and service group. Source: $SOURCE_URL"
  "Product and service group. Source: $SOURCE_URL"
  "Product and service group. Source: $SOURCE_URL"
)
GROUP_INDEX=0
while read -r GROUP_ID; do
  [[ -z "$GROUP_ID" ]] && continue
  HLS_GROUP_NAME="${GROUP_NAMES[$GROUP_INDEX]}"
  GROUP_DESC="${GROUP_DESCS[$GROUP_INDEX]:-}"
  if [[ -z "$HLS_GROUP_NAME" ]]; then
    HLS_GROUP_NAME="$VERTICAL_NAME Group $((GROUP_INDEX + 1))"
    GROUP_DESC="Product and service group for $VERTICAL_NAME. Source: $SOURCE_URL"
  fi
  HLS_GROUP_ESC=$(echo "$HLS_GROUP_NAME" | sed "s/'/'\\\\''/g")
  GROUP_DESC_ESC=$(echo "$GROUP_DESC" | sed "s/'/'\\\\''/g")
  if [[ -n "$GROUP_DESC" ]]; then
    sf data update record --sobject ProductComponentGroup --record-id "$GROUP_ID" \
      -v "Name='$HLS_GROUP_ESC' Description='$GROUP_DESC_ESC'" -o "$TARGET_ORG" > /dev/null 2>&1
  else
    sf data update record --sobject ProductComponentGroup --record-id "$GROUP_ID" \
      -v "Name='$HLS_GROUP_ESC'" -o "$TARGET_ORG" > /dev/null 2>&1
  fi
  echo "   Group -> \"$HLS_GROUP_NAME\""
  ((GROUP_INDEX++))
done < <(jq -r '.result.records | sort_by(.Sequence) | .[].Id' "$OUTPUT_DIR/product-component-groups.json" 2>/dev/null)
echo ""

echo "=== Done ==="
echo "QuantumBit Complete bundle is now linked to the $VERTICAL_NAME vertical"
echo "using unique product/service names from source material: $SOURCE_URL"
echo "  - No repeated names; names assigned by position from source (or invented if needed)."
echo ""
