# Nguyễn Ngô Bảo Trang · Truy vấn, khung nhìn và hàm thống kê đăng ký

**DT24 · 25/12/2026 · PostgreSQL 18.6 · Asia/Ho_Chi_Minh**

Tài liệu bàn giao và nội dung **Mục 4 (Truy vấn, Khung nhìn, Hàm)** của **Nguyễn Ngô Bảo Trang** cho bài toán đăng ký học phần: [03_queries_views.sql](../src/03_queries_views.sql), [05_functions.sql](../src/05_functions.sql) và các ca kiểm thử `T01`–`T10` trong [07_tests.sql](../src/07_tests.sql).

---

## 1. Mục 4.1 · Sáu truy vấn nghiệp vụ và hai khung nhìn (`src/03_queries_views.sql`)

### Mục đích và quy tắc nghiệp vụ liên quan
- **Lọc đăng ký hiệu lực (R1–R3):** Mọi truy vấn và khung nhìn nghiệp vụ chỉ tính các lượt đăng ký chưa hủy (`registrations.huy_luc IS NULL`). Các lượt đã hủy vẫn được giữ lại lịch sử trong bảng `registrations` nhưng không tính vào tín chỉ hay sĩ số lớp hiện tại.
- **Phân biệt còn ghế vật lý và được phép đăng ký (R1):** Một lớp học phần chỉ được xem là còn mở nhận sinh viên khi `mo_dang_ky = true` và số đăng ký hiệu lực nhỏ hơn `si_so_toi_da` (ví dụ `HP03-B` có 15 ghế trống vật lý nhưng `mo_dang_ky = false` nên bị loại khỏi danh sách lớp mở ở `Q2`, `Q5`).
- **Phân biệt hai loại khung nhìn:**
  - `v_dang_ky_hien_tai` (**View thường**): chỉ lưu câu truy vấn, mỗi lần `SELECT` đều đọc trực tiếp từ `registrations`, `students`, `subjects` nên phản ánh tức thời mọi thay đổi.
  - `mv_si_so_lop` (**Materialized View**): lưu sẵn kết quả tổng hợp sĩ số 40 lớp xuống bộ nhớ lưu trữ; dữ liệu tổng hợp (`si_so`) **không tự cập nhật** khi có đăng ký/hủy mới cho đến khi thực thi `REFRESH MATERIALIZED VIEW mv_si_so_lop;`.

### Đoạn mã chính hai khung nhìn

```sql
CREATE OR REPLACE VIEW v_dang_ky_hien_tai AS
SELECT r.ma_dk, s.ma_sv, s.ho_ten, r.ma_lop, h.ma_hp, h.ten_hp, h.so_tin_chi, r.dang_ky_luc
FROM registrations r JOIN students s USING(ma_sv) JOIN subjects h USING(ma_hp)
WHERE r.huy_luc IS NULL;

DROP MATERIALIZED VIEW IF EXISTS mv_si_so_lop;
CREATE MATERIALIZED VIEW mv_si_so_lop AS
SELECT l.ma_lop, l.ma_hp, l.si_so_toi_da, count(r.ma_dk) AS si_so
FROM course_classes l LEFT JOIN registrations r
ON l.ma_lop = r.ma_lop AND r.huy_luc IS NULL GROUP BY l.ma_lop;
```

### Bảng đối chiếu kết quả thực tế (Q1–Q6 và 2 khung nhìn)

