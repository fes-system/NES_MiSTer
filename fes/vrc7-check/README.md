# VRC VII audio check

`run.sh [workdir]` plays the same register writes into Nuked-OPLL (DS1001
mode, die-accurate) and into `rtl/SOUND/vrc7_jt2413.sv` (Verilator), then
compares them: each of the 15 ROM instruments keyed on and off, and a
six-channel chord on a custom instrument, with writes to channel 6 and the
rhythm register that the VRC VII must ignore.

Result at the FES swap (2026-12-11): pitch peaks match on every instrument,
spectral similarity 0.82 to 0.999 (lowest on the vibrato/tremolo patches 7
and 12, where the LFO phase differs), envelope correlation 0.88 to 0.99 per
instrument and 0.96 on the chord (2048-sample windows; chord level within 1%), and channel 6/rhythm writes stay silent in
both. JT2413 runs about 16x Nuked's level; `VRC.sv` scales it into the old
14-bit range.

It also compares the phase memory (`jtopl_sh_ram`) with the shift register it
replaces (`jtopl_sh_rst`), clock by clock.

It then drives `vrc7_mixed` (`rtl/mappers/VRC.sv`) with one note and checks
that the mixed output swings evenly both ways around the silent level.
