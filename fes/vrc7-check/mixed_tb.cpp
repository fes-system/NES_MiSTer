// Drives vrc7_mixed (VRC.sv) with one VRC VII note and checks that the mixed
// output swings both ways around the APU-only level: a sign error in the
// JT2413 scaling would push every negative half-wave to full scale.
#include "Vvrc7_mixed.h"
#include "verilated.h"
#include <cstdio>
#include <cstdlib>
int main(int argc, char **argv) {
  Verilated::commandArgs(argc, argv);
  auto *m = new Vvrc7_mixed;
  long t = 0;
  auto tick = [&](int ce) { m->ce = ce; m->clk = 0; m->eval(); m->clk = 1; m->eval(); t++; };
  auto cycle = [&]() { tick(1); for (int i = 0; i < 11; i++) tick(0); };  // one CPU cycle, 12 clk
  auto write = [&](int addr, int val) {
    m->addr_in = addr; m->data_in = val; m->wren = 1; cycle(); m->wren = 0;
    for (int i = 0; i < 50; i++) cycle();
  };
  m->audio_in = 0x8000; m->enable = 0; m->wren = 0;
  for (int i = 0; i < 100; i++) cycle();
  m->enable = 1;
  for (int i = 0; i < 100; i++) cycle();
  const int base = m->audio_out;  // the mix with the VRC VII silent
  write(0x9010, 0x30); write(0x9030, 0x10);   // ch0: instrument 1, full volume
  write(0x9010, 0x10); write(0x9030, 0x6c);
  write(0x9010, 0x20); write(0x9030, 0x19);   // key on, block 4
  long lo = 0, hi = 0, n = 0; double sum = 0;
  for (int i = 0; i < 200000; i++) {
    cycle();
    int d = (int)m->audio_out - base; sum += d; n++;
    if (d < lo) lo = d; if (d > hi) hi = d;
  }
  printf("mixed: min %ld max %ld mean %.1f\n", lo, hi, sum / n);
  bool ok = lo < -200 && hi > 200 && sum / n > -0.25 * hi && sum / n < 0.25 * hi;
  printf(ok ? "mixed: ok\n" : "mixed: FAIL\n");
  return ok ? 0 : 1;
}
