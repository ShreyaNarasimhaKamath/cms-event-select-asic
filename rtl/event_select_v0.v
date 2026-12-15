// event_select_v0.v -- minimal single-stage streaming selector (architecture v0).
//
// Same ports and stream format as event_select_v1, but the comparators feed the
// per-event counters directly (no stage-1 pipeline registers). Smallest of the
// streaming designs; the long comparator -> counter -> decision path limits the clock.
// Latency: result appears 1 clock after the last word of the event.
module event_select_v0 #(
    parameter PT_BITS      = 12,
    parameter ETA_BITS     = 10,
    parameter PT_MIN_CODE  = 40,
    parameter ETA_CUT_CODE = 240,
    parameter N_MIN        = 2,
    parameter OPP_CHARGE   = 1
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        in_valid,
    input  wire [23:0] in_data,
    output reg         out_valid,
    output reg         out_accept
);
    wire                 w_hdr = in_data[23];
    wire [3:0]           w_n   = in_data[3:0];
    wire                 w_chg = in_data[22];
    wire [PT_BITS-1:0]   w_pt  = in_data[PT_BITS-1:0];
    wire signed [ETA_BITS-1:0] w_eta = in_data[12 +: ETA_BITS];
    wire signed [ETA_BITS:0] eta_ext = {w_eta[ETA_BITS-1], w_eta};
    wire        [ETA_BITS:0] eta_abs = eta_ext[ETA_BITS] ? (~eta_ext + 1'b1) : eta_ext;
    wire w_pass = (w_pt >= PT_MIN_CODE) && (eta_abs <= ETA_CUT_CODE);

    reg [3:0] remaining, n_pass, n_pos;
    wire [3:0] np_next = n_pass + (w_pass ? 4'd1 : 4'd0);
    wire [3:0] pp_next = n_pos  + ((w_pass && w_chg) ? 4'd1 : 4'd0);

    function decide(input [3:0] np, input [3:0] pp);
        begin
            decide = (np >= N_MIN) &&
                     (OPP_CHARGE == 0 || (pp >= 4'd1 && (np - pp) >= 4'd1));
        end
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            remaining <= 4'd0; n_pass <= 4'd0; n_pos <= 4'd0;
            out_valid <= 1'b0; out_accept <= 1'b0;
        end else begin
            out_valid <= 1'b0;
            if (in_valid) begin
                if (w_hdr) begin
                    n_pass <= 4'd0; n_pos <= 4'd0;
                    if (w_n == 4'd0) begin
                        remaining <= 4'd0; out_valid <= 1'b1; out_accept <= decide(4'd0, 4'd0);
                    end else remaining <= w_n;
                end else if (remaining != 4'd0) begin
                    n_pass <= np_next; n_pos <= pp_next; remaining <= remaining - 4'd1;
                    if (remaining == 4'd1) begin
                        out_valid <= 1'b1; out_accept <= decide(np_next, pp_next);
                    end
                end
            end
        end
    end
endmodule
