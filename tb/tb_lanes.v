// tb_lanes.v -- testbench for event_select_lanes: N independent links.
// Every lane is fed the same stimulus stream, each with its own random idle pattern,
// and each lane's decisions are checked against expected.txt.
// Plusargs: +STIM +EXP +NWORDS +NEVENTS [+BUBBLE] [+SEED]   (lane count N is a parameter, default 4)
`timescale 1ns/1ps
module tb_lanes;
    parameter N = 4;
    parameter PT_BITS = 12, ETA_BITS = 10, PT_MIN_CODE = 40, ETA_CUT_CODE = 240;
    parameter N_MIN = 2, OPP_CHARGE = 1;
    parameter MAXW = 1 << 21, MAXE = 1 << 19;

    reg clk;
    initial clk = 1'b0;
    always #5 clk = ~clk;

    reg              rst_n = 1'b0;
    reg  [N-1:0]     in_valid = {N{1'b0}};
    reg  [24*N-1:0]  in_data = {(24*N){1'b0}};
    wire [N-1:0]     out_valid, out_accept;

    event_select_lanes #(.N(N), .PT_BITS(PT_BITS), .ETA_BITS(ETA_BITS), .PT_MIN_CODE(PT_MIN_CODE),
        .ETA_CUT_CODE(ETA_CUT_CODE), .N_MIN(N_MIN), .OPP_CHARGE(OPP_CHARGE))
    dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid), .in_data(in_data),
         .out_valid(out_valid), .out_accept(out_accept));

    reg [23:0] stim [0:MAXW-1];
    reg        expd [0:MAXE-1];
    integer nwords, nevents, bubble, seed, tmp;
    integer idx [0:N-1];
    integer got [0:N-1];
    integer errors, cycles, l, done_lanes;
    string stim_file, exp_file;
    reg started;

    // drivers: one word per lane per clock unless an idle cycle is drawn
    always @(posedge clk) begin
        if (started) begin
            cycles = cycles + 1;
            for (l = 0; l < N; l = l + 1) begin
                if (idx[l] < nwords && !(bubble > 0 && $urandom_range(99, 0) < bubble)) begin
                    in_valid[l] <= 1'b1;
                    in_data[24*l +: 24] <= stim[idx[l]];
                    idx[l] = idx[l] + 1;
                end else begin
                    in_valid[l] <= 1'b0;
                end
            end
        end
    end

    // monitors
    always @(posedge clk) begin
        if (started) begin
            for (l = 0; l < N; l = l + 1) begin
                if (out_valid[l]) begin
                    if (got[l] < nevents && out_accept[l] !== expd[got[l]]) begin
                        errors = errors + 1;
                        if (errors <= 10) $display("MISMATCH lane %0d event %0d: got %0d expected %0d", l, got[l], out_accept[l], expd[got[l]]);
                    end
                    got[l] = got[l] + 1;
                end
            end
        end
    end

    initial begin
        errors = 0; cycles = 0; bubble = 0; seed = 1; started = 1'b0;
        for (l = 0; l < N; l = l + 1) begin idx[l] = 0; got[l] = 0; end
        if (!$value$plusargs("STIM=%s", stim_file) || !$value$plusargs("EXP=%s", exp_file) ||
            !$value$plusargs("NWORDS=%d", nwords) || !$value$plusargs("NEVENTS=%d", nevents)) begin
            $display("FAIL: +STIM +EXP +NWORDS +NEVENTS required"); $finish;
        end
        tmp = $value$plusargs("BUBBLE=%d", bubble);
        tmp = $value$plusargs("SEED=%d", seed);
        tmp = $urandom(seed);
        $readmemh(stim_file, stim);
        $readmemh(exp_file, expd);
        repeat (5) @(posedge clk);
        #1 rst_n = 1'b1;
        @(posedge clk); #1 started = 1'b1;
        // run until every lane has sent all words, plus drain time
        done_lanes = 0;
        while (done_lanes < N) begin
            @(posedge clk);
            done_lanes = 0;
            for (l = 0; l < N; l = l + 1) if (idx[l] >= nwords) done_lanes = done_lanes + 1;
        end
        repeat (12) @(posedge clk);
        for (l = 0; l < N; l = l + 1)
            if (got[l] != nevents) begin errors = errors + 1; $display("FAIL: lane %0d saw %0d decisions, expected %0d", l, got[l], nevents); end
        $display("lanes %0d  events/lane %0d  words/lane %0d  cycles %0d  bubble %0d%%  errors %0d",
                 N, nevents, nwords, cycles, bubble, errors);
        if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED");
        $finish;
    end
endmodule
