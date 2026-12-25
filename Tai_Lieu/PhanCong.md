# Phân công DT24 · Đăng ký học phần sinh viên

[Quy tắc R1–R6](KeHoach.md) · [Tệp SQL](../src/README.md) · [Kịch bản demo](../demo/HuongDanDemo.md)

Các tên trong chú thích SQL theo người phụ trách. Những thay đổi chuyển đề tài đã được ghép trong working tree và chạy lại bộ SQL. Mỗi thành viên cần tự rà phần được giao, bổ sung xác nhận cá nhân trước khi ký bảng phân công chính thức. Tỷ lệ đóng góp do nhóm thống nhất theo công việc thực tế.

| Người phụ trách | Tệp và đối tượng | Minh chứng cần trình bày |
| --- | --- | --- |
| Lê Trung Hậu | [01](../src/01_schema.sql), [02](../src/02_data.sql), kiểm tra lớp và BEFORE INSERT trong [06](../src/06_triggers.sql) | H01–H07, ERD, kiểm tra lớp đầy và lớp đóng |
| Nguyễn Đức Toàn | [04](../src/04_procedures.sql), BEFORE UPDATE trong 06 | R2, R3, chuyển vào lớp đầy phải giữ chỗ cũ |
| Nguyễn Ngô Bảo Trang | [03](../src/03_queries_views.sql), [05](../src/05_functions.sql) | T01–T10, chênh lệch giữa view và materialized view |
| Nguyễn Triệu Phúc Uy | AFTER DELETE, ddl_command_end trong 06, tổng hợp [07](../src/07_tests.sql) | U01–U02, U-R5, nhật ký D01–D10, phục hồi |
| Trần Văn Tú | sql_drop trong 06, ghép mã, README và demo | DDL-R6, 6 ca riêng, kiểm tra phục hồi và mã nguồn |

## Commit nhỏ theo nhánh cá nhân

Mỗi người làm phần của mình trên nhánh đã ghi trong README, chạy lệnh kiểm tra tương ứng, rồi tự commit và push. Các gợi ý bên dưới chia việc trong working tree hiện tại thành một commit dễ xem. Nếu tệp đã được nhóm trưởng cập nhật sẵn, hãy xác nhận diff đúng phần mình phụ trách rồi mới commit. Không commit trực tiếp lên `main`.

| Thành viên | Phần commit | Tệp gợi ý | Lệnh kiểm tra |
| --- | --- | --- | --- |
| Lê Trung Hậu | Rà lược đồ, dữ liệu 50 sinh viên/20 học phần/40 lớp/200 đăng ký và ca H01–H07 | `src/01_schema.sql`, `src/02_data.sql`, phần Hậu trong `src/06_triggers.sql`, `Tai_Lieu/BanGiao_Hau.md` | Chạy 01–02, rồi 07 trên CSDL trống |
| Nguyễn Đức Toàn | Rà ba thủ tục, rollback danh sách hủy và ca chuyển lớp | `src/04_procedures.sql`, phần BEFORE UPDATE trong `src/06_triggers.sql`, các ca R2/R3 trong `src/07_tests.sql` | Chạy 01–07; kiểm tra R3-03 và R3-08 |
| Nguyễn Ngô Bảo Trang | Rà sáu truy vấn, hai view, ba hàm và số liệu mô tả | `src/03_queries_views.sql`, `src/05_functions.sql`, `Tai_Lieu/HuongDan_Trang.md` | Chạy 01–05 và 07; đối chiếu Q1–Q6, T01–T10 |
| Nguyễn Triệu Phúc Uy | Rà AFTER DELETE, nhật ký DDL, D01–D10 và bản backup | phần Uy trong `src/06_triggers.sql`, phần U/R5 trong `src/07_tests.sql`, `backup/KetQua_DangKyHocPhan.txt` | Chạy 01–07; xác nhận U01–U02, U-R5 và 10 lệnh DDL |
| Trần Văn Tú | Rà chặn DROP, lab R6, hướng dẫn chạy và demo | khối R6 trong `src/06_triggers.sql`, `lab/tu/`, `src/README.md`, `README.md`, `demo/` | Chạy `lab/tu/run.sh`, 01–07 và `demo/Demo.sql` |