| Mã | Kỹ thuật | Câu lệnh SQL | Mong đợi | Kết quả thực tế (PostgreSQL 18.6) |
| --- | --- | --- | --- | --- |
| Q1 | `JOIN` 3 bảng | `SELECT s.ho_ten, r.ma_lop, h.ten_hp, h.so_tin_chi FROM registrations r JOIN students s USING(ma_sv) JOIN subjects h USING(ma_hp) WHERE r.ma_sv='SV01' AND r.huy_luc IS NULL ORDER BY r.ma_lop;` | 5 dòng (`HP01-A`..`HP05-A`), tổng 14 tín chỉ | 5 dòng: `HP01-A`..`HP04-A` (3 TC/môn) và `HP05-A` (2 TC) |
| Q2 | Truy vấn lồng (`NOT EXISTS`) | `SELECT l.ma_lop FROM course_classes l WHERE l.mo_dang_ky AND NOT EXISTS (SELECT FROM registrations r WHERE r.ma_lop=l.ma_lop AND r.huy_luc IS NULL) ORDER BY 1;` | 19 dòng (các lớp B mở, loại `HP03-B` đóng) | 19 dòng (`HP01-B`, `HP02-B`, `HP04-B`..`HP20-B`; không có `HP03-B`) |
| Q3 | `GROUP BY` / `HAVING` | `SELECT l.ma_lop, count(*) AS si_so FROM course_classes l JOIN registrations r USING(ma_lop) WHERE r.huy_luc IS NULL GROUP BY l.ma_lop HAVING count(*) >= l.si_so_toi_da;` | 1 dòng (`HP02-A` đủ sĩ số 10/10) | 1 dòng: `ma_lop = HP02-A`, `si_so = 10` |
| Q4 | Phép toán tập hợp (`EXCEPT`) | `SELECT ma_sv FROM students WHERE hoat_dong EXCEPT SELECT ma_sv FROM registrations WHERE huy_luc IS NULL ORDER BY 1;` | 9 dòng (`SV41`–`SV49`; loại `SV50` bị khóa) | 9 dòng (`SV41` đến `SV49`) |
| Q5 | `CTE` (`WITH`) | `WITH si_so AS (SELECT ma_lop, count(*) AS da_dk FROM registrations WHERE huy_luc IS NULL GROUP BY ma_lop) SELECT l.ma_lop, l.si_so_toi_da - coalesce(s.da_dk,0) AS con_lai FROM course_classes l LEFT JOIN si_so s USING(ma_lop) WHERE l.mo_dang_ky AND l.si_so_toi_da > coalesce(s.da_dk,0) ORDER BY 1;` | 38 dòng (40 lớp trừ `HP02-A` đầy và `HP03-B` đóng) | 38 dòng (`HP01-A` còn 1; các lớp A khác còn 5; 19 lớp B mở còn 15) |
| Q6 | `LEFT JOIN` + `SUM` | `SELECT s.ma_sv, coalesce(sum(h.so_tin_chi),0) AS tin_chi FROM students s LEFT JOIN registrations r ON s.ma_sv=r.ma_sv AND r.huy_luc IS NULL LEFT JOIN subjects h USING(ma_hp) GROUP BY s.ma_sv ORDER BY 1;` | 50 dòng, kể cả sinh viên `0` tín chỉ | 50 dòng (`SV01`–`SV20`: 14; `SV21`–`SV30`: 13; `SV31`–`SV40`: 14; `SV41`–`SV50`: 0) |
| V1 | `VIEW` | `SELECT count(*) AS so_dong_view FROM v_dang_ky_hien_tai;` | 200 dòng đăng ký hiệu lực | `so_dong_view = 200` |
| MV1 | `MATERIALIZED VIEW` | `SELECT count(*) AS so_lop, sum(si_so) AS tong_si_so FROM mv_si_so_lop;` | 40 lớp, tổng sĩ số 200 | `so_lop = 40`, `tong_si_so = 200` |

---

## 2. Mục 4.3 · Ba hàm do người dùng định nghĩa (`src/05_functions.sql`)

### Đặc tả và quy tắc nghiệp vụ

| Tên hàm | Kiểu trả về | Quy tắc R | Mục đích & xử lý biên | Volatility |
| --- | --- | --- | --- | --- |
| `fn_tong_tin_chi(p_sv text)` | Vô hướng (`bigint`) | R1–R3 | Tính tổng số tín chỉ đang đăng ký hiệu lực của sinh viên `p_sv` qua `v_dang_ky_hien_tai` (chưa đăng ký môn nào trả `0`). Nếu `p_sv` không có trong `students`, phát lỗi `22023`. | `STABLE` |
| `fn_so_cho_trong(p_lop text)` | Vô hướng (`bigint`) | R1 | Trả số ghế vật lý còn trống của lớp `p_lop` (`si_so_toi_da - count(đăng ký hiệu lực)`). Lớp đang đóng vẫn có thể còn ghế vật lý. Nếu `p_lop` không tồn tại, phát lỗi `22023`. | `STABLE` |
| `fn_thong_ke_hoc_phan(p_min integer DEFAULT 0)` | Bảng (`RETURNS TABLE`, 5 cột) | R1 | Thống kê theo từng học phần có tổng lượt đăng ký `>= p_min`: số lớp, tổng lượt đăng ký và tổng chỗ còn mở cho đăng ký (`FILTER (WHERE l.mo_dang_ky)` để loại ghế lớp đã đóng). Nếu `p_min IS NULL` hoặc `< 0`, phát lỗi `22023`. | `STABLE` |

### Đoạn mã chính (`src/05_functions.sql`)

