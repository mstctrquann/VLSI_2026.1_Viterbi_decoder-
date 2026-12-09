module vit_acsu (
    input  wire [1:0] bm_00,
    input  wire [1:0] bm_11,
    input  wire [1:0] bm_01,
    input  wire [1:0] bm_10,
    input  wire [4:0] pm_prev_s0,
    input  wire [4:0] pm_prev_s1,
    input  wire [4:0] pm_prev_s2,
    input  wire [4:0] pm_prev_s3,
    output wire [4:0] pm_s0,
    output wire [4:0] pm_s1,
    output wire [4:0] pm_s2,
    output wire [4:0] pm_s3,
    output wire       dec_s0,
    output wire       dec_s1,
    output wire       dec_s2,
    output wire       dec_s3
);

    vit_acs_node u_acs0 (
        .prev_pm_A (pm_prev_s0),
        .prev_pm_B (pm_prev_s1),
        .bm_A      (bm_00),
        .bm_B      (bm_11),
        .pm_new    (pm_s0),
        .o_dec     (dec_s0)
    );

    vit_acs_node u_acs1 (
        .prev_pm_A (pm_prev_s2),
        .prev_pm_B (pm_prev_s3),
        .bm_A      (bm_10),
        .bm_B      (bm_01),
        .pm_new    (pm_s1),
        .o_dec     (dec_s1)
    );

    vit_acs_node u_acs2 (
        .prev_pm_A (pm_prev_s0),
        .prev_pm_B (pm_prev_s1),
        .bm_A      (bm_11),
        .bm_B      (bm_00),
        .pm_new    (pm_s2),
        .o_dec     (dec_s2)
    );

    vit_acs_node u_acs3 (
        .prev_pm_A (pm_prev_s2),
        .prev_pm_B (pm_prev_s3),
        .bm_A      (bm_01),
        .bm_B      (bm_10),
        .pm_new    (pm_s3),
        .o_dec     (dec_s3)
    );

endmodule
