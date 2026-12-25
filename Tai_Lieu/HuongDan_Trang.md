# Nguyễn Ngô Bảo Trang · Truy vấn và thống kê đăng ký

## Sáu truy vấn trong [03_queries_views.sql](../src/03_queries_views.sql)

| Mã | Câu hỏi | Kỹ thuật | Kết quả mẫu |
| --- | --- | --- | --- |
| Q1 | SV01 chọn những lớp nào? | JOIN | 5 lớp A từ HP01 đến HP05 |
| Q2 | Lớp mở nào chưa có ai chọn? | NOT EXISTS | 19 lớp B, loại HP03-B |
| Q3 | Lớp nào đầy? | GROUP BY, HAVING | HP02-A |
| Q4 | Sinh viên hoạt động nào chưa đăng ký? | EXCEPT | SV41–SV49 |
| Q5 | Lớp mở nào còn chỗ? | CTE | 38 lớp, loại HP02-A và HP03-B |
| Q6 | Mỗi sinh viên có bao nhiêu tín chỉ? | LEFT JOIN, SUM | 50 dòng, kể cả 0 tín chỉ |

## Ba hàm trong [05_functions.sql](../src/05_functions.sql)

```sql
SELECT fn_tong_tin_chi('SV01');
SELECT fn_so_cho_trong('HP01-A');
SELECT * FROM fn_thong_ke_hoc_phan(10) ORDER BY ma_hp;
```

- SV01 đăng ký bốn môn 3 tín chỉ và một môn 2 tín chỉ, tổng bằng 14. SV41 chưa đăng ký nên có 0. Mã không tồn tại báo lỗi 22023.
- HP01-A còn một ghế. HP03-B còn 15 ghế vật lý nhưng đã đóng nên không tính vào chỗ có thể đăng ký.
- Hàm thống kê nhận ngưỡng lượt đăng ký từ 0. Tính sĩ số từng lớp trước, rồi tổng hợp theo môn để không nhân sức chứa với số sinh viên. HP03 có 5 chỗ còn mở.
- Ba hàm dùng STABLE vì đọc dữ liệu bảng. Cùng tham số có thể cho kết quả khác sau khi đăng ký mới. Hàm không thay đổi dữ liệu.

## Demo hai khung nhìn

Chạy bằng psql trên dữ liệu mẫu. Tất cả thay đổi được hoàn tác cuối ví dụ.

```sql
BEGIN;
CALL sp_dang_ky('SV41','HP01-A');
SELECT count(*) FROM v_dang_ky_hien_tai;
SELECT sum(si_so) FROM mv_si_so_lop;
REFRESH MATERIALIZED VIEW mv_si_so_lop;
SELECT sum(si_so) FROM mv_si_so_lop;
ROLLBACK;
```

View trả 201 dòng ngay. Materialized view còn 200 lượt đến khi làm mới, sau đó trả 201. Hai ca T09 và T10 tự kiểm tra điều này. Khi trả lời vấn đáp, phân biệt cách tính dựa trên dữ liệu hiện tại với kết quả đã lưu của materialized view.
