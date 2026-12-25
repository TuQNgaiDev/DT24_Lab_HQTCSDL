# Hướng dẫn phần của Trang (03 và 05)

## 1. Trình tự chạy
Trên CSDL trống `equipment_loans`, dùng psql hoặc pgAdmin:

1. `01_schema.sql` (bảng)
2. `02_data.sql` (25 thiết bị, 200 phiếu)
3. `03_queries_views.sql` (6 truy vấn, view, materialized view)
4. `05_functions.sql` (3 hàm)

Hàm trong 05 đọc `loans`, `borrowers`, `equipment`, `equipment_categories`. Không cần 04 và 06 để chạy 05.

Dùng psql:
```
psql -U postgres -d equipment_loans -v ON_ERROR_STOP=1 -f src/01_schema.sql
psql -U postgres -d equipment_loans -v ON_ERROR_STOP=1 -f src/02_data.sql
psql -U postgres -d equipment_loans -v ON_ERROR_STOP=1 -f src/03_queries_views.sql
psql -U postgres -d equipment_loans -v ON_ERROR_STOP=1 -f src/05_functions.sql
```
Nếu tiếng Việt bị lỗi font trên Windows: `$env:PGCLIENTENCODING='UTF8'` trước khi chạy.

## 2. Giải thích code `05_functions.sql`

### Hàm 1: `fn_so_ngay_qua_han(p_han_tra date, p_thoi_diem_tra date, p_ngay_kiem_tra date)` → `integer`
- Chưa trả: số ngày quá hạn = `p_ngay_kiem_tra - p_han_tra`.
- Đã trả: tính theo ngày trả thực tế, vì phiếu trả muộn vẫn bị tính quá hạn.
- `GREATEST(..., 0)`: chưa tới hạn thì trả 0, không trả số âm.
- NULL không hợp lệ thì `RAISE EXCEPTION` với mã `22004`.
- `IMMUTABLE`: hàm chỉ tính từ đầu vào, không đọc bảng, không đọc `CURRENT_DATE`. Đó là lý do ngày kiểm tra là tham số. Kiểu là `date` vì ép `timestamptz` sang `date` phụ thuộc múi giờ phiên (chỉ `STABLE`).

### Hàm 2: `fn_ds_phieu_qua_han(p_ngay_kiem_tra date DEFAULT CURRENT_DATE)` → bảng 6 cột
- `RETURNS TABLE(...)` cộng với `RETURN QUERY SELECT ...`.
- Lấy phiếu chưa trả (`thoi_diem_tra IS NULL`) có `han_tra::date < p_ngay_kiem_tra`.
- Q5 và hàm 2 chỉ tính trễ từ ngày kế tiếp theo múi giờ phiên. Ca T-F2-03 kiểm tra ngày đến hạn và ngày hôm sau.
- Tái dùng hàm 1 để tính `so_ngay_qua_han`.
- `STABLE`: có đọc bảng, nên không thể `IMMUTABLE`.

### Hàm 3: `fn_thong_ke_nhom_thiet_bi(p_tu_ngay date, p_den_ngay date)` → bảng 6 cột
- Thống kê theo nhóm: số thiết bị, số lượt mượn, số đang mượn, số ngày mượn trung bình.
- Đây là hàm phức tạp: nhiều bảng, `LEFT JOIN`, `GROUP BY`, `FILTER`, truy vấn con.
- Điều kiện ngày đặt trong `ON` của `LEFT JOIN loans` để nhóm không có lượt nào vẫn hiện với số 0.
- Ngày đầu lớn hơn ngày cuối thì báo lỗi `22023`.
- `STABLE`: đọc nhiều bảng.

### Vì sao hàm đọc bảng khác hàm chỉ tính từ đầu vào
- Hàm chỉ tính từ đầu vào luôn ra cùng kết quả, nên PostgreSQL được phép tính trước hoặc cache: `IMMUTABLE`.
- Hàm đọc bảng ra kết quả khác khi dữ liệu thay đổi, nhưng trong một câu lệnh thì ổn định: `STABLE`.
- `VOLATILE` dành cho hàm có tác dụng phụ hoặc đổi theo từng lần gọi (ghi bảng, `random()`, `clock_timestamp()`). Không hàm nào của bạn cần.

## 3. Ca chạy thử (kỳ vọng theo `02_data.sql`)

