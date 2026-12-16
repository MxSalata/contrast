#!/usr/bin/env python3
"""check-marks.py [--root DIR] | --source-hash | --stamp PNG ...

The copies of Contrast's mark under docs/images/ agree with the one drawing, `mark` in web/src/brand/brand.json.
The copies under web/ are written from the same file by web/scripts/brand.mjs and held to it by `npm run brand:check`,
so this check leaves them alone.

  - Each SVG copy (docs/images/contrast-mark*.svg) draws what brand.json says: the view box, the tile's two colours,
    its edge and corner radius, the blades' two colours and outline, and the six blade paths in order, numbers compared
    to three decimal places. Layout, attribute order, ids and quotes are free.
  - Each PNG copy (docs/images/contrast-mark*.png, and any other PNG there that carries the keyword) holds a tEXt chunk
    `contrast-mark-source` whose text is the SHA-256 of the drawing it was rendered from: `mark` written as JSON with
    sorted keys and no spaces. A PNG rendered before the drawing last changed, or never stamped, fails. Pixels are not
    compared.

--source-hash prints the drawing's SHA-256. --stamp PNG ... writes that hash into each PNG's chunk (the pixels are
untouched); run it in the step that renders the PNG from the current drawing, never on a PNG rendered from another.
Standard library only. Exit 0 when every copy agrees, 1 on any fault (one line each), 2 when a file cannot be read.
"""
import argparse
import glob
import hashlib
import json
import os
import re
import struct
import sys
import xml.etree.ElementTree as ET
import zlib

BRAND = os.path.join("web", "src", "brand", "brand.json")
IMAGES = os.path.join("docs", "images")
KEYWORD = b"contrast-mark-source"
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
SVG = "{http://www.w3.org/2000/svg}"
NUMBER = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def drawing_hash(mark):
    return hashlib.sha256(json.dumps(mark, sort_keys=True, separators=(",", ":")).encode("utf-8")).hexdigest()


def path_key(d):
    """A path's commands and numbers, the numbers to three decimal places, so spacing and trailing zeros are free."""
    out = []
    for token in re.findall(r"[A-Za-z]|" + NUMBER.pattern, d):
        out.append(token if token.isalpha() else "%.3f" % float(token))
    return out


def number(value):
    try:
        return round(float(value), 3)
    except (TypeError, ValueError):
        return value


def gradient_stops(root, fill):
    m = re.match(r"^url\(#([^)]+)\)$", (fill or "").strip())
    if not m:
        return None
    for grad in root.iter():
        if grad.tag in (SVG + "linearGradient", SVG + "radialGradient") and grad.get("id") == m.group(1):
            return [(s.get("stop-color") or "").lower() for s in grad.iter(SVG + "stop")]
    return None


def svg_faults(path, mark):
    """What the SVG at `path` draws differently from `mark`, one sentence each."""
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as e:
        return ["it is not well-formed SVG (%s)" % e]
    faults = []
    v = mark["viewBox"]
    box = [number(x) for x in (root.get("viewBox") or "").replace(",", " ").split()]
    if box != [0, 0, number(v), number(v)]:
        faults.append("view box %s, not 0 0 %s %s" % (root.get("viewBox"), v, v))
    rects = list(root.iter(SVG + "rect"))
    if len(rects) != 1:
        faults.append("%d tiles (rect), not one" % len(rects))
    else:
        rect, tile = rects[0], mark["tile"]
        if number(rect.get("rx")) != number(tile["radius"]):
            faults.append("tile radius %s, not %s" % (rect.get("rx"), tile["radius"]))
        if (rect.get("stroke") or "").lower() != tile["edge"].lower():
            faults.append("tile edge %s, not %s" % (rect.get("stroke"), tile["edge"]))
        stops = gradient_stops(root, rect.get("fill"))
        if stops != [tile["from"].lower(), tile["to"].lower()]:
            faults.append("tile colours %s, not %s to %s" % (stops, tile["from"], tile["to"]))
    paths = list(root.iter(SVG + "path"))
    groups = [g for g in root.iter(SVG + "g") if g.find(SVG + "path") is not None]
    blades = mark["blades"]
    if len(groups) != 1:
        faults.append("%d groups of blades, not one" % len(groups))
    else:
        g = groups[0]
        if (g.get("stroke") or "").lower() != blades["stroke"].lower():
            faults.append("blade outline %s, not %s" % (g.get("stroke"), blades["stroke"]))
        stops = gradient_stops(root, g.get("fill"))
        if stops != [blades["from"].lower(), blades["to"].lower()]:
            faults.append("blade colours %s, not %s to %s" % (stops, blades["from"], blades["to"]))
    drawn = [path_key(p.get("d") or "") for p in paths]
    wanted = [path_key(d) for d in mark["paths"]]
    if len(drawn) != len(wanted):
        faults.append("%d blades, not %d" % (len(drawn), len(wanted)))
    else:
        for i, (a, b) in enumerate(zip(drawn, wanted), 1):
            if a != b:
                faults.append("blade %d's path differs from the drawing" % i)
    return faults


