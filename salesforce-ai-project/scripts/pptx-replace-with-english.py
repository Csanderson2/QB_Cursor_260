#!/usr/bin/env python3
"""
Clone a .pptx and replace Japanese text with English using the translation .txt file.
Usage: python scripts/pptx-replace-with-english.py [path/to.pptx] [path/to/english.txt]
Output: Creates a new .pptx with "-EN" before the extension (e.g. file-EN.pptx).
"""
import re
import shutil
import sys
import xml.sax.saxutils
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

def parse_english_by_slide(txt_path: Path) -> dict[int, list[str]]:
    """Parse the English translation file into slide number -> list of text lines."""
    slides: dict[int, list[str]] = {}
    current_slide: int | None = None
    with open(txt_path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            m = re.match(r"^--- Slide (\d+) ---", line)
            if m:
                current_slide = int(m.group(1))
                slides[current_slide] = []
                continue
            if current_slide is not None and line != "":
                # Skip the file header line
                if line.startswith("=== ") and "ENGLISH" in line:
                    continue
                slides[current_slide].append(line)
    return slides


def escape_xml(s: str) -> str:
    """Escape for use inside XML text content."""
    return xml.sax.saxutils.escape(s)


def replace_text_in_slide_xml(xml_content: str, english_lines: list[str]) -> str:
    """Replace each <a:t>...</a:t> in order with the corresponding English line."""
    pattern = re.compile(r"<a:t>([^<]*)</a:t>")

    def replacer(match):
        if not english_lines:
            return match.group(0)
        line = english_lines.pop(0)
        return f"<a:t>{escape_xml(line)}</a:t>"

    return pattern.sub(replacer, xml_content)


def main():
    script_dir = Path(__file__).resolve().parent
    root = script_dir.parent
    pptx_path = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "Revenue Management 機能解説 - Revenue Management Intelligence.pptx"
    english_path = Path(sys.argv[2]) if len(sys.argv) > 2 else root / "data" / "pptx-extracted-text-ENGLISH.txt"

    if not pptx_path.is_file():
        print(f"Error: PPTX not found: {pptx_path}")
        sys.exit(1)
    if not english_path.is_file():
        print(f"Error: English file not found: {english_path}")
        sys.exit(1)

    # Clone: new file with -EN before .pptx
    out_path = pptx_path.parent / f"{pptx_path.stem}-EN.pptx"
    print(f"Cloning: {pptx_path.name} -> {out_path.name}")
    shutil.copy2(pptx_path, out_path)

    slides_en = parse_english_by_slide(english_path)
    print(f"Parsed English text for {len(slides_en)} slides.")

    with ZipFile(out_path, "r") as z_in:
        namelist = z_in.namelist()

    # Unzip to temp, modify slide XMLs, re-zip
    import tempfile
    with tempfile.TemporaryDirectory(prefix="pptx_") as tmpdir:
        tmp = Path(tmpdir)
        with ZipFile(out_path, "r") as z:
            z.extractall(tmp)

        slide_files = sorted([n for n in namelist if re.match(r"ppt/slides/slide\d+\.xml", n)])
        for slide_file in slide_files:
            m = re.search(r"slide(\d+)\.xml", slide_file)
            if not m:
                continue
            slide_num = int(m.group(1))
            xml_path = tmp / slide_file
            xml_content = xml_path.read_text(encoding="utf-8")
            a_t_count = len(re.findall(r"<a:t>[^<]*</a:t>", xml_content))
            english_lines = slides_en.get(slide_num, [])
            # Pad or trim so we have exactly a_t_count lines (avoid pulling from next slide)
            if len(english_lines) < a_t_count:
                english_lines = english_lines + [""] * (a_t_count - len(english_lines))
            else:
                english_lines = english_lines[:a_t_count]
            if not any(english_lines):
                continue

            # Replace in order
            new_content = replace_text_in_slide_xml(xml_content, english_lines)
            xml_path.write_text(new_content, encoding="utf-8")

        # Rebuild the .pptx (zip with same order/paths)
        with ZipFile(out_path, "w", ZIP_DEFLATED) as z_out:
            for name in namelist:
                z_out.write(tmp / name, name)

    print(f"Done. English version saved to: {out_path}")


if __name__ == "__main__":
    main()
