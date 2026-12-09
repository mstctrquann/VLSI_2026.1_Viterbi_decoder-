module vit_smu_re (
    input  wire       clk,
    input  wire       rstn,
    input  wire       fsm_init_en,
    input  wire       fsm_update,
    input  wire       dec_s0,
    input  wire       dec_s1,
    input  wire       dec_s2,
    input  wire       dec_s3,
    output reg  [7:0] history_s0,
    output reg  [7:0] history_s1,
    output reg  [7:0] history_s2,
    output reg  [7:0] history_s3
);

    wire [6:0] pred_s0;
    wire [6:0] pred_s1;
    wire [6:0] pred_s2;
    wire [6:0] pred_s3;

    assign pred_s0 = dec_s0 ? history_s1[6:0] : history_s0[6:0];
    assign pred_s1 = dec_s1 ? history_s3[6:0] : history_s2[6:0];
    assign pred_s2 = dec_s2 ? history_s1[6:0] : history_s0[6:0];
    assign pred_s3 = dec_s3 ? history_s3[6:0] : history_s2[6:0];

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            history_s0 <= 8'd0;
            history_s1 <= 8'd0;
            history_s2 <= 8'd0;
            history_s3 <= 8'd0;
        end else if (fsm_init_en) begin
            history_s0 <= 8'd0;
            history_s1 <= 8'd0;
            history_s2 <= 8'd0;
            history_s3 <= 8'd0;
        end else if (fsm_update) begin
            history_s0 <= {pred_s0, 1'b0};
            history_s1 <= {pred_s1, 1'b0};
            history_s2 <= {pred_s2, 1'b1};
            history_s3 <= {pred_s3, 1'b1};
        end
    end

endmodule
