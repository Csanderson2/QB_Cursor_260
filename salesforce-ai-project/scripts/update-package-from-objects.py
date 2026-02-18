#!/usr/bin/env python3
"""
Updates manifest/package.xml CustomObject section with all objects from objects.json.
Run: sf org list metadata --metadata-type CustomObject --output-file objects.json
Then: python3 scripts/update-package-from-objects.py
"""
import json
import re
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
ROOT = SCRIPT_DIR.parent
OBJECTS_JSON = ROOT / "objects.json"
PACKAGE_XML = ROOT / "manifest" / "package.xml"

if not OBJECTS_JSON.exists():
    print("Error: objects.json not found.")
    print("Run first: sf org list metadata --metadata-type CustomObject --output-file objects.json")
    exit(1)

with open(OBJECTS_JSON) as f:
    objects = json.load(f)

full_names = sorted({o["fullName"] for o in objects})
members_xml = "\n".join(f'    <members>{name}</members>' for name in full_names)

custom_object_block = f"""  <!-- All custom + standard objects (generated from objects.json) -->
  <types>
    <members>*</members>
{members_xml}
    <name>CustomObject</name>
  </types>"""

package_content = PACKAGE_XML.read_text()
package_content = re.sub(
    r"  <!-- All custom objects \+ standard objects -->\s*\n  <types>[\s\S]*?<name>CustomObject</name>\s*</types>",
    custom_object_block,
    package_content,
)

PACKAGE_XML.write_text(package_content)
print(f"Updated {PACKAGE_XML} with {len(full_names)} CustomObject members.")
