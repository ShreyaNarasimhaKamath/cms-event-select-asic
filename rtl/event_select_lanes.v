// event_select_lanes.v -- N independent v1 selectors, one per input link.
// Each lane has its own 24-bit stream input and its own decision output, so
// aggregate throughput is N words per clock at N times the area.
module event_select_lanes #(
    parameter N            = 4,
    parameter PT_BITS      = 12,
    parameter ETA_BITS     = 10,
    parameter PT_MIN_CODE  = 40,
    parameter ETA_CUT_CODE = 240,
    parameter N_MIN        = 2,
    parameter OPP_CHARGE   = 1
) (
    input  wire            clk,
    input  wire            rst_n,
    input  wire [N-1:0]    in_valid,
    input  wire [24*N-1:0] in_data,
    output wire [N-1:0]    out_valid,
    output wire [N-1:0]    out_accept
);
    genvar l;
    generate
        for (l = 0; l < N; l = l + 1) begin : lane
            event_select_v1 #(
                .PT_BITS(PT_BITS), .ETA_BITS(ETA_BITS),
                .PT_MIN_CODE(PT_MIN_CODE), .ETA_CUT_CODE(ETA_CUT_CODE),
                .N_MIN(N_MIN), .OPP_CHARGE(OPP_CHARGE)
            ) u (
                .clk(clk), .rst_n(rst_n),
                .in_valid(in_valid[l]), .in_data(in_data[24*l +: 24]),
                .out_valid(out_valid[l]), .out_accept(out_accept[l])
            );
        end
    endgenerate
endmodule
