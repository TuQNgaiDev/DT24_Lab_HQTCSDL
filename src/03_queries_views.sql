-- Nguyễn Ngô Bảo Trang | Chỉ tính đăng ký chưa hủy.

-- Q1 JOIN: SV01 đang học lớp nào?
-- Kỳ vọng: 5 dòng (5 lớp A, từ HP01 đến HP05).
SELECT s.ho_ten, r.ma_lop, h.ten_hp, h.so_tin_chi
FROM registrations r JOIN students s USING(ma_sv) JOIN subjects h USING(ma_hp)
WHERE r.ma_sv='SV01' AND r.huy_luc IS NULL ORDER BY r.ma_lop;

-- Q2 Truy vấn lồng: lớp nào đang mở nhưng chưa có người đăng ký?
-- Kỳ vọng: 19 dòng (các lớp B, loại HP03-B vì đang đóng).
SELECT l.ma_lop FROM course_classes l WHERE l.mo_dang_ky AND NOT EXISTS
 (SELECT FROM registrations r WHERE r.ma_lop=l.ma_lop AND r.huy_luc IS NULL)
ORDER BY 1;

-- Q3 GROUP BY/HAVING: lớp nào đủ sĩ số?
-- Kỳ vọng: 1 dòng (HP02-A).
SELECT l.ma_lop, count(*) AS si_so FROM course_classes l
JOIN registrations r USING(ma_lop) WHERE r.huy_luc IS NULL
GROUP BY l.ma_lop HAVING count(*) >= l.si_so_toi_da;

-- Q4 EXCEPT: sinh viên đang hoạt động nào chưa chọn môn
-- Kỳ vọng: 9 dòng (SV41 đến SV49).
SELECT ma_sv FROM students WHERE hoat_dong
EXCEPT SELECT ma_sv FROM registrations WHERE huy_luc IS NULL ORDER BY 1;

-- Q5 CTE: lớp đang mở nào còn chỗ?
-- Kỳ vọng: 38 dòng (loại HP02-A đã đầy và HP03-B đang đóng).
WITH si_so AS (
    SELECT ma_lop, count(*) AS da_dk FROM registrations WHERE huy_luc IS NULL GROUP BY ma_lop
)
SELECT l.ma_lop, l.si_so_toi_da - coalesce(s.da_dk,0) AS con_lai
FROM course_classes l LEFT JOIN si_so s USING(ma_lop)
WHERE l.mo_dang_ky AND l.si_so_toi_da > coalesce(s.da_dk,0) ORDER BY 1;

-- Q6 LEFT JOIN: tổng tín chỉ của từng sinh viên, kể cả người chưa đăng ký.
-- Điều kiện huy_luc IS NULL đặt trong ON để sinh viên 0 tín chỉ vẫn hiện.
-- Kỳ vọng: 50 dòng.
SELECT s.ma_sv, coalesce(sum(h.so_tin_chi),0) AS tin_chi
FROM students s LEFT JOIN registrations r ON s.ma_sv=r.ma_sv AND r.huy_luc IS NULL
LEFT JOIN subjects h USING(ma_hp) GROUP BY s.ma_sv ORDER BY 1;

-- V1 View thường: danh sách đăng ký còn hiệu lực. Luôn đọc trực tiếp bảng gốc
-- nên phản ánh dữ liệu mới nhất.
CREATE OR REPLACE VIEW v_dang_ky_hien_tai AS
SELECT r.ma_dk, s.ma_sv, s.ho_ten, r.ma_lop, h.ma_hp, h.ten_hp, h.so_tin_chi, r.dang_ky_luc
FROM registrations r JOIN students s USING(ma_sv) JOIN subjects h USING(ma_hp)
WHERE r.huy_luc IS NULL;

-- Kiểm tra V1. Kỳ vọng: 200 dòng.
SELECT count(*) AS so_dong_view FROM v_dang_ky_hien_tai;
SELECT * FROM v_dang_ky_hien_tai ORDER BY ma_dk LIMIT 10;

-- MV1 Materialized view: sĩ số từng lớp. Kết quả được lưu sẵn nên KHÔNG tự cập nhật.
-- Cột si_so cần REFRESH MATERIALIZED VIEW mv_si_so_lop sau khi đăng ký hoặc hủy.
DROP MATERIALIZED VIEW IF EXISTS mv_si_so_lop;
CREATE MATERIALIZED VIEW mv_si_so_lop AS
SELECT l.ma_lop,l.ma_hp,l.si_so_toi_da,count(r.ma_dk) AS si_so
FROM course_classes l LEFT JOIN registrations r
ON l.ma_lop=r.ma_lop AND r.huy_luc IS NULL GROUP BY l.ma_lop;

-- Kiểm tra MV1. Kỳ vọng: 40 dòng, tổng si_so = 200.
SELECT count(*) AS so_lop, sum(si_so) AS tong_si_so FROM mv_si_so_lop;
SELECT * FROM mv_si_so_lop ORDER BY ma_lop LIMIT 10;