```sql
-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_tong_tin_chi(p_sv text) RETURNS bigint
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF NOT EXISTS (SELECT FROM students WHERE ma_sv=p_sv) THEN
        RAISE EXCEPTION 'Không tìm thấy sinh viên %',p_sv USING ERRCODE='22023';
    END IF;
    RETURN (SELECT coalesce(sum(so_tin_chi),0) FROM v_dang_ky_hien_tai WHERE ma_sv=p_sv);
END $$;

-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_so_cho_trong(p_lop text) RETURNS bigint
LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_max integer;
BEGIN
    SELECT si_so_toi_da INTO v_max FROM course_classes WHERE ma_lop=p_lop;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy lớp %',p_lop USING ERRCODE='22023';
    END IF;
    RETURN v_max - (SELECT count(*) FROM registrations WHERE ma_lop=p_lop AND huy_luc IS NULL);
END $$;

-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_thong_ke_hoc_phan(p_min integer DEFAULT 0)
RETURNS TABLE(ma_hp text, ten_hp text, so_lop bigint, luot_dang_ky bigint, cho_con_mo bigint)
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF p_min IS NULL OR p_min<0 THEN
        RAISE EXCEPTION 'Số lượt tối thiểu phải từ 0' USING ERRCODE='22023';
    END IF;
    RETURN QUERY
    WITH lop AS (
        SELECT l.ma_hp, l.ma_lop, l.mo_dang_ky, l.si_so_toi_da, count(r.ma_dk) AS si_so
        FROM course_classes l LEFT JOIN registrations r
          ON r.ma_lop=l.ma_lop AND r.huy_luc IS NULL GROUP BY l.ma_lop
    )
    SELECT h.ma_hp,h.ten_hp,count(l.ma_lop),coalesce(sum(l.si_so),0)::bigint,
           coalesce(sum(l.si_so_toi_da-l.si_so) FILTER (WHERE l.mo_dang_ky),0)::bigint
    FROM subjects h LEFT JOIN lop l ON h.ma_hp=l.ma_hp
    GROUP BY h.ma_hp HAVING coalesce(sum(l.si_so),0)>=p_min ORDER BY h.ma_hp;
END $$;
```

### Giải thích lựa chọn mức biến động `STABLE`
- **Vì sao không dùng `IMMUTABLE`:** Cả ba hàm đều truy vấn dữ liệu từ các bảng (`students`, `course_classes`, `registrations`, `subjects`). Cùng một giá trị tham số (như `'SV41'` hoặc `'HP01-A'`) sẽ trả về kết quả khác nhau trước và sau khi có giao dịch đăng ký hoặc hủy học phần mới. Khai báo sai thành `IMMUTABLE` có thể khiến bộ lập kế hoạch dùng lại kết quả cũ không còn đúng.
- **Vì sao không cần `VOLATILE`:** Không hàm nào thực hiện lệnh ghi dữ liệu (`INSERT`/`UPDATE`/`DELETE`) và không gọi các hàm biến thiên theo từng lần gọi như `random()` hay `clock_timestamp()`.
- **Vì sao chọn `STABLE`:** Trong phạm vi một câu lệnh SQL đơn lẻ, hàm đọc trên cùng một snapshot dữ liệu nên cùng tham số luôn cho kết quả ổn định, cho phép bộ tối ưu hóa truy vấn của PostgreSQL 18 đánh giá và tối ưu điều kiện lọc hiệu quả hơn `VOLATILE`.
- **Lưu ý thiết kế ở `fn_thong_ke_hoc_phan`:** CTE `lop` tính sĩ số theo từng `ma_lop` trước rồi mới kết nối với `subjects`; nếu nối trực tiếp 3 bảng `subjects → course_classes → registrations` rồi cộng `si_so_toi_da`, lớp có 10 sinh viên đăng ký sẽ làm `si_so_toi_da` bị nhân lặp 10 lần.

---

## 3. Bảng kiểm thử T01–T10 (`src/07_tests.sql`)

*Ghi chú: Hai ca `T09`, `T10` chạy ngay sau `CALL sp_dang_ky('SV41','HP01-A', p_ma_dk => a)` trong giao dịch kiểm thử (sau đó toàn bộ khối nghiệp vụ được `ROLLBACK` để bảo toàn dữ liệu mẫu).*

