# PDK130nm · SKY130 SCL 9T

Thư mục này chứa danh mục và SHA-256 của tám tệp PDK 130 nm mà cấu hình Cadence `spread` sử dụng, cùng script kiểm tra và đóng ZIP từ bản cài tại máy của bạn. Bộ tham chiếu là SKY130 SCL 9T 0.0.3. `SHA256SUMS` liệt kê đúng cấu trúc thư mục và tên tệp.

Đã có PDK130nm.zip? Xem [cách giải nén và đặt FLOW_PDK_ROOT trên máy cá nhân](../README.md#giải-nén-pdk130nmzip-trên-máy-cá-nhân), rồi kiểm tra tám tệp trước khi chạy Cadence.

1. Lấy bộ SCL 9T được cấp cho nhóm qua kênh phân phối của đơn vị quản lý PDK.
2. Đứng tại thư mục gốc `viterbi-ver1-ver5` và kiểm tra bộ cài:

   ```bash
   python3 PDK130nm/package_pdk.py "$HOME/eda/sky130_scl_9T_0.0.3"
   ```

3. Nếu điều khoản của bộ cài cho phép đóng gói và chia sẻ trong nhóm, tạo ZIP trên máy:

   ```bash
   python3 PDK130nm/package_pdk.py "$HOME/eda/sky130_scl_9T_0.0.3" --output "$HOME/PDK130nm.zip"
   unzip "$HOME/PDK130nm.zip" -d "$HOME/eda"
   export FLOW_PDK_ROOT="$HOME/eda/PDK130nm"
   ```

Nếu giữ cấu trúc bộ cài ban đầu, đặt `FLOW_PDK_ROOT` trực tiếp vào thư mục được kiểm tra ở bước 2. Cấu hình này dùng Liberty TT/SS/FF, technology LEF và cell LEF, QRC, cell GDS và mô hình cell Verilog. Sai SHA-256 nghĩa là nội dung khác bộ tham chiếu.

[Bản SKY130 công khai của SkyWater](https://github.com/google/skywater-pdk#license) dùng Apache 2.0 cho các tệp của dự án đó. Flow này dùng các view SCL 9T với tên và checksum đã liệt kê, gồm cả QRC.