| Mã | Lệnh | Kỳ vọng |
|---|---|---|
| F1-01 | `SELECT fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-17');` | 2 (mốc PM01) |
| F1-02 | cùng hạn, ngày kiểm tra `2025-12-15` | 0 (biên) |
| F1-03 | `SELECT fn_so_ngay_qua_han(DATE '2025-12-15', DATE '2025-12-18', NULL);` | 3 (trả muộn) |
| F1-04 | `SELECT fn_so_ngay_qua_han(NULL, NULL, DATE '2025-12-17');` | LỖI 22004 |
| F2-01 | `SELECT count(*) FROM fn_ds_phieu_qua_han();` | 5 |
| F2-02 | `SELECT * FROM fn_ds_phieu_qua_han(DATE '2000-01-01');` | 0 dòng |
| F2-03 | `SELECT * FROM fn_ds_phieu_qua_han(NULL);` | LỖI 22004 |
| F3-01 | `SELECT * FROM fn_thong_ke_nhom_thiet_bi(DATE '2000-01-01', DATE '2100-01-01');` | 5 dòng, tổng `so_luot_muon` = 200, tổng `so_dang_muon` = 5 |
| F3-02 | khoảng `2090-01-01`..`2100-01-01` | 5 dòng toàn 0 |
| F3-03 | `SELECT * FROM fn_thong_ke_nhom_thiet_bi(DATE '2025-01-01', DATE '2024-01-01');` | LỖI 22023 |

**Đối chiếu bằng tay** (yêu cầu của phân công): so F3-01 với kết quả Q3 và với `mv_luot_muon_theo_nhom` trong file 03. Tổng phải bằng 200 và 5.

## 4. Mẫu khối test cho `07_tests.sql`
Bắt đúng mã lỗi mong đợi, để bộ test chạy tiếp được (theo phong cách khối của Hậu):
```sql
-- T-F1-04 | fn_so_ngay_qua_han | Tác giả: Nguyễn Ngô Bảo Trang | Ca vi phạm: hạn trả NULL
DO $$
BEGIN
    BEGIN
        PERFORM fn_so_ngay_qua_han(NULL, NULL, DATE '2025-12-17');
        RAISE EXCEPTION 'T-F1-04 FAIL: không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN   -- 22004
        RAISE NOTICE 'T-F1-04 PASS';
    END;
END $$;

-- T-F1-01 | ca hợp lệ
DO $$
BEGIN
    IF fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-17') <> 2 THEN
        RAISE EXCEPTION 'T-F1-01 FAIL';
    END IF;
    RAISE NOTICE 'T-F1-01 PASS';
END $$;
```
Với F3-03 bắt `WHEN invalid_parameter_value` (22023).

## 5. Việc cần làm tiếp
1. Chạy 01 → 02 → 03 → 05, thực hiện các ca ở mục 3, ghi kết quả thực tế.
2. Viết khối test cho `07_tests.sql` (mỗi hàm ít nhất 1 ca hợp lệ và 1 ca vi phạm).
3. `git add`, `commit`, `push` lên nhánh `trang`, mở Pull Request vào `main`.
4. Gửi Uy và Tú các lệnh `SELECT` mẫu cùng kết quả.
5. Chuẩn bị 1 câu vấn đáp: "Vì sao `fn_so_ngay_qua_han` là `IMMUTABLE` còn `fn_ds_phieu_qua_han` là `STABLE`?"

## 6. Nguồn lý thuyết để đối chiếu (tài liệu chính thức PostgreSQL 18)

| Nội dung | Trang |
|---|---|
| `CREATE FUNCTION`, `IMMUTABLE/STABLE/VOLATILE` | https://www.postgresql.org/docs/18/sql-createfunction.html |
| Volatility trong hàm người dùng | https://www.postgresql.org/docs/18/xfunc-volatility.html |
| PL/pgSQL: cấu trúc, `RETURN QUERY`, `RETURNS TABLE` | https://www.postgresql.org/docs/18/plpgsql-control-structures.html |
| `RAISE EXCEPTION`, `ERRCODE` | https://www.postgresql.org/docs/18/plpgsql-errors-and-messages.html |
| Mã lỗi SQLSTATE (22004, 22023, 23505...) | https://www.postgresql.org/docs/18/errcodes-appendix.html |
| `GROUP BY/HAVING`, `WITH`, `EXCEPT`, `LEFT JOIN` | https://www.postgresql.org/docs/18/queries.html |
| Hàm và toán tử ngày giờ | https://www.postgresql.org/docs/18/functions-datetime.html |
| `FILTER` trong hàm tổng hợp | https://www.postgresql.org/docs/18/sql-expressions.html#SYNTAX-AGGREGATES |
| `CREATE MATERIALIZED VIEW`, `REFRESH` | https://www.postgresql.org/docs/18/sql-creatematerializedview.html |

Tôi đưa các đường dẫn này theo cấu trúc tài liệu PostgreSQL 18 mà tôi biết, chưa mở từng trang để xác minh. Nếu một liên kết không vào được, tìm trên https://www.postgresql.org/docs/18/ theo tên mục.
