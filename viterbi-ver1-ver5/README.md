# Viterbi ver1–ver5

Gói độc lập để nhóm chạy mô phỏng RTL ngay trên máy cá nhân. Mỗi version có một thư mục RTL riêng và dùng cùng testbench 26 testcase. Chọn một version mỗi lần compile vì các version dùng chung tên top module viterbi_top.

| Version | RTL | Chế độ khởi tạo PM | Điểm khác biệt |
|---|---|---|---|
| ver1 | ver1/rtl | Phạt trạng thái khởi đầu | RTL gốc |
| ver2 | ver2/rtl | Phạt trạng thái khởi đầu | Thu gọn path metric và thay đổi ACS butterfly, survivor memory |
| ver3 | ver3/rtl | [0, 0, 0, 0] | Path metric 3 bit |
| ver4 | ver4/rtl | [0, 0, 0, 0] | RTL giống ver3; khác biệt lịch sử nằm ở cấu hình synthesis và clock gating |
| ver5 | ver5/rtl | [0, 0, 0, 0] | FSM Gray, cô lập comparator đầu ra và bỏ reset ở một số thanh ghi datapath |

tb/ chứa testbench chung. vectors/ dùng cho ver1–ver2; vectors/pm0/ dùng cho ver3–ver5. Script run.py tự đặt VECTOR_DIR, PM_ZERO và VER. Bao gồm bộ dataset, bộ diverse và đầy đủ 65.536 codeword 16 bit mà testbench đọc trực tiếp.

## 1. Chuẩn bị trên Windows

1. Giải nén ZIP vào thư mục bạn có quyền ghi. Mở PowerShell tại thư mục chứa run.py.
2. Cài Python 3.10 trở lên. Kiểm tra bằng python --version. Nếu máy dùng Python launcher, thay python bằng py -3 trong các lệnh bên dưới. [Hướng dẫn Python trên Windows](https://docs.python.org/3/using/windows.html)
3. Cài QuestaSim hoặc Questa–Altera FPGA Starter Edition có license hợp lệ. Starter Edition dùng license miễn phí cấp qua Altera Self-Service Licensing Center. Làm theo hướng dẫn của Altera để cài và thiết lập license trên máy mình. [Trang Questa của Altera](https://www.altera.com/developers/software/modelsim) · [Hướng dẫn license](https://www.altera.com/support/licensing)
4. Thêm thư mục chứa vlib.exe, vlog.exe và vsim.exe vào PATH. Ví dụ cho phiên PowerShell hiện tại:

       $env:Path = "C:\EDA\questa_fse\win64;" + $env:Path
       Get-Command vlib, vlog, vsim
       vsim -version

   Thay đường dẫn ví dụ bằng thư mục cài trên máy bạn. Nếu dùng coverage, kiểm tra thêm Get-Command vcover. Mô phỏng RTL này chạy tại máy cá nhân với Python, simulator và license của máy đó.

## 2. Chạy QuestaSim

Trong PowerShell, tại thư mục chứa run.py:

    python .\run.py questa ver1
    python .\run.py questa ver5
    python .\run.py questa all

Trên Linux có QuestaSim và license, dùng python3 run.py questa all. Script in RUN_DIRECTORY và tạo mỗi lượt chạy trong runs/<version>/<run-id>/. Mở testbench.log để xem kết quả từng testcase và lỗi scoreboard. Mỗi version dự kiến hiển thị 26/26 testcase, 71.391/71.391 checks và 0 lỗi.

Để xuất coverage DUT và xem dạng sóng:

    python .\run.py questa ver5 --coverage --wave

Trong RUN_DIRECTORY của lượt đó, coverage.txt chứa báo cáo code coverage và coverage.ucdb là database của Questa. waves.wlf là file dạng sóng. Để mở trong GUI, đứng tại thư mục lượt chạy và dùng:

    vsim -view waves.wlf

Trong cửa sổ GUI, mở Wave và thêm các tín hiệu của tb_viterbi_top/u_dut. Tùy chọn --wave ghi tín hiệu trong cả bộ kiểm thử, nên tệp có thể lớn.

Nếu máy báo thiếu lệnh, kiểm tra PATH và tên lệnh bằng Get-Command. Nếu biên dịch xong nhưng vsim lỗi license, mở testbench.log và kiểm tra lại thiết lập license cục bộ. Nếu scoreboard báo lỗi nạp vector, giữ nguyên cấu trúc thư mục sau khi giải nén và chạy qua run.py để script chọn đúng bộ golden.

## 3. Chạy Xcelium

Trên máy Linux có cài Xcelium và license, nạp môi trường cài đặt của máy rồi chạy:

    xrun -version
    python3 run.py xcelium ver3
    python3 run.py xcelium all

Lượt RTL dùng đúng testbench, vector và bộ đếm của lệnh Questa. Xem testbench.log trong RUN_DIRECTORY.

## 4. Synthesis và layout ver5 bằng Cadence

ver5/cadence/ chứa **cấu hình spread** cho Genus, Innovus, Xcelium và IMC. Đây là phần dùng khi máy Linux cá nhân có cài các công cụ Cadence, license hợp lệ và bộ SKY130 SCL 9T tương thích. Mô phỏng RTL các mục trên chạy riêng. Gói cung cấp flow physical cho ver5.

Thư mục FLOW_PDK_ROOT cần có các tệp sau:

    lib/sky130_tt_1.8_25_nldm.lib
    lib/sky130_ss_1.62_125_nldm.lib
    lib/sky130_ff_1.98_0_nldm.lib
    lef/sky130_scl_9T.tlef
    lef/sky130_scl_9T.lef
    pgv/tech_pgv/techonly.cl/qrcTechFile_RCgen
    gds/sky130_scl_9T.gds
    verilog/sky130_scl_9T.v

Đứng tại thư mục chứa run.py, nạp license và PATH của bản cài Cadence rồi chạy:

    command -v genus innovus xrun imc tclsh python3
    export FLOW_PDK_ROOT=/duong/dan/sky130_scl_9T
    python3 run.py cadence ver5 --stop-after genus
    python3 run.py cadence ver5 --stop-after innovus
    python3 run.py cadence ver5

Ba lệnh tạo ba lượt độc lập. Lượt đến Genus chạy RTL và IMC trước để tạo activity, rồi ghi netlist, SDC và SDF vào genus/outputs/. Lượt đến Innovus chạy thêm SDF simulation sau synthesis để tạo VCD và thực hiện placement, CTS, routing. Lượt đầy đủ chạy thêm mô phỏng sau routing và kiểm tra timing, DRC, kết nối và PPA. Đọc status.json, logs/ và innovus/reports/ trong RUN_DIRECTORY.

Testbench riêng dưới ver5/cadence/tb/ được giữ để tái lập **1.374 checks** và cửa sổ VCD của cấu hình spread; bộ RTL ở mục 2 và mục 3 chạy **71.391 checks**. Tcl dùng RTL trực tiếp từ ver5/rtl/. Power dùng mức hoạt động của testbench Cadence.

Sau lượt Cadence đầy đủ, thay đường dẫn ví dụ bằng RUN_DIRECTORY bạn vừa chạy:

    run="runs/ver5/<run-id>"
    bash demo.sh report "$run"
    bash demo.sh check "$run"
    bash demo.sh layout "$run"

Lệnh layout cần phiên đồ họa Linux có DISPLAY. Đóng cửa sổ Innovus hoặc gõ exit khi demo xong. Báo cáo spread tham chiếu là 200,803 MHz, die 6.817,33 µm² và 0,734376 mW post-route trên bộ công cụ và PDK đã dùng trước đó.
