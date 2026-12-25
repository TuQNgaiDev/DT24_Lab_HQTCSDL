# Tú · Kiểm thử chặn xóa bảng ngoài giờ bảo trì

Từ thư mục gốc dự án, chạy trên macOS hoặc Linux bằng tài khoản thường có bộ công cụ PostgreSQL 18 đầy đủ trong PATH.

```sh
./lab/tu/run.sh
```

[run.sh](run.sh) tạo máy chủ tạm chỉ nhận kết nối qua socket trong thư mục riêng, tạo CSDL `drop_table_lab` rồi tự dừng và xóa cụm tạm khi chạy xong. Không cần mật khẩu dịch vụ hiện có. Không chạy riêng các tệp SQL thử trên CSDL đang sử dụng.

1. [setup.sql](setup.sql) nạp [lược đồ chung](../../src/01_schema.sql) và bảng có hai dòng Hệ quản trị CSDL, Mạng máy tính.
2. Script trích đúng khối `BEGIN TU R6` đến `END TU R6` trong [06_triggers.sql](../../src/06_triggers.sql). Giữ hai dòng đánh dấu này khi ghép bài.
3. [tests.sql](tests.sql) chạy 6 ca. Lỗi ngoài dự kiến làm script dừng với mã thoát khác 0.

## Minh chứng ngày 25/12/2026

[Xem đầu ra PostgreSQL 18.6](ket-qua.txt). Các ca dùng cùng tài khoản sở hữu bảng. Khi kiểm tra lỗi, chỉ chấp nhận SQLSTATE `P6001` do trigger phát ra.

| Ca | Thao tác | Kết quả thực tế |
| --- | --- | --- |
| TU01 | Xóa khi lịch trống | P6001, hai dòng còn nguyên |
| TU02 | Xóa trước giờ mở | P6001, hai dòng còn nguyên |
| TU03 | Xóa khi lịch đã hết | P6001, hai dòng còn nguyên |
| TU04 | Gọi hàm kiểm tra với hai mốc cố định của khoảng 22–23 giờ | 22 giờ đúng, 23 giờ sai. Chỉ thử hàm tại biên |
| TU05 | Xóa trong giờ, xác nhận bảng mất rồi ROLLBACK | Bảng và hai dòng trở lại, nhật ký xóa cũng được hoàn tác |
| TU06 | Xóa trong giờ và để lệnh hoàn tất | Không còn bảng thử, một dòng nhật ký sql_drop |

## Giải thích khi báo cáo

Tú lấy giờ thực tế một lần khi trigger chạy. Hàm phụ `r6_trong_gio_bao_tri` kiểm tra xem có lịch nào đã bắt đầu nhưng chưa kết thúc. Khi lịch trống hoặc không khớp, trigger báo lỗi làm PostgreSQL hoàn tác lệnh xóa. Trong giờ, trigger ghi tên từng bảng gốc vào `ddl_audit_log` ở pha `sql_drop`. Nhật ký và lệnh xóa cùng thuộc một giao dịch.

## Tích hợp với Uy

[07_tests.sql](../../src/07_tests.sql) bắt đúng mã lỗi `P6001`. D01–D10 kiểm tra nhật ký `ddl_command_end` của Uy. Hai lệnh D09 và D10 xóa tổng cộng bốn bảng nên có thêm bốn dòng `sql_drop` của Tú. Hàm kiểm tra lịch thuộc R6, không tính vào ba hàm nghiệp vụ của Trang.