Commit message có thể dùng `Hậu: rà soát lược đồ và dữ liệu đăng ký`, `Toàn: hoàn thiện kiểm thử chuyển lớp`, `Trang: đối chiếu truy vấn và thống kê`, `Uy: xác nhận nhật ký DDL`, `Tú: hoàn thiện demo R6`. Mỗi người thay phần/tệp cho đúng nội dung thực tế, xem `git diff --cached`, rồi push lên nhánh riêng và mở Pull Request vào `main`.

## Việc từng người cần hiểu

### Hậu · R1 và R2

- Vẽ lại quan hệ bằng [hướng dẫn lược đồ](BanGiao_Hau.md). Chỉ ra vì sao cùng HP01 vẫn có hai lớp và một sinh viên chỉ có một đăng ký hiệu lực.
- Dùng SV41 cho ca hợp lệ, SV50 cho người bị khóa. Phân biệt HP02-A đã đầy với HP03-B đang đóng.
- Phụ trách mục 2, 3 và phần kiểm tra đăng ký của mục 4.

### Toàn · R2 và R3

- `sp_dang_ky` nhận mã sinh viên, lớp và ghi chú tùy chọn. Trả mã qua INOUT. Giải thích SQLSTATE 23505 khi một người chọn hai lớp cùng môn.
- `sp_chuyen_lop` khóa đăng ký, cập nhật lớp. Hàm trigger `fn_bao_ve_dang_ky` so sánh OLD/NEW và gọi kiểm tra lớp đích. Nếu thất bại, không mất chỗ cũ.
- `sp_huy_dang_ky` dùng FOREACH qua mảng mã. Thử một mã đúng kèm một mã sai để thấy cả lượt hủy được hoàn tác.
- Phụ trách thủ tục và trigger UPDATE ở mục 4. Khi demo, lấy mã thật từ CALL bằng lệnh psql `\\gset`.

### Trang · Hàm và truy vấn

- Đối chiếu 14 tín chỉ của SV01 và 0 của SV41 trước demo. Phân biệt còn ghế với được phép đăng ký.
- Giải thích cách tính số chỗ còn mở, không cộng chỗ lớp đóng. Thử REFRESH và so sánh 200 với 201.
- Phụ trách truy vấn, khung nhìn và hàm ở mục 4. Xem [hướng dẫn chi tiết](HuongDan_Trang.md).

### Uy · R4 và R5

- Xóa thử dòng đang hiệu lực rồi dòng đã hủy, đối chiếu OLD và bản chụp JSONB. Giải thích vì sao hủy qua thủ tục không tạo log DELETE.
- Đối chiếu mỗi D01–D10 với loại lệnh, pha và đối tượng khi có. Lưu kết quả DDL sai và ROLLBACK. Chạy thử phục hồi cùng Tú.
- Viết phần tương ứng trong mục 4 và cùng Tú hoàn thiện mục 5.

### Tú · R6 và tích hợp

- Chạy [lab riêng](../lab/tu/README.md), giải thích khoảng thời gian nửa mở và lỗi P6001. Kiểm tra cùng bảng, cùng tài khoản ở hai thời điểm.
- Ghép bộ 01–07. Duyệt phần dùng chung của tệp 06 và 07. Kiểm tra tài liệu, backup và [demo](../demo/Demo.sql).
- Xác nhận 41 ca PASS trên CSDL dựng mới và chạy lại 07 sau khi phục hồi backup.
- Phụ trách mục 1, phần R6 trong mục 4, mục 5 cùng Uy, mục 6 và 7.

## Bàn giao

Mỗi người gửi mã ca, câu SQL, kỳ vọng, kết quả thật và giải thích lỗi. Ghi nhật ký nhóm hằng tuần. Khi làm việc qua GitHub, dùng [nhánh cá nhân](../README.md#làm-việc-chung-trên-github) và tránh ghi đè tệp chung. Bản đang chuyển đổi được thực hiện trực tiếp ở máy local theo yêu cầu của nhóm trưởng.