def chunks(data):
    """(type, body, start offset, end offset) for each chunk of a PNG; raises ValueError when it is not one."""
    if not data.startswith(PNG_SIGNATURE):
        raise ValueError("not a PNG")
    at, out = len(PNG_SIGNATURE), []
    while at < len(data):
        if at + 8 > len(data):
            raise ValueError("a chunk is cut short")
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        end = at + 12 + length
        if end > len(data):
            raise ValueError("a chunk is cut short")
        out.append((kind, data[at + 8:at + 8 + length], at, end))
        at = end
    return out


def stamped(data):
    """The text of the PNG's contrast-mark-source chunk, or None."""
    for kind, body, _, _ in chunks(data):
        if kind == b"tEXt" and body.split(b"\0", 1)[0] == KEYWORD:
            return body.split(b"\0", 1)[1].decode("latin-1")
    return None


def stamp(data, text):
    """The PNG with its contrast-mark-source chunk set to `text`, placed before IEND; nothing else changes."""
    body = KEYWORD + b"\0" + text.encode("latin-1")
    chunk = struct.pack(">I4s", len(body), b"tEXt") + body + struct.pack(">I", zlib.crc32(b"tEXt" + body))
    out = bytearray(data[:len(PNG_SIGNATURE)])
    for kind, old, start, end in chunks(data):
        if kind == b"tEXt" and old.split(b"\0", 1)[0] == KEYWORD:
            continue
        if kind == b"IEND":
            out += chunk
        out += data[start:end]
    return bytes(out)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--root", default=".", help="the repository's working tree (default: the current directory)")
    parser.add_argument("--source-hash", action="store_true", help="print the drawing's SHA-256 and stop")
    parser.add_argument("--stamp", nargs="+", metavar="PNG", help="write the drawing's SHA-256 into these PNGs")
    args = parser.parse_args(argv)
    try:
        with open(os.path.join(args.root, BRAND), encoding="utf-8") as handle:
            mark = json.load(handle)["mark"]
    except (OSError, ValueError, KeyError) as e:
        print("cannot read the drawing in %s: %s" % (BRAND, e), file=sys.stderr)
        return 2
    source = drawing_hash(mark)
    if args.source_hash:
        print(source)
        return 0
    if args.stamp:
        for path in args.stamp:
            with open(path, "rb") as handle:
                data = handle.read()
            with open(path, "wb") as handle:
                handle.write(stamp(data, source))
            print("stamped %s with %s" % (path, source))
        return 0
    folder = os.path.join(args.root, IMAGES)
    svgs = sorted(glob.glob(os.path.join(folder, "contrast-mark*.svg")))
    pngs = set(glob.glob(os.path.join(folder, "contrast-mark*.png")))
    faults = []
    for path in sorted(glob.glob(os.path.join(folder, "*.png"))):
        try:
            with open(path, "rb") as handle:
                data = handle.read()
            text = stamped(data)
        except ValueError as e:
            if path in pngs:
                faults.append("%s: %s" % (path, e))
            continue
        if text is None and path not in pngs:
            continue
        pngs.add(path)
        if text is None:
            faults.append("%s: carries no contrast-mark-source chunk, so nothing says which drawing it was rendered "
                          "from" % path)
        elif text != source:
            faults.append("%s: rendered from drawing %s, but %s now gives %s: render it again" % (path, text[:12],
                                                                                               BRAND, source[:12]))
    if not svgs:
        faults.append("%s: no contrast-mark*.svg" % folder)
    for path in svgs:
        faults += ["%s: %s" % (path, f) for f in svg_faults(path, mark)]
    for fault in faults:
        print(fault)
    print("checked %d SVG and %d PNG copies of the mark against %s: %s"
          % (len(svgs), len(pngs), BRAND, "%d faults" % len(faults) if faults else "ok"))
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
