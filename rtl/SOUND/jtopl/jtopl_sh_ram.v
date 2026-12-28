/*  This file is part of JTOPL.

    JTOPL is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 3 of the License, or
    (at your option) any later version.

    JTOPL is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with JTOPL.  If not, see <http://www.gnu.org/licenses/>.

	Author: Jose Tejada Gomez. Twitter: @topapate
	Version: 1.0
	Date: 13-6-2020

	jtopl_sh_ram.v is an FES addition: jtopl_sh_rst with its stages in a memory.
	*/

// The same delay as jtopl_sh_rst: drop is din, or zero during rst, from
// "stages" enabled clocks earlier. The words stay in a small memory. In
// registers, each Quartus fit chose for itself how many stages to move into
// memory, and its signoff report changed with that choice.
// stages must be from 2 to 32
module jtopl_sh_ram #(parameter width=5, stages=18 )
(
	input					rst,
	input 					clk,
	input					cen,
	input		[width-1:0]	din,
	output reg	[width-1:0]	drop
);

localparam [4:0] AGE = stages-1;

(* ramstyle = "MLAB, no_rw_check" *) reg [width-1:0] mem[0:31];
reg  [4:0] wr;
wire [4:0] rd = wr - AGE;

integer k;
initial begin
	for (k=0; k < 32; k=k+1) mem[k] = {width{1'b0}};
	wr   = 5'd0;
	drop = {width{1'b0}};
end

always @(posedge clk) if(cen) begin
	mem[wr] <= rst ? {width{1'b0}} : din;
	drop    <= mem[rd];
	wr      <= wr + 5'd1;
end

endmodule
