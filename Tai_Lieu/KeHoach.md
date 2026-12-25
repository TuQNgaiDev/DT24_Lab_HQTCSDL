# DT24 · Kế hoạch quản lý đăng ký học phần

[Đề bài](HQTCSDL.pdf#page=10) · [Yêu cầu](YeuCau.md) · [Phân công](PhanCong.md) · [Hướng dẫn SQL](../src/README.md)

## 1. Vấn đề cần giải quyết

Trong một đợt đăng ký, sinh viên chọn lớp của từng học phần. Phòng đào tạo cần biết sĩ số và tổng tín chỉ. Quản trị viên còn phải biết ai vừa sửa cấu trúc, đối tượng nào bị ảnh hưởng và liệu có được phép xóa bảng lúc đó hay không.

**Môn và lớp khác nhau thế nào?** HP01 là môn Hệ quản trị cơ sở dữ liệu, trị giá 3 tín chỉ. HP01-A và HP01-B là hai lớp của cùng môn. Chuyển từ A sang B thay đổi sĩ số từng lớp, tổng tín chỉ của sinh viên vẫn là 3.

## 2. Một ví dụ cho cả nhóm

| Bước | Thao tác | Quan sát |
| --- | --- | --- |
| 1 | Xem SV41 và HP01-A | 0 tín chỉ, 10/11 chỗ đã có người |
| 2 | SV41 chọn HP01-A | Nhận mã đăng ký, có 3 tín chỉ |
| 3 | SV42 muốn vào A | Bị từ chối vì lớp đầy |
| 4 | SV41 chuyển sang B | A còn lại 1 chỗ, B còn 14 chỗ, giữ nguyên mã đăng ký |
| 5 | SV41 hủy | Có thời điểm hủy, không tính tín chỉ, B còn 15 chỗ |
| 6 | Xóa bản ghi đã hủy để thử R4 | Nhật ký xóa giữ lại toàn bộ dòng cũ |

## 3. Quy tắc và phạm vi

- **R1.** Khi thêm, sinh viên phải hoạt động, lớp đúng môn, đang mở và còn chỗ. Khóa dòng lớp trước khi đếm để hai lượt đăng ký đồng thời ở mức READ COMMITTED không cùng nhận chỗ cuối.
- **R2.** Chỉ một đăng ký còn hiệu lực cho mỗi cặp sinh viên và học phần. Chỉ mục duy nhất có điều kiện cho phép đăng ký lại sau hủy.
- **R3.** Chuyển giữa hai lớp cùng môn bằng một UPDATE. Nếu lớp đích đầy hoặc đóng, giữ nguyên lớp cũ. Hủy một hoặc nhiều mã, nếu một mã sai thì hoàn tác toàn bộ lệnh. Cấm khôi phục dòng đã hủy.
- **R4.** Chỉ xóa vật lý dòng đã hủy. AFTER DELETE lưu OLD, người thao tác và thời điểm. Xóa dòng còn hiệu lực làm phát sinh lỗi và hoàn tác.
- **R5.** Ghi DDL được PostgreSQL hỗ trợ tại ddl_command_end qua pg_event_trigger_ddl_commands(). Nếu thiếu chi tiết, ghi loại lệnh. Một lệnh có thể sinh nhiều dòng log.
- **R6.** Chỉ cho phép xóa bảng bằng DROP TABLE, DROP SCHEMA CASCADE hoặc DROP OWNED khi có khoảng thỏa bắt đầu ≤ thời điểm kiểm tra < kết thúc. Lịch trống đồng nghĩa với chặn. Dùng sql_drop lấy định danh từng bảng bị xóa. Bỏ qua bảng tạm và schema không chứa bảng. Khi bị từ chối, giữ thông báo P6001 và dữ liệu đọc lại vì log cùng giao dịch cũng bị hoàn tác.

Mô hình giới hạn trong một học kỳ, không xét trùng lịch, học phí, môn tiên quyết hoặc giới hạn tín chỉ. Trạng thái mở lớp quyết định quyền đăng ký. Khung bảo trì chỉ áp dụng cho việc xóa bảng. R6 không bao phủ TRUNCATE, DROP EXTENSION, DROP DATABASE hoặc xóa từng dòng.

## 4. So sánh hai loại trigger

| Tiêu chí | Trigger bảng | Event trigger |
| --- | --- | --- |
| Phạm vi | Từng dòng registrations | CSDL đang kết nối |
| Kích hoạt | INSERT, UPDATE, DELETE | Các sự kiện DDL được hỗ trợ |
| Thời điểm | BEFORE kiểm tra, AFTER lưu lịch sử | sql_drop trước ddl_command_end |
| Thông tin | OLD, NEW tùy thao tác | TG_TAG, TG_EVENT và metadata DDL |
| Minh chứng | Xóa một đăng ký đã hủy, xem registration_deletion_log | Thử xóa bảng ngoài và trong giờ, xem ddl_audit_log |

## 5. Nghiệm thu

1. Dựng CSDL trống và chạy 01–07. Kiểm tra 54 ca, gồm thử nghiệp vụ, DDL lỗi, hoàn tác, 4 CREATE, 4 ALTER, 2 DROP và các lần bị chặn.
2. Phục hồi tệp .backup vào CSDL trống khác và chạy lại 07. So sánh dữ liệu và nhật ký.
3. [Demo 5 phút](../demo/HuongDanDemo.md) trên bản thực hành riêng. Mỗi thành viên trình bày và tập giải thích điều kiện mình phụ trách.
4. Tổng hợp hồ sơ theo [checklist](YeuCau.md). Khi chốt, dùng cùng một phiên bản SQL, bản sao lưu và minh chứng.

Tài liệu PostgreSQL 18 cần đọc gồm mục 38.1 về vòng đời event trigger, 9.30 về hàm sự kiện, CREATE EVENT TRIGGER, pg_dump và pg_restore.
