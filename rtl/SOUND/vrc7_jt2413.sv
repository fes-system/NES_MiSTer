// FES: Konami VRC VII FM audio on jotego's JT2413 (GPL-3.0-or-later),
// replacing the VM2413 core whose licence bars sale. fes-system/fes ADR 0011.
//
// The VRC VII is a YM2413 derivative with its own instrument ROM (selected by
// jt2413's VRC7 parameter), six melodic channels and no rhythm section. Writes
// to channels 6-8 and to the rhythm and test registers are dropped, so those
// channels stay silent as on the real chip.
//
// Copyright (C) 2026 FES contributors. This file is free software: you can
// redistribute it and/or modify it under the terms of the GNU General Public
// License as published by the Free Software Foundation, either version 3 of
// the License, or (at your option) any later version.

module vrc7_jt2413 (
	input                clk,
	input                reset,
	input                cen,       // YM2413 master clock enable, 2x M2 (~3.58 MHz)
	input                wr,        // one clk pulse per CPU write to $9010/$9030
	input                a,         // 0: register select ($9010), 1: data ($9030)
	input         [7:0]  din,
	output signed [15:0] snd,
	output               sample     // one cen per output sample (~49.7 kHz)
);

reg [7:0] sel;
always @(posedge clk) begin
	if (reset)
		sel <= 8'd0;
	else if (wr && !a)
		sel <= din;
end

// Channel registers $1x/$2x/$3x for channels 6-8, rhythm ($0E) and test ($0F).
wire dropped = (sel[7:4] >= 4'h1 && sel[7:4] <= 4'h3 && sel[3:0] >= 4'd6) ||
               sel == 8'h0E || sel == 8'h0F;

jt2413 #(.VRC7(1)) opll (
	.rst    ( reset              ),
	.clk    ( clk                ),
	.cen    ( cen                ),
	.din    ( din                ),
	.addr   ( a                  ),
	.cs_n   ( ~wr                ),
	.wr_n   ( ~wr | (a & dropped) ),
	.snd    ( snd                ),
	.sample ( sample             )
);

endmodule
