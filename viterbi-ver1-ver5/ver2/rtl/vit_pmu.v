module vit_pmu (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_init_en,
    input  wire       fsm_update,
    input  wire [3:0] pm_s0,
    input  wire [3:0] pm_s1,
    input  wire [3:0] pm_s2,
    input  wire [3:0] pm_s3,
    output reg  [3:0] pm_prev_s0,
    output reg  [3:0] pm_prev_s1,
    output reg  [3:0] pm_prev_s2,
    output reg  [3:0] pm_prev_s3
);

    localparam [3:0] PM_ZERO    = 4'd0;
    localparam [3:0] PM_PENALTY = 4'd8;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            pm_prev_s0 <= PM_ZERO;
            pm_prev_s1 <= PM_PENALTY;
            pm_prev_s2 <= PM_PENALTY;
            pm_prev_s3 <= PM_PENALTY;
        end else if (fsm_init_en) begin
            pm_prev_s0 <= PM_ZERO;
            pm_prev_s1 <= PM_PENALTY;
            pm_prev_s2 <= PM_PENALTY;
            pm_prev_s3 <= PM_PENALTY;
        end else if (fsm_update) begin
            pm_prev_s0 <= pm_s0;
            pm_prev_s1 <= pm_s1;
            pm_prev_s2 <= pm_s2;
            pm_prev_s3 <= pm_s3;
        end
    end

endmodule
