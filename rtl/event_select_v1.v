// event_select_v1.v -- streaming muon event selector, architecture v1.
//
// One 24-bit stream word per clock (in_valid qualifies it). Word layout is
// defined in model/golden.py:
//   header: bit23 = 1, bits[3:0] = number of muon words that follow
//   muon  : bit23 = 0, bit22 = charge (1 = +), bits[21:12] = eta (signed, 2's
//           complement), bits[11:0] = pT code
//
// Per-muon "pass"  : pT >= PT_MIN_CODE  and  |eta| <= ETA_CUT_CODE
// Event accepted   : #pass >= N_MIN  and, if OPP_CHARGE, at least one passing
//                    positive and one passing negative muon.
//
// Pipeline (no back-pressure, always ready, 1 word/cycle):
//   stage 1: decode word, evaluate the pT / |eta| comparators, register
//   stage 2: per-event counters; on the last word of an event the decision is
//            registered on out_valid / out_accept
// Latency: result appears 2 clocks after the last word of the event.
// Events with 0 muons are decided on their header word.
//
// Parameters must match model/golden.py Config (see data/*/config.json).
module event_select_v1 #(
    parameter PT_BITS      = 12,
    parameter ETA_BITS     = 10,
    parameter PT_MIN_CODE  = 40,    // 10.0 GeV at 0.25 GeV/LSB
    parameter ETA_CUT_CODE = 240,   // 2.40 at 0.01/LSB
    parameter N_MIN        = 2,
    parameter OPP_CHARGE   = 1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        in_valid,
    input  wire [23:0] in_data,
    output reg         out_valid,   // 1-cycle pulse, one per event
    output reg         out_accept
);
    // ------------------------------------------------------------ stage 1
    wire                 w_hdr = in_data[23];
    wire [3:0]           w_n   = in_data[3:0];
    wire                 w_chg = in_data[22];
    wire [PT_BITS-1:0]   w_pt  = in_data[PT_BITS-1:0];
    wire signed [ETA_BITS-1:0] w_eta = in_data[12 +: ETA_BITS];

    // |eta| in ETA_BITS+1 bits so that -2^(ETA_BITS-1) does not overflow
    wire signed [ETA_BITS:0] eta_ext = {w_eta[ETA_BITS-1], w_eta};
    wire        [ETA_BITS:0] eta_abs = eta_ext[ETA_BITS] ? (~eta_ext + 1'b1) : eta_ext;

    wire w_pass = (w_pt >= PT_MIN_CODE) && (eta_abs <= ETA_CUT_CODE);

    reg       s1_valid, s1_hdr, s1_pass, s1_chg;
    reg [3:0] s1_n;

    always @(posedge clk) begin
        if (!rst_n) begin
            s1_valid <= 1'b0;
            s1_hdr   <= 1'b0;
            s1_pass  <= 1'b0;
            s1_chg   <= 1'b0;
            s1_n     <= 4'd0;
        end else begin
            s1_valid <= in_valid;
            s1_hdr   <= w_hdr;
            s1_pass  <= w_pass;
            s1_chg   <= w_chg;
            s1_n     <= w_n;
        end
    end

    // ------------------------------------------------------------ stage 2
    reg [3:0] remaining;   // muon words still expected in the current event
    reg [3:0] n_pass;      // passing muons so far
    reg [3:0] n_pos;       // passing positive muons so far

    // value of the counters including the word being processed
    wire [3:0] np_next = n_pass + (s1_pass ? 4'd1 : 4'd0);
    wire [3:0] pp_next = n_pos  + ((s1_pass && s1_chg) ? 4'd1 : 4'd0);

    function decide(input [3:0] np, input [3:0] pp);
        begin
            decide = (np >= N_MIN) &&
                     (OPP_CHARGE == 0 || (pp >= 4'd1 && (np - pp) >= 4'd1));
        end
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            remaining  <= 4'd0;
            n_pass     <= 4'd0;
            n_pos      <= 4'd0;
            out_valid  <= 1'b0;
            out_accept <= 1'b0;
        end else begin
            out_valid <= 1'b0;
            if (s1_valid) begin
                if (s1_hdr) begin
                    n_pass <= 4'd0;
                    n_pos  <= 4'd0;
                    if (s1_n == 4'd0) begin
                        remaining  <= 4'd0;
                        out_valid  <= 1'b1;
                        out_accept <= decide(4'd0, 4'd0);
                    end else begin
                        remaining <= s1_n;
                    end
                end else if (remaining != 4'd0) begin
                    n_pass    <= np_next;
                    n_pos     <= pp_next;
                    remaining <= remaining - 4'd1;
                    if (remaining == 4'd1) begin
                        out_valid  <= 1'b1;
                        out_accept <= decide(np_next, pp_next);
                    end
                end
                // else: stray muon word with no open event -> ignored
            end
        end
    end
endmodule
