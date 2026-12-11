# Viterbi ver1–ver5

Gói độc lập để nhóm chạy mô phỏng RTL ngay trên máy cá nhân. Mỗi version có một thư mục RTL riêng và dùng cùng testbench 26 testcase. Chọn một version mỗi lần compile vì các version dùng chung tên top module viterbi_top.

| Version | RTL | Chế độ khởi tạo PM | Điểm khác biệt |
|---|---|---|---|
| ver1 | ver1/rtl | Phạt trạng thái khởi đầu | RTL gốc |
| ver2 | ver2/rtl | Phạt trạng thái khởi đầu | Thu gọn path metric và thay đổi ACS butterfly, survivor memory |
| ver3 | ver3/rtl | [0, 0, 0, 0] | Path metric 3 bit |
| ver4 | ver4/rtl | [0, 0, 0, 0] | RTL giống ver3; khác biệt lịch sử nằm ở cấu hình synthesis và clock gating |
| ver5 | ver5/rtl | [0, 0, 0, 0] | FSM Gray, cô lập comparator đầu ra và bỏ reset ở một số thanh ghi datapath |

tb/ chứa testbench chung. vectors/ dùng cho ver1–ver2; vectors/pm0/ dùng cho ver3–ver5. Các lệnh mô phỏng bên dưới đặt VECTOR_DIR, PM_ZERO và VER. Bao gồm bộ dataset, bộ diverse và đầy đủ 65.536 codeword 16 bit mà testbench đọc trực tiếp.

## 1. Chuẩn bị

Clone repo rồi mở terminal tại thư mục viterbi-ver1-ver5. Repo gồm RTL, testbench, vector và cấu hình. Flow Cadence dùng thư viện SKY130 SCL 9T do người chạy chuẩn bị ở ngoài repo. Máy chạy cần cài simulator hoặc bộ Cadence đã được cấp license. QuestaSim có thể chạy trên Windows; flow Cadence bên dưới dùng Bash trên Linux.

## 2. QuestaSim trên Windows — RTL ver1 đến ver5