| Mã ca | Đối tượng & loại ca | Câu lệnh SQL | Mong đợi | Kết quả thực tế (PostgreSQL 18.6) |
| --- | --- | --- | --- | --- |
| T01 | `fn_tong_tin_chi` (hợp lệ) | `SELECT fn_tong_tin_chi('SV01'), fn_tong_tin_chi('SV41');` | `14` và `0` | `14` và `0` (`NOTICE: T01 tín chỉ PASS`) |
| T02 | `fn_tong_tin_chi` (vi phạm) | `SELECT fn_tong_tin_chi('SV99');` | Lỗi `SQLSTATE 22023` | `NOTICE: T02 SV sai PASS [22023] Không tìm thấy sinh viên SV99` |
| T03 | `fn_so_cho_trong` (hợp lệ) | `SELECT fn_so_cho_trong('HP01-A'), fn_so_cho_trong('HP02-A');` | `1` và `0` | `1` và `0` (`NOTICE: T03 chỗ trống PASS`) |
| T04 | `fn_so_cho_trong` (vi phạm) | `SELECT fn_so_cho_trong('XX');` | Lỗi `SQLSTATE 22023` | `NOTICE: T04 lớp sai PASS [22023] Không tìm thấy lớp XX` |
| T05 | `fn_thong_ke_hoc_phan` (hợp lệ) | `SELECT count(*), sum(luot_dang_ky) FROM fn_thong_ke_hoc_phan();` | `20` học phần, tổng `200` lượt | `20` và `200` (`NOTICE: T05 tổng lượt PASS`) |
| T06 | `fn_thong_ke_hoc_phan` (lớp đóng) | `SELECT cho_con_mo FROM fn_thong_ke_hoc_phan() WHERE ma_hp='HP03';` | `5` (loại 15 ghế của `HP03-B` đóng) | `5` (`NOTICE: T06 loại chỗ lớp đóng PASS`) |
| T07 | `fn_thong_ke_hoc_phan` (vi phạm) | `SELECT * FROM fn_thong_ke_hoc_phan(-1);` | Lỗi `SQLSTATE 22023` | `NOTICE: T07 ngưỡng âm PASS [22023] Số lượt tối thiểu phải từ 0` |
| T08 | `fn_thong_ke_hoc_phan` (lọc rỗng) | `SELECT * FROM fn_thong_ke_hoc_phan(11);` | `0` dòng (mỗi HP mẫu có 10 lượt) | `0` dòng (`NOTICE: T08 lọc thống kê PASS`) |
| T09 | View vs. MV (trước `REFRESH`) | Sau `CALL sp_dang_ky('SV41','HP01-A')`: đối chiếu `count(*)` của `v_dang_ky_hien_tai` và `sum(si_so)` của `mv_si_so_lop` | View = `201`, MV vẫn = `200` | `201` và `200` (`NOTICE: T09 view cập nhật PASS`) |
| T10 | MV (sau `REFRESH`) | `REFRESH MATERIALIZED VIEW mv_si_so_lop;` rồi `SELECT sum(si_so) FROM mv_si_so_lop;` | MV cập nhật lên `201` | `201` (`NOTICE: T10 refresh PASS`) |

---

## 4. Kịch bản demo nhanh hai khung nhìn trên `psql`

```sql
BEGIN;
CALL sp_dang_ky('SV41','HP01-A');
SELECT count(*) AS view_hien_tai FROM v_dang_ky_hien_tai;   -- 201 (phản ánh ngay)
SELECT sum(si_so) AS mv_chua_refresh FROM mv_si_so_lop;     -- 200 (chưa đổi)
REFRESH MATERIALIZED VIEW mv_si_so_lop;
SELECT sum(si_so) AS mv_sau_refresh FROM mv_si_so_lop;      -- 201 (đã làm mới)
ROLLBACK;
```

**Nhật ký 25/12/2026 · Nguyễn Ngô Bảo Trang:** Rà soát và chạy kiểm chứng 6 truy vấn `Q1`–`Q6`, 2 khung nhìn (`v_dang_ky_hien_tai`, `mv_si_so_lop`), 3 hàm nghiệp vụ (`STABLE`) và 10 ca kiểm thử `T01`–`T10` trên PostgreSQL 18.6; bổ sung bảng đối chiếu kết quả thực tế và nội dung Mục 4 báo cáo.

PostgreSQL 18: [Function Volatility Categories](https://www.postgresql.org/docs/18/xfunc-volatility.html) · [CREATE FUNCTION](https://www.postgresql.org/docs/18/sql-createfunction.html) · [CREATE VIEW](https://www.postgresql.org/docs/18/sql-createview.html) · [CREATE MATERIALIZED VIEW](https://www.postgresql.org/docs/18/sql-creatematerializedview.html) · [REFRESH MATERIALIZED VIEW](https://www.postgresql.org/docs/18/sql-refreshmaterializedview.html).
