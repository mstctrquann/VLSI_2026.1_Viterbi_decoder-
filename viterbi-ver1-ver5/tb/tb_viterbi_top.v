`timescale 1ns/1ps

module tb_viterbi_top;

    localparam integer NUM_DATASET    = 1025;
    localparam integer NUM_DIVERSE    = 4096;
    localparam integer NUM_EXHAUSTIVE = 65536;
    localparam real    CLK_PERIOD     = 5.0;

    reg         clk;
    reg         rstn;
    reg         viterbi_enable;
    reg  [15:0] input_data;
    wire [7:0]  output_data;
    wire        output_done;

    reg [15:0] stim_in     [0:NUM_DATASET-1];
    reg [7:0]  exp_out     [0:NUM_DATASET-1];
    reg [15:0] div_stim_in [0:NUM_DIVERSE-1];
    reg [7:0]  div_exp_out [0:NUM_DIVERSE-1];
    reg [15:0] exh_stim_in [0:NUM_EXHAUSTIVE-1];
    reg [7:0]  exh_exp_out [0:NUM_EXHAUSTIVE-1];

    reg [8*256-1:0] vector_dir;
    reg [8*64-1:0]  ver_name;
    reg             pm_zero_mode;
    reg [8*300-1:0] in_path;
    reg [8*300-1:0] out_path;
    reg [8*300-1:0] div_in_path;
    reg [8*300-1:0] div_out_path;
    reg [8*300-1:0] exh_in_path;
    reg [8*300-1:0] exh_out_path;

    integer total_checks;
    integer total_pass;
    integer total_fail;
    integer tc_pass;
    integer tc_fail;
    integer tc_count;
    integer cyc_count;
    integer rng_state;

    viterbi_top u_dut (
        .clk            (clk),
        .rstn           (rstn),
        .viterbi_enable (viterbi_enable),
        .input_data     (input_data),
        .output_data    (output_data),
        .output_done    (output_done)
    );

    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD / 2.0) clk = ~clk;
    end

    always @(posedge clk or negedge rstn) begin
        if (!rstn)
            cyc_count <= 0;
        else
            cyc_count <= cyc_count + 1;
    end

    function [15:0] encode_conv_k3;
        input [7:0] msg;
        integer k;
        reg s1, s0, u, c1, c0;
        begin
            s1 = 1'b0;
            s0 = 1'b0;
            encode_conv_k3 = 16'd0;
            for (k = 7; k >= 0; k = k - 1) begin
                u  = msg[k];
                c1 = u ^ s1 ^ s0;
                c0 = u ^ s0;
                encode_conv_k3 = {encode_conv_k3[13:0], c1, c0};
                s0 = s1;
                s1 = u;
            end
        end
    endfunction

    function [31:0] next_lfsr;
        input [31:0] s;
        begin
            next_lfsr = {s[30:0], s[31] ^ s[21] ^ s[1] ^ s[0]};
        end
    endfunction

    task automatic begin_tc;
        begin
            tc_pass  = 0;
            tc_fail  = 0;
            tc_count = tc_count + 1;
        end
    endtask

    task automatic end_tc;
        input [8*40-1:0] tc_id;
        input [8*40-1:0] task_name;
        begin
            total_checks = total_checks + tc_pass + tc_fail;
            total_pass   = total_pass + tc_pass;
            total_fail   = total_fail + tc_fail;
            if (tc_fail == 0 && tc_pass > 0)
                $display("  [PASS] %-10s | %-34s | checks=%0d", tc_id, task_name, tc_pass);
            else
                $display("  [FAIL] %-10s | %-34s | pass=%0d fail=%0d", tc_id, task_name, tc_pass, tc_fail);
        end
    endtask

    task automatic check_frame_exact;
        input [15:0] frame_in;
        input [7:0]  expected_byte;
        input        use_expected_byte;
        input [8*32-1:0] tag;
        integer c;
        reg early_done;
        reg [7:0] exp_chk;
        begin
            exp_chk = use_expected_byte ? expected_byte : exh_exp_out[frame_in];
            @(negedge clk);
            input_data     = frame_in;
            viterbi_enable = 1'b1;
            @(posedge clk);

            @(negedge clk);
            viterbi_enable = 1'b0;
            input_data     = 16'h0000;

            early_done = 1'b0;
            for (c = 1; c <= 8; c = c + 1) begin
                @(posedge clk);
                #1;
                if (output_done !== 1'b0)
                    early_done = 1'b1;
            end

            @(posedge clk);
            #1;
            if (!early_done &&
                output_done === 1'b1 &&
                (^frame_in !== 1'bx) &&
                output_data === exp_chk) begin
                @(posedge clk);
                #1;
                if (output_done === 1'b0) begin
                    tc_pass = tc_pass + 1;
                end else begin
                    tc_fail = tc_fail + 1;
                    $display("    [ERR] %0s: output_done stayed high at T10", tag);
                end
            end else begin
                tc_fail = tc_fail + 1;
                $display("    [ERR] %0s: in=0x%04h exp=0x%02h got=0x%02h done=%b early=%b",
                         tag, frame_in, exp_chk, output_data, output_done, early_done);
                @(posedge clk);
            end
        end
    endtask

    task automatic check_held_enable;
        input [7:0]   msg;
        input integer hold_cycles;
        input [15:0]  noise_data;
        integer c;
        reg [15:0] frame_in;
        reg early_done;
        begin
            frame_in   = encode_conv_k3(msg);
            early_done = 1'b0;
            @(negedge clk);
            input_data     = frame_in;
            viterbi_enable = 1'b1;
            @(posedge clk);

            for (c = 1; c <= 8; c = c + 1) begin
                @(negedge clk);
                input_data     = noise_data;
                viterbi_enable = (c < hold_cycles) ? 1'b1 : 1'b0;
                @(posedge clk);
                #1;
                if (output_done !== 1'b0)
                    early_done = 1'b1;
            end

            @(negedge clk);
            viterbi_enable = 1'b0;
            input_data     = 16'h0000;
            @(posedge clk);
            #1;
            if (!early_done && output_done === 1'b1 && output_data === msg)
                tc_pass = tc_pass + 1;
            else begin
                tc_fail = tc_fail + 1;
                $display("    [ERR] HeldEnable(%0d): exp=0x%02h got=0x%02h done=%b", hold_cycles, msg, output_data, output_done);
            end
            @(posedge clk);
        end
    endtask
    //  Testcases

    task automatic tc_01_poweron_default_fsm;
        begin
            begin_tc();
            #1;
            rstn           = 1'b0;
            viterbi_enable = 1'b0;
            input_data     = 16'd0;
            #1;
            if (output_done === 1'b0 && output_data === 8'd0)
                tc_pass = tc_pass + 1;
            else
                tc_fail = tc_fail + 1;
            #(CLK_PERIOD * 2);
            @(negedge clk);
            rstn = 1'b1;
            repeat (4) begin
                @(negedge clk);
                input_data = 16'hAAAA;
                @(posedge clk);
                #1;
                if (output_done === 1'b0 && output_data === 8'd0)
                    tc_pass = tc_pass + 1;
                else
                    tc_fail = tc_fail + 1;
            end
            input_data = 16'd0;
            end_tc("TC_01", "tc_01_poweron_default_fsm");
        end
    endtask

    task automatic tc_02_async_reset_pipe_run;
        begin
            begin_tc();
            @(negedge clk);
            input_data     = encode_conv_k3(8'hA5);
            viterbi_enable = 1'b1;
            @(posedge clk);
            @(negedge clk);
            viterbi_enable = 1'b0;
            repeat (2) @(posedge clk);
            #1;
            rstn = 1'b0;
            #1;
            if (output_done === 1'b0 && output_data === 8'd0)
                tc_pass = tc_pass + 1;
            else
                tc_fail = tc_fail + 1;
            @(posedge clk);
            @(negedge clk);
            rstn = 1'b1;
            check_frame_exact(encode_conv_k3(8'h5A), 8'h5A, 1'b1, "TC02_Rec");
            end_tc("TC_02", "tc_02_async_reset_pipe_run");
        end
    endtask

    task automatic tc_03_async_reset_pipe_drain;
        begin
            begin_tc();
            @(negedge clk);
            input_data     = encode_conv_k3(8'h3C);
            viterbi_enable = 1'b1;
            @(posedge clk);
            @(negedge clk);
            viterbi_enable = 1'b0;
            repeat (7) @(posedge clk);
            #1;
            rstn = 1'b0;
            #1;
            if (output_done === 1'b0 && output_data === 8'd0)
                tc_pass = tc_pass + 1;
            else
                tc_fail = tc_fail + 1;
            @(posedge clk);
            @(negedge clk);
            rstn = 1'b1;
            check_frame_exact(encode_conv_k3(8'hC3), 8'hC3, 1'b1, "TC03_Rec");
            end_tc("TC_03", "tc_03_async_reset_pipe_drain");
        end
    endtask

    task automatic tc_04_async_reset_output;
        begin
            begin_tc();
            @(negedge clk);
            input_data     = encode_conv_k3(8'hF0);
            viterbi_enable = 1'b1;
            @(posedge clk);
            @(negedge clk);
            viterbi_enable = 1'b0;
            repeat (8) @(posedge clk);
            #1;
            rstn = 1'b0;
            @(posedge clk);
            #1;
            if (output_done === 1'b0 && output_data === 8'd0)
                tc_pass = tc_pass + 1;
            else
                tc_fail = tc_fail + 1;
            @(negedge clk);
            rstn = 1'b1;
            check_frame_exact(encode_conv_k3(8'h0F), 8'h0F, 1'b1, "TC04_Rec");
            end_tc("TC_04", "tc_04_async_reset_output");
        end
    endtask

    task automatic tc_05_dataset_1025_vectors;
        integer idx;
        begin
            begin_tc();
            for (idx = 0; idx < NUM_DATASET; idx = idx + 1)
                check_frame_exact(stim_in[idx], exp_out[idx], 1'b1, "TC05_Dataset");
            end_tc("TC_05", "tc_05_dataset_1025_vectors");
        end
    endtask

    task automatic tc_06_boundary_all_zeros;
        begin
            begin_tc();
            check_frame_exact(encode_conv_k3(8'h00), 8'h00, 1'b1, "TC06_Zero");
            end_tc("TC_06", "tc_06_boundary_all_zeros");
        end
    endtask

    task automatic tc_07_boundary_all_ones;
        begin
            begin_tc();
            check_frame_exact(encode_conv_k3(8'hFF), 8'hFF, 1'b1, "TC07_Ones");
            end_tc("TC_07", "tc_07_boundary_all_ones");
        end
    endtask

    task automatic tc_08_exhaustive_256_msgs;
        integer m;
        begin
            begin_tc();
            for (m = 0; m < 256; m = m + 1)
                check_frame_exact(encode_conv_k3(m[7:0]), m[7:0], 1'b1, "TC08_Exh256");
            end_tc("TC_08", "tc_08_exhaustive_256_msgs");
        end
    endtask

    task automatic tc_09_alternating_patterns;
        integer k;
        reg [7:0] pats [0:7];
        begin
            begin_tc();
            pats[0] = 8'h55; pats[1] = 8'hAA; pats[2] = 8'h33; pats[3] = 8'hCC;
            pats[4] = 8'h0F; pats[5] = 8'hF0; pats[6] = 8'h96; pats[7] = 8'h69;
            for (k = 0; k < 8; k = k + 1)
                check_frame_exact(encode_conv_k3(pats[k]), pats[k], 1'b1, "TC09_Alt");
            end_tc("TC_09", "tc_09_alternating_patterns");
        end
    endtask

    task automatic tc_10_acs_tiebreak_all_states;
        integer k;
        reg [15:0] cw;
        begin
            begin_tc();
            for (k = 0; k < 32; k = k + 1) begin
                cw = {k[3:0], 4'b0110, 4'b1001, ~k[3:0]};
                check_frame_exact(cw, 8'd0, 1'b0, "TC10_ACSTie");
            end
            end_tc("TC_10", "tc_10_acs_tiebreak_all_states");
        end
    endtask

    task automatic tc_11_psu_tiebreak_min_pm;
        integer k;
        reg [15:0] cw;
        begin
            begin_tc();
            cw = 16'h0000; check_frame_exact(cw, 8'd0, 1'b0, "TC11_S00");
            cw = 16'hFF00; check_frame_exact(cw, 8'd0, 1'b0, "TC11_Tie");
            cw = 16'h00FF; check_frame_exact(cw, 8'd0, 1'b0, "TC11_S11");
            cw = 16'h55AA; check_frame_exact(cw, 8'd0, 1'b0, "TC11_Mix1");
            cw = 16'hAA55; check_frame_exact(cw, 8'd0, 1'b0, "TC11_Mix2");
            for (k = 0; k < 16; k = k + 1) begin
                cw = {2'b11, k[3:0], 2'b01, 4'b1010, k[3:0]};
                check_frame_exact(cw, 8'd0, 1'b0, "TC11_Sweep");
            end
            end_tc("TC_11", "tc_11_psu_tiebreak_min_pm");
        end
    endtask

    task automatic tc_12_enable_held_2cyc;
        begin
            begin_tc();
            check_held_enable(8'hA5, 2, 16'hFFFF);
            check_held_enable(8'h19, 2, 16'h5A5A);
            end_tc("TC_12", "tc_12_enable_held_2cyc");
        end
    endtask

    task automatic tc_13_enable_held_5cyc;
        begin
            begin_tc();
            check_held_enable(8'h3C, 5, 16'hAAAA);
            check_held_enable(8'hE7, 5, 16'hFFFF);
            end_tc("TC_13", "tc_13_enable_held_5cyc");
        end
    endtask

    task automatic tc_14_enable_held_9cyc;
        begin
            begin_tc();
            check_held_enable(8'hFF, 9, 16'h5555);
            check_held_enable(8'h5A, 9, 16'hFFFF);
            end_tc("TC_14", "tc_14_enable_held_9cyc");
        end
    endtask

    task automatic tc_15_spurious_enable_pulses;
        integer tcyc, c;
        reg [7:0] msg;
        reg [15:0] frame_in;
        begin
            begin_tc();
            for (tcyc = 1; tcyc <= 9; tcyc = tcyc + 1) begin
                msg = (8'h37 + tcyc[7:0] * 8'h1D);
                frame_in = encode_conv_k3(msg);
                @(negedge clk);
                input_data     = frame_in;
                viterbi_enable = 1'b1;
                @(posedge clk);
                for (c = 1; c <= 8; c = c + 1) begin
                    @(negedge clk);
                    if (c == tcyc) begin
                        viterbi_enable = 1'b1;
                        input_data     = 16'hDEAD;
                    end else begin
                        viterbi_enable = 1'b0;
                        input_data     = 16'h5A5A;
                    end
                    @(posedge clk);
                end
                @(negedge clk);
                viterbi_enable = (tcyc == 9) ? 1'b1 : 1'b0;
                input_data     = (tcyc == 9) ? 16'hBEEF : 16'h0000;
                @(posedge clk);
                #1;
                if (output_done === 1'b1 && output_data === msg)
                    tc_pass = tc_pass + 1;
                else
                    tc_fail = tc_fail + 1;
                @(negedge clk);
                viterbi_enable = 1'b0;
                @(posedge clk);
            end
            end_tc("TC_15", "tc_15_spurious_enable_pulses");
        end
    endtask

    task automatic tc_16_output_done_pulse_width;
        integer k;
        reg [7:0] exp_hold;
        reg hold_ok;
        begin
            begin_tc();
            exp_hold = 8'hB4;
            check_frame_exact(encode_conv_k3(exp_hold), exp_hold, 1'b1, "TC16_Pulse");
            hold_ok = 1'b1;
            for (k = 0; k < 6; k = k + 1) begin
                @(negedge clk);
                input_data = 16'hFFFF ^ k[15:0];
                @(posedge clk);
                #1;
                if (output_done !== 1'b0 || output_data !== exp_hold)
                    hold_ok = 1'b0;
            end
            if (hold_ok)
                tc_pass = tc_pass + 1;
            else
                tc_fail = tc_fail + 1;
            end_tc("TC_16", "tc_16_output_done_pulse_width");
        end
    endtask

    task automatic run_b2b_burst;
        input integer count;
        input [8*128-1:0] mode_tag;
        input integer mode;
        integer i, m, prev_done_cyc;
        reg [7:0] msg;
        reg [7:0] next_msg;
        begin
            msg = 8'h00;
            @(negedge clk);
            input_data     = encode_conv_k3(msg);
            viterbi_enable = 1'b1;
            @(posedge clk);
            prev_done_cyc = -1;

            for (i = 0; i < count; i = i + 1) begin
                for (m = 1; m <= 8; m = m + 1) begin
                    @(negedge clk);
                    viterbi_enable = 1'b0;
                    input_data     = 16'h0000;
                    @(posedge clk);
                end
                @(posedge clk);
                #1;
                if (output_done === 1'b1 && output_data === msg &&
                    (i == 0 || (cyc_count - prev_done_cyc) == 10))
                    tc_pass = tc_pass + 1;
                else begin
                    tc_fail = tc_fail + 1;
                    $display("    [ERR] %0s[%0d]: exp=0x%02h got=0x%02h done=%b dcyc=%0d",
                             mode_tag, i, msg, output_data, output_done, cyc_count - prev_done_cyc);
                end
                prev_done_cyc = cyc_count;

                if (i < count - 1) begin
                    if (mode == 0)
                        next_msg = ((i + 1) * 8'h11) ^ 8'hA5;
                    else
                        next_msg = (i[0] == 1'b0) ? 8'hFF : 8'h5A;
                    if (mode == 1 && (i % 4 == 3))
                        next_msg = 8'h00;
                    msg = next_msg;
                    @(negedge clk);
                    input_data     = encode_conv_k3(msg);
                    viterbi_enable = 1'b1;
                    @(posedge clk);
                end else begin
                    @(negedge clk);
                    viterbi_enable = 1'b0;
                    input_data     = 16'h0000;
                    @(posedge clk);
                end
            end
        end
    endtask

    task automatic tc_17_b2b_16frames_zero_dead;
        begin
            begin_tc();
            run_b2b_burst(16, "TC17_B2B16", 0);
            end_tc("TC_17", "tc_17_b2b_16frames_zero_dead");
        end
    endtask

    task automatic tc_18_b2b_mixed_payloads;
        begin
            begin_tc();
            run_b2b_burst(8, "TC18_B2BMix", 1);
            end_tc("TC_18", "tc_18_b2b_mixed_payloads");
        end
    endtask

    task automatic tc_19_b2b_idle_resumption;
        integer g;
        begin
            begin_tc();
            for (g = 1; g <= 4; g = g + 1) begin
                repeat (g) @(posedge clk);
                check_frame_exact(encode_conv_k3(g[7:0] * 8'h2D), g[7:0] * 8'h2D, 1'b1, "TC19_Gap");
            end
            end_tc("TC_19", "tc_19_b2b_idle_resumption");
        end
    endtask

    task automatic tc_20_single_bit_err_pos0_7;
        integer m, b;
        reg [7:0] msgs [0:3];
        begin
            begin_tc();
            msgs[0] = 8'h00; msgs[1] = 8'h54; msgs[2] = 8'hA8; msgs[3] = 8'hFC;
            for (m = 0; m < 4; m = m + 1)
                for (b = 0; b <= 7; b = b + 1)
                    check_frame_exact(encode_conv_k3(msgs[m]) ^ (16'd1 << b), msgs[m], 1'b1, "TC20_1ErrLo");
            end_tc("TC_20", "tc_20_single_bit_err_pos0_7");
        end
    endtask

    task automatic tc_21_single_bit_err_pos8_15;
        integer m, b;
        reg [7:0] msgs [0:3];
        begin
            begin_tc();
            msgs[0] = 8'h00; msgs[1] = 8'h54; msgs[2] = 8'hA8; msgs[3] = 8'hFC;
            for (m = 0; m < 4; m = m + 1)
                for (b = 8; b <= 15; b = b + 1)
                    check_frame_exact(encode_conv_k3(msgs[m]) ^ (16'd1 << b), msgs[m], 1'b1, "TC21_1ErrHi");
            end_tc("TC_21", "tc_21_single_bit_err_pos8_15");
        end
    endtask

    task automatic tc_22_double_bit_err_separated;
        integer k;
        reg [15:0] err_vec;
        begin
            begin_tc();
            for (k = 2; k < 6; k = k + 1) begin
                err_vec = (16'd1 << k) | (16'd1 << (k + 10));
                if (pm_zero_mode && (k == 3))
                    check_frame_exact(encode_conv_k3(8'hA5) ^ err_vec, 8'd0, 1'b0, "TC22_2ErrA5");
                else
                    check_frame_exact(encode_conv_k3(8'hA5) ^ err_vec, 8'hA5, 1'b1, "TC22_2ErrA5");
                check_frame_exact(encode_conv_k3(8'h3C) ^ err_vec, 8'h3C, 1'b1, "TC22_2Err3C");
            end
            for (k = 0; k < 2; k = k + 1) begin
                err_vec = (16'd1 << k) | (16'd1 << (k + 10));
                check_frame_exact(encode_conv_k3(8'hA5) ^ err_vec, 8'd0, 1'b0, "TC22_2ErrTailA5");
                check_frame_exact(encode_conv_k3(8'h3C) ^ err_vec, 8'h3C, 1'b1, "TC22_2ErrTail3C");
            end
            end_tc("TC_22", "tc_22_double_bit_err_separated");
        end
    endtask

    task automatic tc_23_burst_err_golden_match;
        integer k;
        reg [15:0] cw;
        begin
            begin_tc();
            cw = 16'hFFFF; check_frame_exact(cw, 8'd0, 1'b0, "TC23_AllF");
            cw = 16'hAAAA; check_frame_exact(cw, 8'd0, 1'b0, "TC23_AAAA");
            cw = 16'h5555; check_frame_exact(cw, 8'd0, 1'b0, "TC23_5555");
            for (k = 0; k < 16; k = k + 1) begin
                cw = encode_conv_k3(8'h7E) ^ (16'h0007 << k);
                check_frame_exact(cw, 8'd0, 1'b0, "TC23_Burst3");
            end
            end_tc("TC_23", "tc_23_burst_err_golden_match");
        end
    endtask

    task automatic tc_24_bmu_all_symbol_transitions;
        integer k;
        reg [15:0] cw;
        begin
            begin_tc();
            for (k = 0; k < 4; k = k + 1) begin
                cw = {k[1:0], 2'b00, 2'b01, 2'b10, 2'b11, 2'b10, 2'b01, 2'b00};
                check_frame_exact(cw, 8'd0, 1'b0, "TC24_Sym");
                cw = {k[1:0], 2'b11, 2'b10, 2'b01, 2'b00, 2'b01, 2'b10, 2'b11};
                check_frame_exact(cw, 8'd0, 1'b0, "TC24_SymInv");
            end
            end_tc("TC_24", "tc_24_bmu_all_symbol_transitions");
        end
    endtask

    task automatic tc_25_random_stress_golden;
        integer k;
        reg [15:0] cw;
        begin
            begin_tc();
            rng_state = 32'hCAFE_BEEF;
            for (k = 0; k < 256; k = k + 1) begin
                rng_state = next_lfsr(rng_state);
                cw = rng_state[15:0];
                check_frame_exact(cw, 8'd0, 1'b0, "TC25_LFSR");
            end
            end_tc("TC_25", "tc_25_random_stress_golden");
        end
    endtask

    task automatic tc_26_diverse_exhaustive_scoreboard;
        integer i, m;
        integer d_pass, d_fail;
        integer e_pass, e_fail;
        reg     early_err;
        begin
            begin_tc();

            d_pass = 0;
            d_fail = 0;

            @(negedge clk);
            input_data     = div_stim_in[0];
            viterbi_enable = 1'b1;
            @(posedge clk);

            for (i = 0; i < NUM_DIVERSE; i = i + 1) begin
                early_err = 1'b0;
                for (m = 1; m <= 8; m = m + 1) begin
                    @(negedge clk);
                    viterbi_enable = 1'b0;
                    input_data     = 16'h0000;
                    @(posedge clk);
                    #1;
                    if (output_done !== 1'b0)
                        early_err = 1'b1;
                end
                @(posedge clk);
                #1;
                if (!early_err && output_done === 1'b1 && output_data === div_exp_out[i]) begin
                    d_pass = d_pass + 1;
                end else begin
                    d_fail = d_fail + 1;
                    if (d_fail <= 5)
                        $display("    [ERR] TC26_Div[%0d]: in=0x%04h exp=0x%02h got=0x%02h done=%b early=%b",
                                 i, div_stim_in[i], div_exp_out[i], output_data, output_done, early_err);
                end
                if (i < NUM_DIVERSE - 1) begin
                    @(negedge clk);
                    input_data     = div_stim_in[i + 1];
                    viterbi_enable = 1'b1;
                    @(posedge clk);
                end else begin
                    @(negedge clk);
                    viterbi_enable = 1'b0;
                    input_data     = 16'h0000;
                    @(posedge clk);
                end
            end

            e_pass = 0;
            e_fail = 0;

            @(negedge clk);
            input_data     = exh_stim_in[0];
            viterbi_enable = 1'b1;
            @(posedge clk);

            for (i = 0; i < NUM_EXHAUSTIVE; i = i + 1) begin
                early_err = 1'b0;
                for (m = 1; m <= 8; m = m + 1) begin
                    @(negedge clk);
                    viterbi_enable = 1'b0;
                    input_data     = 16'h0000;
                    @(posedge clk);
                    #1;
                    if (output_done !== 1'b0)
                        early_err = 1'b1;
                end
                @(posedge clk);
                #1;
                if (!early_err && output_done === 1'b1 &&
                    exh_stim_in[i] === i[15:0] &&
                    output_data === exh_exp_out[i]) begin
                    e_pass = e_pass + 1;
                end else begin
                    e_fail = e_fail + 1;
                    if (e_fail <= 5)
                        $display("    [ERR] TC26_Exh[%0d]: in=0x%04h exp=0x%02h got=0x%02h done=%b early=%b",
                                 i, exh_stim_in[i], exh_exp_out[i], output_data, output_done, early_err);
                end
                if (i < NUM_EXHAUSTIVE - 1) begin
                    @(negedge clk);
                    input_data     = exh_stim_in[i + 1];
                    viterbi_enable = 1'b1;
                    @(posedge clk);
                end else begin
                    @(negedge clk);
                    viterbi_enable = 1'b0;
                    input_data     = 16'h0000;
                    @(posedge clk);
                end
            end

            tc_pass = d_pass + e_pass;
            tc_fail = d_fail + e_fail;
            $display("    -> Part A (4,096 Diverse Vectors)    : pass=%0d fail=%0d", d_pass, d_fail);
            $display("    -> Part B (65,536 Exhaustive Vectors): pass=%0d fail=%0d", e_pass, e_fail);
            end_tc("TC_26", "tc_26_diverse_exhaustive_scoreboard");
        end
    endtask

    initial begin
        vector_dir = "vectors";
        ver_name   = "ver1";
        if ($value$plusargs("VECTOR_DIR=%s", vector_dir)) begin end
        if ($value$plusargs("VER=%s", ver_name)) begin end
        pm_zero_mode = 1'b0;
        if ($value$plusargs("PM_ZERO=%b", pm_zero_mode)) begin end

        $sformat(in_path,      "%0s/input.txt",             vector_dir);
        $sformat(out_path,     "%0s/output.txt",            vector_dir);
        $sformat(div_in_path,  "%0s/diverse_input.txt",     vector_dir);
        $sformat(div_out_path, "%0s/diverse_output.txt",    vector_dir);
        $sformat(exh_in_path,  "%0s/exhaustive_input.txt",  vector_dir);
        $sformat(exh_out_path, "%0s/exhaustive_output.txt", vector_dir);
        $readmemb(in_path,      stim_in);
        $readmemb(out_path,     exp_out);
        $readmemb(div_in_path,  div_stim_in);
        $readmemb(div_out_path, div_exp_out);
        $readmemb(exh_in_path,  exh_stim_in);
        $readmemb(exh_out_path, exh_exp_out);

        clk            = 1'b0;
        rstn           = 1'b1;
        viterbi_enable = 1'b0;
        input_data     = 16'd0;
        total_checks   = 0;
        total_pass     = 0;
        total_fail     = 0;
        tc_count       = 0;

        $display("==========================================================================");
        $display(" VITERBI TOP UNIFIED VERIFICATION | VERSION=%0s | VECTORS=%0s", ver_name, vector_dir);
        $display("==========================================================================");

        tc_01_poweron_default_fsm();
        tc_02_async_reset_pipe_run();
        tc_03_async_reset_pipe_drain();
        tc_04_async_reset_output();
        tc_05_dataset_1025_vectors();
        tc_06_boundary_all_zeros();
        tc_07_boundary_all_ones();
        tc_08_exhaustive_256_msgs();
        tc_09_alternating_patterns();
        tc_10_acs_tiebreak_all_states();
        tc_11_psu_tiebreak_min_pm();
        tc_12_enable_held_2cyc();
        tc_13_enable_held_5cyc();
        tc_14_enable_held_9cyc();
        tc_15_spurious_enable_pulses();
        tc_16_output_done_pulse_width();
        tc_17_b2b_16frames_zero_dead();
        tc_18_b2b_mixed_payloads();
        tc_19_b2b_idle_resumption();
        tc_20_single_bit_err_pos0_7();
        tc_21_single_bit_err_pos8_15();
        tc_22_double_bit_err_separated();
        tc_23_burst_err_golden_match();
        tc_24_bmu_all_symbol_transitions();
        tc_25_random_stress_golden();
        tc_26_diverse_exhaustive_scoreboard();

        @(posedge clk);
        #1;

        $display("==========================================================================");
        $display(" VERIFICATION SUMMARY (%0s):", ver_name);
        $display("   Testcases Executed   : %0d / 26", tc_count);
        $display("   Total Checks         : %0d", total_checks);
        $display("   Passed               : %0d", total_pass);
        $display("   Failed               : %0d", total_fail);
        $display("==========================================================================");
        if (total_fail == 0 && tc_count == 26)
            $display(" >>> VERIFICATION PASS (%0s: ALL %0d CHECKS PASSED) <<<",
                     ver_name, total_checks);
        else
            $display(" >>> VERIFICATION FAIL (%0s: tb_fail=%0d) <<<",
                     ver_name, total_fail);

        #(CLK_PERIOD * 2);
        $finish;
    end

endmodule
