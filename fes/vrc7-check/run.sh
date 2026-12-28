#!/bin/sh
# Compares the VRC VII audio (rtl/SOUND/vrc7_jt2413.sv on JT2413) with
# Nuked-OPLL's die-accurate DS1001 model on the same register writes.
# Needs: git, gcc, verilator, python3 with numpy. Works in a scratch dir.
set -eu
here=$(cd "$(dirname "$0")" && pwd); rtl=$here/../../rtl/SOUND
work=${1:-$(mktemp -d)}; mkdir -p "$work"; cd "$work"
[ -d Nuked-OPLL ] || git clone -q https://github.com/nukeykt/Nuked-OPLL
cp "$here"/gen.py "$here"/nuked.c "$here"/tb.cpp "$here"/cmp2.py .
end=$(python3 gen.py | cut -d' ' -f1)
gcc -O2 -include stdlib.h -INuked-OPLL nuked.c Nuked-OPLL/opll.c -o nuked && ./nuked "$end"
verilator --cc --exe --build -O2 -Wno-fatal -Wno-lint -Wno-style --top-module vrc7_jt2413 \
  "$rtl"/vrc7_jt2413.sv "$rtl"/jtopl/*.v tb.cpp -o vsim >/dev/null
./obj_dir/vsim "$end"
python3 cmp2.py
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style --top-module delay_tb -Mdir obj_delay \
  "$here"/delay_tb.v "$rtl"/jtopl/jtopl_sh_rst.v "$rtl"/jtopl/jtopl_sh_ram.v -o dsim >/dev/null
./obj_delay/dsim
cp "$here"/mixed_tb.cpp .
verilator --cc --exe --build -O2 -Wno-fatal -Wno-lint -Wno-style --top-module vrc7_mixed -Mdir obj_mixed \
  "$here"/../../rtl/regs_savestates.sv "$here"/../../rtl/mappers/VRC.sv "$rtl"/vrc7_jt2413.sv "$rtl"/jtopl/*.v mixed_tb.cpp -o msim >/dev/null
./obj_mixed/msim
