module vit_pmu (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_init_en,
    input  wire       fsm_update,
    input  wire [2:0] pm_s0,
    input  wire [2:0] pm_s1,
    input  wire [2:0] pm_s2,
    input  wire [2:0] pm_s3,
    output reg  [2:0] pm_prev_s0,
    output reg  [2:0] pm_prev_s1,
    output reg  [2:0] pm_prev_s2,
    output reg  [2:0] pm_prev_s3
);

    localparam [2:0] PM_ZERO = 3'd0;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            pm_prev_s0 <= PM_ZERO;
            pm_prev_s1 <= PM_ZERO;
            pm_prev_s2 <= PM_ZERO;
            pm_prev_s3 <= PM_ZERO;
        end else if (fsm_init_en || fsm_update) begin
            // Data is zero on frame init. Keep reset priority for overlapping enables.
            pm_prev_s0 <= pm_s0 & {3{!fsm_init_en}};
            pm_prev_s1 <= pm_s1 & {3{!fsm_init_en}};
            pm_prev_s2 <= pm_s2 & {3{!fsm_init_en}};
            pm_prev_s3 <= pm_s3 & {3{!fsm_init_en}};
        end
    end

endmodule
