// event_select_v2.v -- event-parallel selector (architecture v2).
//
// One whole event per clock. The input beat carries the muon count and up to MAX_MUONS
// muon slots side by side, so all comparators run in parallel and there is no per-event
// serial counting. Beat layout (produced by model/make_wide.py from the golden stream):
//   ev_data[3:0]                 number of valid muons n (0..MAX_MUONS)
//   ev_data[4+23*i +: 23]        slot i = {charge, eta[9:0], pT[11:0]}   (same bits as a stream muon word)
// Pipeline: stage 1 registers per-slot pass / pass-and-positive flags; stage 2 adds them up,
// decides, and registers the result. Latency 2 clocks, throughput 1 event per clock.
module event_select_v2 #(
    parameter PT_BITS      = 12,
    parameter ETA_BITS     = 10,
    parameter PT_MIN_CODE  = 40,
    parameter ETA_CUT_CODE = 240,
    parameter N_MIN        = 2,
    parameter OPP_CHARGE   = 1,
    parameter MAX_MUONS    = 8
) (
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         ev_valid,
    input  wire [4+23*MAX_MUONS-1:0]    ev_data,
    output reg                          out_valid,
    output reg                          out_accept
);
    localparam MW = 1 + ETA_BITS + PT_BITS;   // 23

    wire [3:0] n = ev_data[3:0];
    wire [MAX_MUONS-1:0] pass_c, pos_c;

    genvar i;
    generate
        for (i = 0; i < MAX_MUONS; i = i + 1) begin : slot
            wire [MW-1:0]              m   = ev_data[4 + MW*i +: MW];
            wire [PT_BITS-1:0]         pt  = m[PT_BITS-1:0];
            wire signed [ETA_BITS-1:0] eta = m[PT_BITS +: ETA_BITS];
            wire chg = m[MW-1];
            wire signed [ETA_BITS:0] eta_ext = {eta[ETA_BITS-1], eta};
            wire        [ETA_BITS:0] eta_abs = eta_ext[ETA_BITS] ? (~eta_ext + 1'b1) : eta_ext;
            assign pass_c[i] = (i < n) && (pt >= PT_MIN_CODE) && (eta_abs <= ETA_CUT_CODE);
            assign pos_c[i]  = pass_c[i] && chg;
        end
    endgenerate

    reg                  s1_valid;
    reg [MAX_MUONS-1:0]  s1_pass, s1_pos;

    always @(posedge clk) begin
        if (!rst_n) begin
            s1_valid <= 1'b0; s1_pass <= {MAX_MUONS{1'b0}}; s1_pos <= {MAX_MUONS{1'b0}};
        end else begin
            s1_valid <= ev_valid; s1_pass <= pass_c; s1_pos <= pos_c;
        end
    end

    reg [3:0] np, pp;
    integer k;
    always @* begin
        np = 4'd0; pp = 4'd0;
        for (k = 0; k < MAX_MUONS; k = k + 1) begin
            np = np + {3'd0, s1_pass[k]};
            pp = pp + {3'd0, s1_pos[k]};
        end
    end

    wire acc = (np >= N_MIN) && (OPP_CHARGE == 0 || (pp >= 4'd1 && (np - pp) >= 4'd1));

    always @(posedge clk) begin
        if (!rst_n) begin
            out_valid <= 1'b0; out_accept <= 1'b0;
        end else begin
            out_valid  <= s1_valid;
            out_accept <= acc;
        end
    end
endmodule