Mở PowerShell với vlib, vlog và vsim trên PATH. Đổi $ver để chọn phiên bản; script lệnh tự chọn vector theo chế độ PM.

    Get-Command vlib, vlog, vsim
    $repo = (Get-Location).Path
    $ver = 'ver5'
    $pm = [int]($ver -in @('ver3','ver4','ver5'))
    $vectors = if ($pm) { '../../../vectors/pm0' } else { '../../../vectors' }
    $rtl = @(Get-ChildItem -LiteralPath "$repo\$ver\rtl" -Filter '*.v' | ForEach-Object FullName)
    $run = Join-Path $repo ("runs\{0}\questa-{1}" -f $ver, (Get-Date -Format 'yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $run | Out-Null
    Push-Location $run
    try {
        vlib work
        if ($LASTEXITCODE) { throw 'vlib failed' }
        vlog -work work -sv -timescale 1ns/1ps @rtl "$repo\tb\tb_viterbi_top.v"
        if ($LASTEXITCODE) { throw 'vlog failed' }
        vsim -c -onfinish stop -l testbench.log work.tb_viterbi_top "+VECTOR_DIR=$vectors" "+PM_ZERO=$pm" "+VER=$ver" -do 'onerror {quit -code 1}; run -all; quit -f'
        if ($LASTEXITCODE) { throw 'vsim failed' }
        Select-String -Path testbench.log -Pattern 'Testcases Executed|Total Checks|Passed\s*:|Failed\s*:'
    } finally { Pop-Location }

Log nằm ở $run\testbench.log. Kết quả chuẩn với testbench chung là **26/26 testcase, 71.391/71.391 checks, 0 lỗi**. Để chạy GUI tương tác, mở thư mục lượt chạy và nạp thiết kế với lệnh dưới đây. Sau đó nhập add wave -r /tb_viterbi_top/u_dut/* và run -all trong Transcript.

    Push-Location $run
    vsim -voptargs=+acc work.tb_viterbi_top "+VECTOR_DIR=$vectors" "+PM_ZERO=$pm" "+VER=$ver"
    Pop-Location

## 3. Xcelium trên Linux — RTL ver1 đến ver5

Từ thư mục viterbi-ver1-ver5, đổi ver nếu cần, rồi chạy:

    repo="$PWD"
    ver=ver5
    case "$ver" in ver1|ver2) pm=0; vectors=../../../vectors ;; *) pm=1; vectors=../../../vectors/pm0 ;; esac
    mkdir -p "$repo/runs/$ver"
    sim="$(mktemp -d "$repo/runs/$ver/xcelium.XXXXXXXX")"
    (
      cd "$sim" &&
      xrun -64bit -sv -timescale 1ns/1ps -top tb_viterbi_top -logfile testbench.log \
        "$repo/$ver/rtl/"*.v "$repo/tb/tb_viterbi_top.v" \
        "+VECTOR_DIR=$vectors" "+PM_ZERO=$pm" "+VER=$ver"
    )
    grep -E 'Testcases Executed|Total Checks|Passed +:|Failed +:' "$sim/testbench.log"

## 4. Flow Cadence ver5 — chạy trực tiếp từng công cụ

Mở Bash tại thư mục viterbi-ver1-ver5, nạp PATH và license của bộ Cadence trên máy. Giữ nguyên terminal khi chuyển sang bước tiếp theo. Mỗi bước lưu đầu ra xuống đĩa nên có thể dừng để xem báo cáo trước khi chạy tiếp.

### 4.1. Thiết lập PDK và thông số spread

    command -v xrun imc genus innovus simvision
    repo="$PWD"
    cad="$repo/ver5/cadence"
    export FLOW_PDK_ROOT="$HOME/PDK130nm"
    test -r "$FLOW_PDK_ROOT/verilog/sky130_scl_9T.v"
    mkdir -p "$repo/runs"
    export FLOW_RUN_DIR="$(mktemp -d "$repo/runs/ver5-cadence.XXXXXXXX")"
    export FLOW_RTL_DIR="$repo/ver5/rtl"
    export FLOW_DESIGN=viterbi_top FLOW_TB_TOP=tb_viterbi_top FLOW_CLOCK_PORT=clk
    export FLOW_CLOCK_PERIOD=4.98 FLOW_CLOCK_UNCERTAINTY=0.10 FLOW_CPUS=4 FLOW_UTILIZATION=0.85
    export FLOW_IO_DELAY_MIN=0.2 FLOW_IO_DELAY_MAX=1.0 FLOW_OUTPUT_LOAD=0.005
    export FLOW_ENABLE_CG=1 FLOW_CG_MIN_FLOPS=2 FLOW_CG_MAX_FLOPS=32 FLOW_CG_EXCLUDE_INSTS=u_controller
    export FLOW_GENUS_POWER_EFFORT=high FLOW_GENUS_LEAK_TO_DYN=0.0 FLOW_GENUS_VCD=RTL
    export FLOW_INNOVUS_POWER_EFFORT=high FLOW_INNOVUS_LEAK_TO_DYN=0.0
    export FLOW_CTS_TARGET_SKEW=0.20 FLOW_CTS_MAX_TRAN=0.30 FLOW_CTS_USEFUL_SKEW=false
    export FLOW_CTS_BUFFERS='CLKBUFX2 CLKBUFX4' FLOW_CTS_INVERTERS='CLKINVX1 CLKINVX2 CLKINVX4'
    export FLOW_DONT_USE_EXTRA='DFFRX4 DFFSX4 DFFX4 DFFSRX4 BUFX4 BUFX8 BUFX16 INVX4 INVX8 INVX16 CLKBUFX8 CLKINVX8'
    mkdir -p "$FLOW_RUN_DIR"/{logs,work/{genus,innovus,imc,gui}}
    printf 'RUN_DIRECTORY=%s\n' "$FLOW_RUN_DIR"

FLOW_PDK_ROOT trỏ tới thư mục có lib/, lef/, pgv/, gds/ và verilog/. Thay đường dẫn trên theo nơi bạn lưu thư viện riêng.

### 4.2. Xcelium RTL và IMC — slide 11

    sim="$FLOW_RUN_DIR/simulation/rtl"
    mkdir -p "$sim"
    (
      cd "$sim" &&
      xrun -64bit -sv -timescale 1ns/1ps -access +rwc -top tb_viterbi_top -logfile xrun.log \
        -coverage all -covdut viterbi_top -covfile "$cad/tcl/coverage.ccf" \
        -covworkdir "$FLOW_RUN_DIR/coverage" -covtest rtl_spec \
        "$FLOW_RTL_DIR/"*.v "$cad/tb/tb_viterbi_top.v" "$cad/tb/viterbi_reference_model.v" \
        "+INPUT_FILE=$cad/data/input.txt" "+OUTPUT_FILE=$cad/data/output.txt" \
        "+CLOCK_PERIOD=$FLOW_CLOCK_PERIOD" "+VCD_FILE=$sim/wave.vcd"
    ) &&
    (cd "$FLOW_RUN_DIR/work/imc" && imc -exec "$cad/tcl/coverage_report.tcl")
    less "$sim/xrun.log" "$FLOW_RUN_DIR/reports/coverage/summary.rpt"

Mở waveform trong phiên đồ họa bằng simvision "$FLOW_RUN_DIR/simulation/rtl/wave.vcd". Genus đọc VCD này khi tối ưu.

### 4.3. Synthesis bằng Genus — slide 03–10

    (
      cd "$FLOW_RUN_DIR/work/genus" &&
      genus -batch -no_gui -abort_on_error -log "$FLOW_RUN_DIR/logs/genus_tool" \
        -files "$cad/tcl/genus_script.tcl"
    )
    less "$FLOW_RUN_DIR/genus/reports/viterbi_top_rpqor.rpt" \
         "$FLOW_RUN_DIR/genus/reports/viterbi_top_rptiming.rpt"

Để mở GUI, chạy (cd "$FLOW_RUN_DIR/work/gui" && genus -log genus_gui) từ Bash, rồi nhập hai dòng sau ở **Genus Tcl prompt**:

    read_db [file join $::env(FLOW_RUN_DIR) genus outputs viterbi_top.db]
    gui_show

Gõ exit để về Bash. Netlist và SDF đã lưu trong genus/outputs/.

### 4.4. Xcelium sau synthesis — slide 11

    netlist="$FLOW_RUN_DIR/genus/outputs/viterbi_top_syn.v"
    sdf="$FLOW_RUN_DIR/genus/outputs/delays.sdf"
    for corner in MINIMUM MAXIMUM; do
      suffix=min; if [ "$corner" = MAXIMUM ]; then suffix=max; fi
      sim="$FLOW_RUN_DIR/simulation/syn_$suffix"
      mkdir -p "$sim"
      (
        cd "$sim" &&
        xrun -64bit -sv -timescale 1ns/1ps -access +rwc -top tb_viterbi_top -logfile xrun.log \
          -define GATE_SIM -define "FLOW_SDF_FILE=\"$sdf\"" \
          -define "FLOW_SDF_LOG=\"$sim/sdf.log\"" -define "FLOW_SDF_CORNER=\"$corner\"" -sdf_verbose \
          "$FLOW_PDK_ROOT/verilog/sky130_scl_9T.v" "$netlist" \
          "$cad/tb/tb_viterbi_top.v" "$cad/tb/viterbi_reference_model.v" \
          "+INPUT_FILE=$cad/data/input.txt" "+OUTPUT_FILE=$cad/data/output.txt" \
          "+CLOCK_PERIOD=$FLOW_CLOCK_PERIOD" "+VCD_FILE=$sim/wave.vcd"
      ) || break
    done
    grep -E 'Total Checks|Passed +:|Failed +:' "$FLOW_RUN_DIR/simulation/"syn_*/xrun.log

Innovus đọc VCD syn_max. Mở bằng simvision "$FLOW_RUN_DIR/simulation/syn_max/wave.vcd" nếu cần. SDF synthesis dùng mô hình TT.

### 4.5. Physical design bằng Innovus — slide 12–23

    (
      cd "$FLOW_RUN_DIR/work/innovus" &&
      innovus -stylus -batch -no_gui -abort_on_error -log "$FLOW_RUN_DIR/logs/innovus_tool" \
        -files "$cad/tcl/innovus_script.tcl"
    )
    less "$FLOW_RUN_DIR/innovus/reports/postroute_setup.rpt" \
         "$FLOW_RUN_DIR/innovus/reports/postroute_hold.rpt" \
         "$FLOW_RUN_DIR/innovus/reports/drc.rpt" \
         "$FLOW_RUN_DIR/innovus/reports/connectivity.rpt" \
         "$FLOW_RUN_DIR/innovus/reports/power.rpt"

Mở layout sau routing từ Bash trong phiên đồ họa:

    (
      cd "$FLOW_RUN_DIR/work/gui" &&
      innovus -stylus -db "$FLOW_RUN_DIR/innovus/checkpoints/routed" -log innovus_gui
    )

Gõ exit trong Tcl console Innovus khi xem xong. DEF, GDSII, netlist, SPEF và SDF nằm trong innovus/outputs/.

### 4.6. Xcelium sau routing — slide 11, 25

    netlist="$FLOW_RUN_DIR/innovus/outputs/viterbi_top_syn_layout.v"
    sdf="$FLOW_RUN_DIR/innovus/outputs/viterbi_top_syn_layout.sdf"
    for corner in MINIMUM MAXIMUM; do
      suffix=min; if [ "$corner" = MAXIMUM ]; then suffix=max; fi
      sim="$FLOW_RUN_DIR/simulation/route_$suffix"
      mkdir -p "$sim"
      (
        cd "$sim" &&
        xrun -64bit -sv -timescale 1ns/1ps -access +rwc -top tb_viterbi_top -logfile xrun.log \
          -define GATE_SIM -define "FLOW_SDF_FILE=\"$sdf\"" \
          -define "FLOW_SDF_LOG=\"$sim/sdf.log\"" -define "FLOW_SDF_CORNER=\"$corner\"" -sdf_verbose \
          "$FLOW_PDK_ROOT/verilog/sky130_scl_9T.v" "$netlist" \
          "$cad/tb/tb_viterbi_top.v" "$cad/tb/viterbi_reference_model.v" \
          "+INPUT_FILE=$cad/data/input.txt" "+OUTPUT_FILE=$cad/data/output.txt" \
          "+CLOCK_PERIOD=$FLOW_CLOCK_PERIOD" "+VCD_FILE=$sim/wave.vcd"
      ) || break
    done
    grep -E 'Total Checks|Passed +:|Failed +:' "$FLOW_RUN_DIR/simulation/"route_*/xrun.log

Testbench Cadence chạy **1.374 checks mỗi lượt**. Kiểm tra số Failed bằng 0 và xem log SDF ở mỗi corner. Flow spread tham chiếu chạy ở 200,803 MHz, die 6.817,33 µm² và power post-route 0,734376 mW. Khi đọc báo cáo của lượt mới, đối chiếu setup/hold WNS, bbox của die, DRC, kết nối và activity.

### Đối chiếu thứ tự script với slide Cadence

Các chú thích `Slide …` trong script dùng số mục của file **Slide-Cadence-Commands-Chi-Tiet(3) (1).html**. Đọc mục 4 để thấy thứ tự gọi tool. Mở các Tcl và SDC bên dưới để theo dõi tới từng nhóm lệnh.

| Thứ tự chạy | Slide | Script và lệnh chính | Đầu ra hoặc bàn giao |
|---|---|---|---|
| 1. Khởi tạo | 02, 02B–02C | Thiết lập biến môi trường ở mục 4.1; set_env.tcl đọc cấu hình stage | Cấu hình tool, RTL, Liberty/LEF/QRC và đường dẫn đầu ra |
| 2. RTL và coverage | 11, 11B | xcelium_script.tcl ở stage rtl và coverage_report.tcl qua IMC. Xcelium chạy testbench bằng xrun | simulation/rtl/wave.vcd cho Genus và reports/coverage/ |
| 3. Đọc và ràng buộc thiết kế | 03–06 | genus_script.tcl đọc Liberty và RTL, chạy elaborate và check_design. viterbi_top.sdc đặt clock, uncertainty, I/O delay, driving cell và tải đầu ra | Design đã elaborate và timing_intent.rpt |
| 4. Synthesis | 07–10 | genus_script.tcl chạy syn_generic → syn_map → đọc activity RTL → syn_opt. Xuất báo cáo, database, netlist, SDC và SDF | genus/reports/ và genus/outputs/ |
| 5. Mô phỏng netlist Genus | 11 | xcelium_script.tcl ở syn_min và syn_max, nạp cell model và SDF TT | simulation/syn_max/wave.vcd cho Innovus |
| 6. Nạp thiết kế vật lý | 12 | innovus_script.tcl và mmmc.tcl. read_mmmc → read_physical → read_netlist → init_design | Thiết kế vật lý với setup SS và hold FF |
| 7. Floorplan, pin và nguồn | 13–16B | create_floorplan, connect_global_net, pin_assignment.tcl với edit_pin, add_rings, add_stripes và route_special | Die/core, pin trên met3 và mạng VDD/VSS |
| 8. Placement và CTS | 17–18B | place_opt_design, time_design -pre_cts, create_clock_tree_spec, ccopt_design, opt_design và time_design sau CTS | Các báo cáo pre-CTS, post-CTS setup và hold |
| 9. Routing và kiểm tra | 19–21 | route_design -global_detail, opt_design -post_route cho setup/hold, add_fillers, check_drc và check_connectivity | Timing post-route, drc.rpt và connectivity.rpt |
| 10. Power, RC và xuất layout | 22–23 | Đọc lại VCD, report_power, extract_rc trong khối export, write_parasitics, write_db, write_stream và write_sdf | Power/activity, SPEF, DEF, netlist, GDSII, SDF và checkpoint routed |
| 11. Mô phỏng layout và tổng hợp | 11, 25 | Xcelium chạy MIN/MAX với SDF sau routing. Đọc báo cáo Innovus và kết quả testbench | Log Xcelium và log SDF sau routing |

**Thiết lập của spread.** Genus dùng Liberty TT, chu kỳ 4,98 ns và độ bất định 0,10 ns. Clock gating dùng latch và logic rời, theo cấu hình loại ICGX1. Innovus dùng pin met3 và power tính từ VCD của syn_max trên thiết kế sau routing. Setup dùng Liberty SS, hold dùng FF. Báo cáo power tham chiếu dùng view setup SS. Khi đối chiếu ví dụ trong slide, xem thông số thực tại profile.json, design.env, SDC, MMMC và Tcl thay đổi tương ứng.

**Các nhánh minh họa trong slide.** Slide 10–10C có DFT, Modus ATPG và Conformal LEC. Slide 22B có Tempus STA và Pegasus LVS. Slide 24 có macro LEF abstract và ETM. Đây là các luồng riêng. Trong gói này, write_lef_library xuất thư viện cell LEF, và kiểm tra cuối dựa trên timing/DRC/kết nối trong Innovus cùng testbench Xcelium. Các ảnh, log ví dụ và phiên hỏi đáp trong slide 25–26 là tài liệu tra cứu.
