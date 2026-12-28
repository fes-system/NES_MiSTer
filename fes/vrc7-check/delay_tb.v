// jtopl_sh_ram must give exactly what jtopl_sh_rst gives, on every clock,
// with random data, enables and resets. The registers have no power-up value
// in simulation, so clocks where they are still unknown are left out.
module delay_tb;
reg clk = 0, cen = 0, rst = 0;
reg  [18:0] din = 0;
wire [18:0] want, got;
integer n, bad = 0, moved = 0;

jtopl_sh_rst #(.width(19), .stages(18)) regs(.rst(rst), .clk(clk), .cen(cen), .din(din), .drop(want));
jtopl_sh_ram #(.width(19), .stages(18)) mem (.rst(rst), .clk(clk), .cen(cen), .din(din), .drop(got));

initial begin
	for (n = 0; n < 200000; n = n + 1) begin
		cen = $random; din = $random;
		if (n % 997 == 0) rst = 1;
		else if ($random % 23 == 0) rst = 0;
		#1 if (^want !== 1'bx && got !== want) bad = bad + 1;
		if (want != 0) moved = moved + 1;
		clk = 1; #1 clk = 0;
	end
	if (bad != 0 || moved < 1000) begin
		$display("delay: FAIL, %0d clocks differ, %0d not zero", bad, moved); $fatal;
	end
	$display("delay: jtopl_sh_ram equals jtopl_sh_rst on %0d clocks", n);
	$finish;
end
endmodule
