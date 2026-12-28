#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the assembled NSF player on a 6502 model with the parts of the NES it
uses (needs py65). Tunes here only record how they are called.

    python3 fes/nsf-player/test_player.py
"""
from pathlib import Path
import sys
import unittest

from py65.devices.mpu6502 import MPU

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build  # noqa: E402

FRAME = {"ntsc": 29780, "pal": 33247, "dendy": 35464}
A, B, SELECT, START, UP, DOWN, LEFT, RIGHT = (1 << n for n in range(8))
# Unused addresses the test tunes write to, so the model can log each call.
INIT_LOG, PLAY_LOG = 0x5E00, 0x5E01


class NES:
    """CPU memory as the mapper's NSF mode maps it (rtl/mappers/misc.sv)."""

    def __init__(self, machine="ntsc", chips=0, songs=3, first=1, load=0x8000, banks=bytes(8), speed=16639,
                 pal_speed=19997, size=0x3000, title=b"Title"):
        self.rom = build.assemble()
        self.header = bytearray(128)
        self.header[:6] = b"NESM\x1a\x01"
        self.header[6], self.header[7] = songs, first
        code = 0x8000 if load < 0x8000 else load
        for at, value in ((8, load), (10, code), (12, code + 0x20), (0x6E, speed), (0x78, pal_speed)):
            self.header[at:at + 2] = value.to_bytes(2, "little")
        for at, text in ((0x0E, title), (0x2E, b"Artist"), (0x4E, b"2026 FES")):
            self.header[at:at + len(text)] = text
        self.header[0x70:0x78] = banks
        self.header[0x7B] = chips
        self.data = bytearray(1 << 20)
        # INIT: log A and X, dirty the RAM; PLAY: log. Both as real code.
        init = bytes([0x8D, 0x00, 0x5E, 0x8E, 0x00, 0x5E, 0xA9, 0x55, 0x85, 0x10, 0x8D, 0x00, 0x60, 0x60])
        play = bytes([0x8D, 0x01, 0x5E, 0xE6, 0x10, 0x60])
        page = banks[0] if any(banks) else (0x8 - (load >> 12) if load < 0x8000 else 0)
        at = page * 4096 + (code & 0xFFF)
        self.data[at:at + len(init)] = init
        self.data[at + 0x20:at + 0x20 + len(play)] = play
        self.ram, self.wram = bytearray(b"\xAA" * 2048), bytearray(b"\xAA" * 8192)
        self.regs = [0, 0, 0, 0, 0, 0, 6, 7, 0, 1, 2, 3, 4, 5, 6, 0xFF]
        self.vram, self.palette = bytearray(b"\xEE" * 0x3000), bytearray(32)
        self.v, self.low, self.vblank, self.mask, self.early = 0, False, False, 0, []
        self.frame, self.machine = FRAME[machine], machine
        self.next_frame, self.next_tick, self.frames = 1000, None, 0
        self.pad, self.shift = 0, 0
        self.writes, self.calls = [], []
        self.cpu = MPU(memory=self)
        self.cpu.pc = self[0xFFFC] | self[0xFFFD] << 8

    def __len__(self):
        return 65536

    def bank(self, address):
        return self.regs[address >> 12] * 4096 + (address & 0xFFF)

    def __getitem__(self, address):
        if address < 0x2000:
            return self.ram[address & 0x7FF]
        if address & 0xE007 == 0x2002:
            value, self.vblank, self.low = self.vblank << 7, False, False
            return value
        if address == 0x4016:
            bit, self.shift = self.shift & 1, self.shift >> 1 | 0x80
            return 0x40 | bit
        if address == 0x4015:
            return 0x0F
        if 0x4100 <= address < 0x4180:
            return self.header[address - 0x4100]
        if 0x4180 <= address < 0x5000:
            return self.rom[address - 0x4000]
        if address in (0xFFFC, 0xFFFD):
            return self.rom[address & 0xFFF]
        if address == 0x5FF2:
            return self.regs[2]
        if 0x6000 <= address < 0x8000:
            return self.data[self.bank(address)] if self.regs[3] & 4 else self.wram[address - 0x6000]
        if address >= 0x8000:
            return self.data[self.bank(address)]
        raise AssertionError(f"read of ${address:04X} at ${self.cpu.pc:04X}")

    def __setitem__(self, address, value):
        self.writes.append((address, value))
        if address < 0x2000:
            self.ram[address & 0x7FF] = value
        elif address == 0x2001:
            self.mask = value
        elif address in (0x2006, 0x2007):
            if self.frames < 2:
                self.early.append(address)
            if address == 0x2006:
                self.v = (self.v & 0xFF00 | value) if self.low else value << 8
                self.low = not self.low
                return
            if self.mask & 0x18:
                since = self.cpu.processorCycles - (self.next_frame - self.frame)
                assert since < 2270, f"picture written {since} clocks into a frame"
            if self.v >= 0x3F00:
                self.palette[self.v & 31] = value
            else:
                self.vram[self.v] = value
            self.v += 1
        elif address == 0x4016:
            if value & 1:
                self.shift = self.pad
        elif address & 0xFFF0 == 0x5FF0:
            self.regs[address & 15] = 0 if address == 0x5FF2 else value
            if address == 0x5FF1:
                self.next_tick = self.cpu.processorCycles + self.period()
        elif address in (INIT_LOG, PLAY_LOG):
            self.calls.append(("init" if address == INIT_LOG else "play", value))
        elif 0x6000 <= address < 0x8000 and not self.regs[3] & 4:
            self.wram[address - 0x6000] = value

    def period(self):
        clock = {"ntsc": 1.789773, "pal": 1.662607, "dendy": 1.773448}[self.machine]
        return (self.regs[0] | self.regs[1] << 8) * clock

    def run(self, frames):
        last = self.frames + frames
        while self.frames < last:
            self.cpu.step()
            if self.cpu.processorCycles >= self.next_frame:
                self.next_frame += self.frame
                self.frames += 1
                self.vblank = True
            if self.next_tick and self.cpu.processorCycles >= self.next_tick:
                self.next_tick += self.period()
                self.regs[2] = 0x80
        return self

    def press(self, button, frames=6):
        self.calls.clear()
        self.pad = button
        self.run(frames)
        held = list(self.calls)
        self.pad = 0
        self.run(frames)
        return held

    def row(self, n):
        return bytes(self.vram[0x2000 + 32 * n:0x2020 + 32 * n]).decode("latin1").rstrip()

    def tile(self, n, plane=0):
        return bytes(self.vram[16 * n + 8 * plane:16 * n + 8 * plane + 8])


