# Cài đặt và kiểm thử đăng ký học phần

Dùng PostgreSQL 18 và psql. Tài khoản cài đặt cần quyền tạo CSDL và superuser để tạo event trigger. Tệp 07 có lệnh riêng của psql. Chạy các lệnh shell sau từ thư mục gốc dự án. Dùng máy chủ thực hành riêng vì trigger tác động đến toàn CSDL hiện tại.

## Dựng từ đầu

```sh
createdb course_registration &&
psql -X -v ON_ERROR_STOP=1 -d course_registration \
  -c "SET TIME ZONE 'Asia/Ho_Chi_Minh'" \
  -f src/01_schema.sql \
  -f src/02_data.sql \
  -f src/03_queries_views.sql \
  -f src/04_procedures.sql \
  -f src/05_functions.sql \
  -f src/06_triggers.sql \
  -f src/07_tests.sql
```

Nếu tên đã tồn tại, chọn một CSDL trống khác khi dựng lại. Không chạy 01–06 lần hai trên CSDL đã có bảng. Tệp 02 nạp mẫu trước khi cài các quy tắc ghi dữ liệu ở tệp 06.

| Tệp | Nội dung cần kiểm tra |
| --- | --- |
| [01](01_schema.sql) và [02](02_data.sql) | 7 bảng, 200 lượt đăng ký chưa hủy, 10 người trong từng lớp A |
| [03](03_queries_views.sql) | Q1–Q6 lần lượt trả 5, 19, 1, 9, 38 và 50 dòng với mẫu gốc |
| [04](04_procedures.sql) | Ba lệnh CALL, lấy mã đăng ký qua INOUT |
| [05](05_functions.sql) | Tổng tín chỉ, số chỗ trống, thống kê học phần. HP03 có 5 chỗ còn mở ở HP03-A; HP03-B đóng và không cộng 15 chỗ vật lý của lớp đó |
| [06](06_triggers.sql) | Kiểm tra thêm, sửa, xóa dòng và kiểm soát DDL |
| [07](07_tests.sql) | 58 thông báo PASS. Sai kỳ vọng sẽ dừng với lỗi |

## Chạy lại và demo

```sh
psql -X -v ON_ERROR_STOP=1 -d course_registration -f src/07_tests.sql
psql -X -v ON_ERROR_STOP=1 -d course_registration -f demo/Demo.sql
```

Chạy trên dữ liệu ban đầu, không có người khác thao tác đồng thời. Tệp 07 hoàn tác phần nghiệp vụ rồi ghi nhật ký DDL trong giao dịch riêng. Mỗi lần chạy tăng thêm log, lọc bằng mã giao dịch khi đối chiếu. Tệp demo hoàn tác cả thay đổi lịch bảo trì và log mới. Mã tự sinh có thể nhảy số sau khi hoàn tác.

## Sao lưu và phục hồi

```sh
pg_dump -Fc -d course_registration -f course_registration.backup &&
createdb course_registration_restore &&
pg_restore --exit-on-error --no-owner -d course_registration_restore course_registration.backup &&
psql -X -v ON_ERROR_STOP=1 -d course_registration_restore -f src/07_tests.sql
```

Tệp `backup/course_registration.backup` được tạo từ CSDL đăng ký học phần trên PostgreSQL 18.6. Phục hồi tệp vào CSDL trống, không nạp lại 01–06, rồi chạy 07. Kết quả kiểm tra ghi tại [KetQua_DangKyHocPhan.txt](../backup/KetQua_DangKyHocPhan.txt). Có thể chạy demo khi đổi tên CSDL trong lệnh thành `course_registration_restore`.

## Tra cứu ngay sau khi cài

```sql
SELECT * FROM fn_thong_ke_hoc_phan() WHERE ma_hp='HP01';
SELECT fn_tong_tin_chi('SV01'), fn_so_cho_trong('HP01-A');
SELECT thoi_diem, nguoi_thuc_hien, command_tag, pha, doi_tuong
FROM ddl_audit_log ORDER BY ma_nhat_ky DESC LIMIT 15;
```

HP01 có hai lớp và 10 lượt chọn. SV01 có 14 tín chỉ, HP01-A còn một chỗ.

## Giới hạn

- Khóa dòng lớp chỉ bảo đảm không vượt sĩ số ở mức cô lập mặc định `READ COMMITTED`. Không đăng ký trong giao dịch `REPEATABLE READ`.
- R6 chặn việc mất bảng do `DROP TABLE`, `DROP SCHEMA` và `DROP OWNED`. `TRUNCATE`, `DELETE`, `DROP EXTENSION` và `DROP DATABASE` nằm ngoài phạm vi. Superuser vẫn có thể tắt event trigger.

Khi tích hợp thêm code, giữ phần tác giả và đối chiếu lại các ca trong 07 trên dữ liệu sạch.
