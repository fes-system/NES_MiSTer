# FES port

This fork builds NES for the FES DE25 against the FES MiSTer shell
(fes-system/fes ADR 0011). Upstream: https://github.com/MiSTer-devel/NES_MiSTer. The `master` branch mirrors
upstream; port work is on `fes`. Port files live under `fes/`; every edit to
an upstream file is marked `FES:` with its reason.

## Changes from upstream

- VRC VII (Lagrange Point) FM audio: the VM2413 core (`rtl/SOUND/OPLL`, whose
  licence forbids sale or commercial use) is replaced by jotego's JT2413 from
  JTOPL (GPL-3.0-or-later, `rtl/SOUND/jtopl`) with the VRC VII instrument ROM,
  wrapped by `rtl/SOUND/vrc7_jt2413.sv`. JTOPL also gets the OPLL key-off
  release rates (SUS, percussive) it was missing. Checked against Nuked-OPLL:
  `fes/vrc7-check`.
- NSF player: upstream's `rtl/loopy_NSF.mif`, a changed copy of Loopy's
  PowerPak player, has no licence, so FES has its own (`fes/nsf-player`,
  GPL-3.0-or-later, letters from the FES Console font). `build.py` assembles
  it into `rtl/nsf_player.mif` and `test_player.py` runs it on a 6502 model.
  It was written from the NSF specification and the mapper in
  `rtl/mappers/misc.sv`, by an author who had read the old source, and shares
  no code with it. The pad does the same as before, except that Select stops
  the song. Notes from a Miracle Piano no longer play in it, so the loader
  reports standard controllers and the mapper shows no piano registers. The
  piano still works with its own cartridge.
- Custom palette: upstream starts it from `rtl/tao.mif`, which has no licence
  either. It now shows the default palette until one is loaded.
- SDRAM at CAS latency 3 (`rtl/sdram.sv`): the DE25's SDRAM has no read
  window at 86 MHz with CAS 2.
- SDRAM row timing (`rtl/sdram.sv`): the DE25's chip wants 18 ns from ACTIVE
  to READ or WRITE and 42 ns from ACTIVE to precharge; upstream gives 11.6 ns
  and 23.3 ns. READ and WRITE now come two clocks after ACTIVE, and a read
  closes its bank with its own PRECHARGE four clocks after ACTIVE instead of
  auto precharge. An access still takes 8 clocks: the word is handed over in
  the first clock of the next one, before the same edge of the core's clock
  as before. Start-up gives the chip its refreshes before the mode register.
  The controller also synchronises its `init` (the PLL lock) into its own
  clock before using it; upstream samples it once.
- PLL: `fes/pll_reconfig_profiles.json` gives the shell the NTSC and PAL
  clock sets for `pll_cfg`'s two K values. The shell retunes its HVIO IOPLL
  between them.
- Video: FES scales and places the picture itself, so the core gives the
  shell its native picture (registered on its pixel enable) and its aspect
  ratio, with no `video_mixer` or `video_freak`. The menu loses the options
  that only drove them: scandoubler effects, vertical crop and offset, scale,
  and the ARC aspect ratios. The composite filter goes too: it is a picture
  effect, which FES applies itself.
- No savestates yet: they live in DDRAM, which the FES MiSTer shell does not
  offer yet. `DDRAM_*` are tied off, and the savestate menu entries and
  hotkeys are disabled.
- Quartus Pro (the DE25's toolchain) is stricter than Quartus Standard:
  every file is its own compilation unit, so each file that uses the
  savestate register package imports it (and `files.qip` compiles it first,
  `rtl/nes.v` as SystemVerilog). A net is never assigned procedurally, so
  those declarations are `logic`, and `rtl/sdram.sv` drives `SDRAM_DQ` from a
  registered word and enable, and `rtl/dpram.vhd` defines `spram_sz` before
  `spram`, which instantiates it directly. Behaviour is unchanged.
- Block RAM on Agilex 5: `rtl/dpram.vhd`'s true dual port runs both ports on
  `clock_a`, because Agilex 5 has no two-clock true dual port. Every instance
  but the save RAM already clocked both ports alike. The save RAM in `NES.sv`
  now clocks its `sd_buff` port at `clk85` (its `clk` is `clk85/4` from the
  same PLL). The true dual port's read during write is
  `NEW_DATA_WITH_NBE_READ`, the same as upstream's `NO_NBE` without byte
  masks. `spram` reads `OLD_DATA` during a write, as Agilex 5's single port
  has no new-data mode: only the write's own clock sees the old word (the
  palette RAM, and the FDS BIOS and NSF ROMs while they load).
- `NES.sdc` keeps only the derives. Its SDRAM multicycles and false paths are
  reviewed in fes as `config/port-sdc/mister.nes.sdc`.
- Pad: FES names a pad's buttons by place: A is the bottom one, B the right, X the
  left and Y the top. The `jn` line puts the NES's A on the right
  button and its B on the bottom one, as on a real NES pad.
