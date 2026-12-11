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
