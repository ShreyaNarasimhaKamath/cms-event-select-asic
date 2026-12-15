// tb_event_select.v -- file-driven self-checking testbench.
//
// Plusargs:
//   +STIM=<stimulus.hex>   one 24-bit hex word per line (model/make_stimulus.py)
//   +EXP=<expected.txt>    one 0/1 per event
//   +NWORDS=<n> +NEVENTS=<n>   line counts of the two files (tb/run_sim.sh sets them)
//   +BUBBLE=<0..99>        percent chance of an idle cycle before each word (default 0)
//   +SEED=<n>              random seed for the idle cycles (default 1)
`timescale 1ns/1ps
`ifndef DUT_MODULE
`define DUT_MODULE event_select_v1
`endif
module tb_event_select;
    parameter PT_BITS      = 12;
    parameter ETA_BITS     = 10;
    parameter PT_MIN_CODE  = 40;
    parameter ETA_CUT_CODE = 240;
    parameter N_MIN        = 2;
    parameter OPP_CHARGE   = 1;
    parameter MAXW         = 1 << 21;
    parameter MAXE         = 1 << 19;

    reg clk;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    reg         rst_n = 1'b0;
    reg         in_valid = 1'b0;
    reg  [23:0] in_data = 24'd0;
    wire        out_valid, out_accept;

    `DUT_MODULE #(
        .PT_BITS(PT_BITS), .ETA_BITS(ETA_BITS),
        .PT_MIN_CODE(PT_MIN_CODE), .ETA_CUT_CODE(ETA_CUT_CODE),
        .N_MIN(N_MIN), .OPP_CHARGE(OPP_CHARGE)
    ) dut (
        .clk(clk), .rst_n(rst_n),
        .in_valid(in_valid), .in_data(in_data),
        .out_valid(out_valid), .out_accept(out_accept)
    );

    reg [23:0] stim [0:MAXW-1];
    reg        expd [0:MAXE-1];

    integer nwords, nevents, bubble, seed;
    integer i, got, errors, cycles, accepted, tmp;
    string  stim_file, exp_file;

    // ------------------------------------------------------------ monitor
    always @(posedge clk) begin
        if (rst_n && out_valid) begin
            if (got < nevents) begin
                if (out_accept !== expd[got]) begin
                    errors = errors + 1;
                    if (errors <= 10)
                        $display("MISMATCH event %0d: got %0d expected %0d",
                                 got, out_accept, expd[got]);
                end
                accepted = accepted + out_accept;
            end
            got = got + 1;
        end
        if (rst_n) cycles = cycles + 1;
    end

    // ------------------------------------------------------------ driver
    initial begin
        got = 0; errors = 0; cycles = 0; accepted = 0;
        bubble = 0; seed = 1;
        if (!$value$plusargs("STIM=%s", stim_file)) begin
            $display("FAIL: +STIM=<file> required"); $finish;
        end
        if (!$value$plusargs("EXP=%s", exp_file)) begin
            $display("FAIL: +EXP=<file> required"); $finish;
        end
        if (!$value$plusargs("NWORDS=%d", nwords) || !$value$plusargs("NEVENTS=%d", nevents)) begin
            $display("FAIL: +NWORDS and +NEVENTS required"); $finish;
        end
        tmp = $value$plusargs("BUBBLE=%d", bubble);
        tmp = $value$plusargs("SEED=%d", seed);
        if (nwords > MAXW || nevents > MAXE) begin
            $display("FAIL: input larger than MAXW/MAXE"); $finish;
        end
        tmp = $urandom(seed);

        $readmemh(stim_file, stim);
        $readmemh(exp_file, expd);

        repeat (5) @(posedge clk);
        #1 rst_n = 1'b1;

        for (i = 0; i < nwords; i = i + 1) begin
            while (bubble > 0 && $urandom_range(99, 0) < bubble) begin
                @(posedge clk); #1 in_valid = 1'b0; in_data = 24'hxxxxxx;
            end
            @(posedge clk); #1 in_valid = 1'b1; in_data = stim[i];
        end
        @(posedge clk); #1 in_valid = 1'b0; in_data = 24'd0;
        repeat (10) @(posedge clk);

        if (got != nevents) begin
            errors = errors + 1;
            $display("FAIL: saw %0d decisions, expected %0d", got, nevents);
        end
        $display("events %0d  words %0d  cycles %0d  accepted %0d  bubble %0d%%  errors %0d",
                 nevents, nwords, cycles, accepted, bubble, errors);
        if (errors == 0) $display("TEST PASSED");
        else             $display("TEST FAILED");
        $finish;
    end
endmodule
