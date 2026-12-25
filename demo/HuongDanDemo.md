# Demo DT24 trong 5 phút

Dựng hoặc phục hồi theo [README kỹ thuật](../src/README.md). Dùng CSDL thực hành riêng, psql và cùng tài khoản đã cài đặt. Chạy toàn bộ để tập trước hoặc dán từng khối của [Demo.sql](Demo.sql) theo thứ tự trong cùng phiên psql. Giữ nguyên dòng `\gset` ngay sau CALL.

```sh
psql -X -v ON_ERROR_STOP=1 -d course_registration -f demo/Demo.sql
```

| Mốc | Người | Thao tác và lời giải thích |
| --- | --- | --- |
| 0:00–0:30 | Hậu | HP01 có hai lớp. A còn 1 chỗ, B còn 15. Phân biệt học phần với lớp học phần. |
| 0:30–1:15 | Toàn | SV41 lấy chỗ cuối, SV42 bị từ chối. Chuyển SV41 sang B bằng một UPDATE, giữ nguyên mã đăng ký. |
| 1:15–1:45 | Trang | Đọc dòng trong view. Một học phần có 3 tín chỉ. Khi hủy, tổng tín chỉ về 0 nhưng dòng cũ còn thời điểm hủy. |
| 1:45–3:00 | Uy | Xóa dòng đã hủy để xem OLD. Tạo và sửa bảng thử, mở log DDL. Chỉ ra người thao tác, lệnh và tên bảng. |
| 3:00–4:30 | Tú | Không có khung bảo trì thì xóa bị chặn với P6001. Đọc lại dòng SV41. Mở khung quanh giờ hiện tại rồi chạy lại, kết quả da_xoa bằng true. |
| 4:30–5:00 | Tú và Uy | Một lệnh DROP có thể sinh hai dòng ở hai pha. Chỉ ra tên bảng ở sql_drop. Hoàn tác buổi demo. |

Các lệnh tự chạy liên tục nếu dùng -f. Khi thuyết trình, nên chạy theo khối. Nếu dừng giữa chừng trong phiên tương tác, chạy `ROLLBACK;` trước khi bắt đầu lại. Tệp demo chỉ xóa bảng thử trong schema dt24_demo. Cửa sổ bảo trì và log của phiên demo được hoàn tác cuối buổi. Số thứ tự tự sinh có thể tăng.

**Minh chứng 10 lệnh của đề** nằm trong [07_tests.sql](../src/07_tests.sql), tách khỏi ví dụ ngắn. Sau khi chạy 07, dùng câu sau để xem lần kiểm thử gần nhất.

```sql
SELECT command_tag, pha, doi_tuong, command
FROM ddl_audit_log
WHERE transaction_id = (
    SELECT transaction_id FROM ddl_audit_log
    WHERE command LIKE '/* D01 */%' ORDER BY ma_nhat_ky DESC LIMIT 1
) AND (command LIKE '/* D%' OR pha='sql_drop')
ORDER BY ma_nhat_ky;
```