def inits(calls):
    return [value for name, value in calls if name == "init"][::2]


class PlayerTest(unittest.TestCase):
    def test_starts_the_first_song_and_plays_at_the_rate(self):
        nes = NES(first=2).run(70)
        self.assertEqual(nes.early, [], "the PPU was written before it was awake")
        self.assertEqual(nes.calls[:2], [("init", 1), ("init", 0)])
        plays = sum(name == "play" for name, _ in nes.calls)
        self.assertTrue(58 <= plays <= 66, plays)
        self.assertEqual(nes.ram[0x10], (0x55 + plays) & 255)
        self.assertEqual(nes.wram[1:], bytes(8191))
        self.assertEqual(nes.mask, 0x0A)

    def test_region_and_default_speed(self):
        for machine, region, period in (("ntsc", 0, 16639), ("pal", 1, 19997), ("dendy", 0, 16639)):
            nes = NES(machine, speed=0, pal_speed=0).run(12)
            self.assertEqual(nes.calls[:2], [("init", 0), ("init", region)], machine)
            self.assertEqual(nes.regs[0] | nes.regs[1] << 8, period)
        self.assertEqual(NES("pal", speed=1000, pal_speed=0x4E21).run(12).regs[:2], [0x21, 0x4E])

    def test_screen(self):
        nes = NES(songs=123, first=7, title=b"A title of 32 letters, all used!").run(12)
        self.assertEqual(nes.row(1), " A title of 32 letters, all use")
        self.assertEqual((nes.row(0), nes.row(2)), (" 2026 FES", " Artist"))
        self.assertEqual(nes.row(3), " SONG   7/123")
        self.assertEqual(bytes(nes.vram[0x2080:0x23C0]), b" " * 0x340)
        self.assertEqual(bytes(nes.vram[0x23C0:0x2400]), bytes(64))
        self.assertEqual(nes.tile(ord("A")), nes.tile(10))
        self.assertEqual(nes.tile(ord("0")), nes.tile(0))
        self.assertEqual(nes.tile(ord("A"), 1), bytes(8))
        for level in range(16):  # taller with each level, and never colour 1
            for tile in (0x10 + level, 0x80 + level, 0xF0 + level):
                self.assertEqual(nes.tile(tile), bytes(8))
                rows = nes.tile(tile, 1)
                self.assertEqual(sum(map(bool, rows)), (level + 1) // 2)
                self.assertEqual(bytes(8 - (level + 1) // 2), rows[:8 - (level + 1) // 2])
        self.assertEqual(nes.tile(0x95, 1), bytes.fromhex("0000000000 40e0e0"))

    def test_pad(self):
        nes = NES().run(12)
        self.assertEqual(inits(nes.press(RIGHT)), [1])
        self.assertEqual(nes.row(3), " SONG   2/  3")
        self.assertEqual(inits(nes.press(A)), [2])
        self.assertEqual(inits(nes.press(A)), [0])
        self.assertEqual(inits(nes.press(LEFT)), [2])
        self.assertEqual(inits(nes.press(B)), [1])
        self.assertEqual(inits(nes.press(START)), [1])
        normal = sum(n == "play" for n, _ in nes.press(0, 40))
        fast = sum(n == "play" for n, _ in nes.press(UP, 40))
        slow = sum(n == "play" for n, _ in nes.press(DOWN, 40))
        self.assertTrue(3.5 < fast / normal < 4.5 and 0.4 < slow / normal < 0.6, (normal, fast, slow))
        nes.press(SELECT)
        self.assertEqual(nes.press(0), [])
        self.assertEqual(inits(nes.press(SELECT)), [1])
        self.assertTrue(nes.press(0))

    def test_last_of_255_songs(self):
        nes = NES(songs=255, first=255).run(12)
        self.assertEqual(inits(nes.press(RIGHT)), [0])
        self.assertEqual(inits(nes.press(LEFT)), [254])

    def test_one_song(self):
        nes = NES(songs=1).run(12)
        self.assertEqual(inits(nes.press(RIGHT)) + inits(nes.press(LEFT)), [0, 0])

    def test_banks(self):
        self.assertEqual(NES(banks=bytes([3, 4, 5, 6, 7, 8, 9, 10])).run(12).regs[6:], [9, 10, *range(3, 11)])
        nes = NES(load=0xA123).run(12)
        self.assertEqual(nes.regs[10:], [0, 1, 2, 3, 4, 5])
        nes = NES(load=0x6000, chips=4).run(12)
        self.assertEqual(nes.regs[6:], list(range(10)))
        self.assertTrue(nes.calls)

    def test_each_chip_is_only_touched_when_named(self):
        ports = {0: {0x9000, 0xA000, 0xB000}, 1: {0x9010, 0x9030}, 2: {0x4080, 0x4084, 0x4087, 0x4089, 0x408A},
                 3: {0x5000, 0x5004, 0x5011, 0x5015}, 4: {0xF800, 0x4800}, 5: {0xC000, 0xE000}}
        for chips in (0, *(1 << bit for bit in ports)):
            nes = NES(chips=chips).run(12)
            seen = {a for a, _ in nes.writes if a >= 0x4018 and a & 0xFFF0 != 0x5FF0
                    and a not in (0x402B, INIT_LOG, PLAY_LOG) and not 0x6000 <= a < 0x8000}
            self.assertEqual(seen, {p for bit in ports if chips >> bit & 1 for p in ports[bit]}, chips)
            self.assertEqual(nes.regs[3], chips)
            self.assertEqual(sum(a == 0x4800 for a, _ in nes.writes), 128 if chips == 16 else 0)

    def test_committed_rom_is_current(self):
        self.assertEqual(build.MIF.read_text(), build.mif(build.assemble()))


if __name__ == "__main__":
    unittest.main()
