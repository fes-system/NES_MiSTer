#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Assemble the NSF player (player.s) into rtl/nsf_player.mif.

Needs cc65's ca65 and ld65. `build.py --check` fails when the committed .mif
is not what the source assembles to.
"""
import argparse
from pathlib import Path
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
MIF = HERE.parents[1] / "rtl/nsf_player.mif"
ORIGIN, SIZE = 0x180, 0x1000  # the ROM stands for $4000-$4FFF; the header fills up to $417F
HEADER = """\
-- SPDX-License-Identifier: GPL-3.0-or-later AND GPL-3.0-only
-- The FES NSF player, written for FES. Made by fes/nsf-player/build.py from
-- player.s (GPL-3.0-or-later) and font.txt (GPL-3.0-only); don't edit it here.

WIDTH=8;
DEPTH=4096;

ADDRESS_RADIX=HEX;
DATA_RADIX=HEX;

CONTENT BEGIN
"""


def assemble():
    """The 4 KiB ROM image."""
    font = bytes.fromhex("".join(line.split()[0] for line in (HERE / "font.txt").read_text().splitlines()
                                 if line and not line.startswith("#")))
    if len(font) != 96 * 8:
        raise SystemExit(f"font.txt has {len(font)} bytes, not 768")
    with tempfile.TemporaryDirectory(prefix="nsf-player-") as tmp:
        work = Path(tmp)
        (work / "font.bin").write_bytes(font)
        subprocess.run(["ca65", "--bin-include-dir", tmp, "-o", work / "player.o", HERE / "player.s"], check=True)
        subprocess.run(["ld65", "-C", HERE / "player.cfg", "-o", work / "player.bin", work / "player.o"], check=True)
        program = (work / "player.bin").read_bytes()
    if len(program) != SIZE - ORIGIN:
        raise SystemExit(f"the player is {len(program)} bytes, not {SIZE - ORIGIN}")
    return bytes(ORIGIN) + program


def mif(image):
    lines = [f"\t{at:04X} : {' '.join(f'{b:02X}' for b in image[at:at + 16])};" for at in range(0, len(image), 16)]
    return HEADER + "\n".join(lines) + "\nEND;\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--check", action="store_true", help="compare with the committed file only")
    text = mif(assemble())
    if parser.parse_args().check:
        if not MIF.is_file() or MIF.read_text() != text:
            sys.exit(f"{MIF} is stale; run fes/nsf-player/build.py")
        return
    MIF.write_text(text)


if __name__ == "__main__":
    main()
