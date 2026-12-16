"""check-marks.py: the copies of the mark in docs/images/ agree with the drawing in web/src/brand/brand.json.

The tree as committed passes: the SVG copy agrees, and the two PNG copies, rendered from it, carry its stamp. Each
other test changes the drawing, a copy or a stamp.
"""

import json
import struct
import zlib

from readme_helpers import complete_tree, edit, fault_lines, run, tree  # noqa: F401 (tree and complete_tree are fixtures)

SVG = "docs/images/contrast-mark.svg"
DARK = "docs/images/contrast-mark-dark.png"
LIGHT = "docs/images/contrast-mark-light.png"


def check(root):
    return run("check-marks.py", cwd=root)


def fails_with(root, expected):
    code, out = check(root)
    assert code == 1, out
    assert expected in out, out


def chunk_types(path):
    data, at, kinds = path.read_bytes(), 8, []
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        kinds.append((kind, data[at + 8:at + 8 + length]))
        at += 12 + length
    return kinds


def test_the_tree_as_committed_passes(tree):
    code, out = check(tree)
    assert code == 0, out
    assert "checked 1 SVG and 2 PNG copies" in out, out


def test_a_png_without_its_stamp_fails(tree):
    kept = [c for c in chunk_types(tree / DARK) if c[0] != b"tEXt"]
    data = (tree / DARK).read_bytes()[:8] + b"".join(
        struct.pack(">I4s", len(body), kind) + body + struct.pack(">I", zlib.crc32(kind + body)) for kind, body in kept)
    (tree / DARK).write_bytes(data)
    code, out = check(tree)
    assert code == 1, out
    faults = fault_lines(out)
    assert len(faults) == 1 and "contrast-mark-dark.png" in faults[0], out
    assert "carries no contrast-mark-source chunk" in faults[0], out


def test_the_stamped_tree_passes(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out
    assert "checked 1 SVG and 2 PNG copies" in out, out


def test_a_stamp_changes_no_pixel(tree):
    before = [c for c in chunk_types(tree / DARK) if c[0] != b"tEXt"]
    code, out = run("check-marks.py", "--stamp", DARK, cwd=tree)
    assert code == 0, out
    after = chunk_types(tree / DARK)
    assert [c for c in after if c[0] != b"tEXt"] == before
    assert after[-1][0] == b"IEND"
    code, out = run("check-marks.py", "--stamp", DARK, cwd=tree)
    assert sum(1 for c in chunk_types(tree / DARK) if c[0] == b"tEXt") == 1


def test_a_changed_blade_in_the_svg_fails(complete_tree):
    edit(complete_tree / SVG, "M32.000 22.000L7.822 35.959", "M32.000 22.000L7.900 35.959")
    fails_with(complete_tree, "blade 1's path differs from the drawing")


def test_a_changed_colour_in_the_svg_fails(complete_tree):
    edit(complete_tree / SVG, 'stop-color="#fd7e14"', 'stop-color="#ff922b"')
    fails_with(complete_tree, "blade colours")


def test_a_changed_tile_in_the_svg_fails(complete_tree):
    edit(complete_tree / SVG, 'rx="18"', 'rx="12"')
    fails_with(complete_tree, "tile radius 12, not 18")


def test_a_blade_left_out_of_the_svg_fails(complete_tree):
    edit(complete_tree / SVG, '<path d="M40.660 27.000L16.482 13.041A24.5 24.5 0 0 1 40.660 9.082Z"/>', "")
    fails_with(complete_tree, "5 blades, not 6")


def test_the_same_drawing_written_differently_passes(complete_tree):
    svg = complete_tree / SVG
    text = svg.read_text(encoding="utf-8").replace("><", ">\n  <").replace("M32.000 22.000", "M32 22")
    svg.write_text(text, encoding="utf-8")
    code, out = check(complete_tree)
    assert code == 0, out


def test_a_changed_drawing_makes_every_copy_stale(complete_tree):
    brand_path = complete_tree / "web/src/brand/brand.json"
    brand = json.loads(brand_path.read_text(encoding="utf-8"))
    brand["mark"]["tile"]["radius"] = 16
    brand_path.write_text(json.dumps(brand, indent=2), encoding="utf-8")
    code, out = check(complete_tree)
    assert code == 1, out
    assert "tile radius 18, not 16" in out, out
    assert out.count("render it again") == 2, out


def test_a_png_stamped_from_another_drawing_fails(complete_tree):
    data = (complete_tree / LIGHT).read_bytes()
    edit_at = data.index(b"contrast-mark-source\0") + len(b"contrast-mark-source\0")
    (complete_tree / LIGHT).write_bytes(data[:edit_at] + b"0" * 64 + data[edit_at + 64:])
    fails_with(complete_tree, "contrast-mark-light.png: rendered from drawing 000000000000")


def test_a_png_that_is_not_a_png_fails(complete_tree):
    (complete_tree / DARK).write_bytes(b"not a picture")
    fails_with(complete_tree, "contrast-mark-dark.png: not a PNG")


def test_another_picture_that_claims_the_mark_is_held_too(complete_tree):
    other = complete_tree / "docs/images/five-steps-light.png"
    code, out = run("check-marks.py", "--stamp", other, cwd=complete_tree)
    assert code == 0, out
    code, out = check(complete_tree)
    assert code == 0 and "3 PNG copies" in out, out
