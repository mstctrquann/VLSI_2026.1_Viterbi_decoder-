module vit_smu_re (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_re_en,
    input  wire       dec_s0,
    input  wire       dec_s1,
    input  wire       dec_s2,
    input  wire       dec_s3,
    output reg  [5:0] hist_hi_s0,
    output reg  [5:0] hist_hi_s1,
    output reg  [5:0] hist_hi_s2,
    output reg  [5:0] hist_hi_s3
);

    wire [4:0] pred_s0;
    wire [4:0] pred_s1;
    wire [4:0] pred_s2;
    wire [4:0] pred_s3;

    assign pred_s0 = dec_s0 ? hist_hi_s1[4:0] : hist_hi_s0[4:0];
    assign pred_s1 = dec_s1 ? hist_hi_s3[4:0] : hist_hi_s2[4:0];
    assign pred_s2 = dec_s2 ? hist_hi_s1[4:0] : hist_hi_s0[4:0];
    assign pred_s3 = dec_s3 ? hist_hi_s3[4:0] : hist_hi_s2[4:0];

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            hist_hi_s0 <= 6'd0;
            hist_hi_s1 <= 6'd0;
            hist_hi_s2 <= 6'd0;
            hist_hi_s3 <= 6'd0;
        end else if (fsm_re_en) begin
            hist_hi_s0 <= {pred_s0, dec_s0};
            hist_hi_s1 <= {pred_s1, dec_s1};
            hist_hi_s2 <= {pred_s2, dec_s2};
            hist_hi_s3 <= {pred_s3, dec_s3};
        end
    end

endmodule
