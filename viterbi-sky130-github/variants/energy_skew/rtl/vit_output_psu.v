module vit_output_psu (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_output_en,
    input  wire [2:0] pm_s0,
    input  wire [2:0] pm_s1,
    input  wire [2:0] pm_s2,
    input  wire [2:0] pm_s3,
    input  wire [5:0] hist_hi_s0,
    input  wire [5:0] hist_hi_s1,
    input  wire [5:0] hist_hi_s2,
    input  wire [5:0] hist_hi_s3,
    output reg  [7:0] output_data
);

    wire [2:0] pm_s0_g;
    wire [2:0] pm_s1_g;
    wire [2:0] pm_s2_g;
    wire [2:0] pm_s3_g;
    wire       cmp_01;
    wire [2:0] min_pm_01;
    wire [5:0] hist_01;
    wire       cmp_23;
    wire [2:0] min_pm_23;
    wire [5:0] hist_23;
    wire       cmp_final;
    wire [5:0] selected_hi;
    wire       win_lsb1;

    assign pm_s0_g     = pm_s0 & {3{fsm_output_en}};
    assign pm_s1_g     = pm_s1 & {3{fsm_output_en}};
    assign pm_s2_g     = pm_s2 & {3{fsm_output_en}};
    assign pm_s3_g     = pm_s3 & {3{fsm_output_en}};

    assign cmp_01      = (pm_s1_g < pm_s0_g);
    assign min_pm_01   = cmp_01 ? pm_s1_g    : pm_s0_g;
    assign hist_01     = cmp_01 ? hist_hi_s1 : hist_hi_s0;

    assign cmp_23      = (pm_s3_g < pm_s2_g);
    assign min_pm_23   = cmp_23 ? pm_s3_g    : pm_s2_g;
    assign hist_23     = cmp_23 ? hist_hi_s3 : hist_hi_s2;

    assign cmp_final   = (min_pm_23 < min_pm_01);
    assign selected_hi = cmp_final ? hist_23 : hist_01;
    assign win_lsb1    = cmp_final ? cmp_23  : cmp_01;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            output_data <= 8'd0;
        end else if (fsm_output_en) begin
            output_data <= {selected_hi, win_lsb1, cmp_final};
        end
    end

endmodule
