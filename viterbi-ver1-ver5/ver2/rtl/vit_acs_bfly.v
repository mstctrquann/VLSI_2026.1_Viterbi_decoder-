module vit_acs_bfly (
    input  wire [3:0] prev_pm_A,
    input  wire [3:0] prev_pm_B,
    input  wire [1:0] bm_top_A,
    input  wire [1:0] bm_top_B,
    output wire [3:0] pm_top,
    output wire [3:0] pm_bot,
    output wire       dec_top,
    output wire       dec_bot
);

    wire [4:0] pm_diff;
    wire       d_lt_m2;
    wire       d_lt_0;
    wire       d_lt_p2;
    wire [3:0] sum_A_t;
    wire [3:0] sum_B_t;
    wire [3:0] sum_A_b;
    wire [3:0] sum_B_b;

    assign pm_diff = {1'b0, prev_pm_B} - {1'b0, prev_pm_A};

    assign d_lt_m2 = pm_diff[4] && !pm_diff[1];
    assign d_lt_0  = pm_diff[4];
    assign d_lt_p2 = pm_diff[4] || (!pm_diff[3] && !pm_diff[1]);

    assign dec_top = bm_top_A[1] ? d_lt_p2 : (bm_top_B[1] ? d_lt_m2 : d_lt_0);
    assign dec_bot = bm_top_B[1] ? d_lt_p2 : (bm_top_A[1] ? d_lt_m2 : d_lt_0);

    assign sum_A_t = prev_pm_A + {2'b00, bm_top_A};
    assign sum_B_t = prev_pm_B + {2'b00, bm_top_B};
    assign sum_A_b = prev_pm_A + {2'b00, bm_top_B};
    assign sum_B_b = prev_pm_B + {2'b00, bm_top_A};

    assign pm_top = dec_top ? sum_B_t : sum_A_t;
    assign pm_bot = dec_bot ? sum_B_b : sum_A_b;

endmodule
