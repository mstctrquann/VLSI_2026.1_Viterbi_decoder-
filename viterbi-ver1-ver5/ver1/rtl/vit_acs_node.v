module vit_acs_node (
    input  wire [4:0] prev_pm_A,
    input  wire [4:0] prev_pm_B,
    input  wire [1:0] bm_A,
    input  wire [1:0] bm_B,
    output wire [4:0] pm_new,
    output wire       o_dec
);

    wire [4:0] cand_pm_A;
    wire [4:0] cand_pm_B;

    assign cand_pm_A = prev_pm_A + {3'b000, bm_A};
    assign cand_pm_B = prev_pm_B + {3'b000, bm_B};
    assign o_dec     = (cand_pm_B < cand_pm_A) ? 1'b1 : 1'b0;
    assign pm_new    = o_dec ? cand_pm_B : cand_pm_A;

endmodule
