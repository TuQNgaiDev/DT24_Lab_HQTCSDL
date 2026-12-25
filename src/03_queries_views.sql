-- DT24 | Truy vấn nghiệp vụ và khung nhìn
-- Phụ trách: Trang.
-- Đầu vào: 01_schema.sql và 02_data.sql.
-- View trong tệp này đọc trực tiếp các bảng đã tạo ở 01.

-- ================================================================
-- PHẦN A: 6 TRUY VẤN NGHIỆP VỤ
-- Số dòng "Kỳ vọng" tính theo dữ liệu mẫu 02_data.sql:
-- phiếu 196..200 đang mở (NM01..NM05 giữ TB01, TB04..TB07);
-- TB02 ngừng sử dụng, TB03 bảo trì.
-- ================================================================

-- Q1 | Cú pháp: JOIN nhiều bảng
-- Câu hỏi: Ai đang mượn máy nào, hạn trả ngày nào?
-- Kỳ vọng: 5 dòng (5 phiếu chưa trả).
SELECT b.ho_ten, e.ten_thiet_bi, l.han_tra
FROM loans l
JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
WHERE l.thoi_diem_tra IS NULL
ORDER BY l.han_tra;

-- Q2 | Cú pháp: truy vấn lồng (NOT EXISTS)
-- Câu hỏi: Máy nào đang hoạt động và hiện không có phiếu mở (đang rảnh)?
-- Kỳ vọng: 18 dòng (25 máy - TB02 - TB03 - 5 máy đang mượn).
SELECT e.ma_thiet_bi, e.ten_thiet_bi
FROM equipment e
WHERE e.tinh_trang = 'dang_su_dung'
  AND NOT EXISTS (
      SELECT 1
      FROM loans l
      WHERE l.ma_thiet_bi = e.ma_thiet_bi
        AND l.thoi_diem_tra IS NULL
  )
ORDER BY e.ma_thiet_bi;

-- Q3 | Cú pháp: GROUP BY / HAVING
-- Câu hỏi: Nhóm thiết bị nào có ít nhất 2 lượt mượn?
-- Kỳ vọng: 5 dòng; tổng cột so_luot_muon = 200.
SELECT c.ten_nhom, count(*) AS so_luot_muon
FROM loans l
JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
JOIN equipment_categories c ON c.ma_nhom = e.ma_nhom
GROUP BY c.ma_nhom, c.ten_nhom
HAVING count(*) >= 2
ORDER BY so_luot_muon DESC;

-- Q4 | Cú pháp: phép toán tập hợp (EXCEPT)
-- Câu hỏi: Máy nào từng được mượn nhưng hiện không có người giữ?
-- Kỳ vọng: 20 dòng (25 máy từng mượn - 5 máy đang mượn).
SELECT ma_thiet_bi FROM loans
EXCEPT
SELECT ma_thiet_bi FROM loans WHERE thoi_diem_tra IS NULL
ORDER BY ma_thiet_bi;

-- Q5 | Cú pháp: CTE (WITH)
-- Câu hỏi: Phiếu nào chưa trả và đã quá hạn, quá bao nhiêu ngày?
-- Kỳ vọng: 5 dòng (dữ liệu mẫu mượn từ 2024 nên đều quá hạn).
WITH phieu_mo AS (
    SELECT ma_phieu, ma_nguoi_muon, ma_thiet_bi, han_tra
    FROM loans
    WHERE thoi_diem_tra IS NULL
)
SELECT ma_phieu, ma_nguoi_muon, ma_thiet_bi, han_tra,
       CURRENT_DATE - han_tra::date AS so_ngay_qua_han
FROM phieu_mo
-- Cùng quy ước với fn_ds_phieu_qua_han, chưa tính trễ trong ngày đến hạn.
WHERE han_tra::date < CURRENT_DATE
ORDER BY han_tra;

-- Q6 | Cú pháp: LEFT JOIN + đếm
-- Câu hỏi: Mỗi người đang giữ bao nhiêu máy, kể cả người giữ 0 máy?
-- Lưu ý: điều kiện "chưa trả" đặt trong ON; đặt trong WHERE sẽ làm
-- mất những người giữ 0 máy.
-- Kỳ vọng: 10 dòng; NM01..NM05 giữ 1 máy, NM06..NM10 giữ 0 máy.
SELECT b.ma_nguoi_muon, b.ho_ten, count(l.ma_phieu) AS so_may_dang_giu
FROM borrowers b
LEFT JOIN loans l
       ON l.ma_nguoi_muon = b.ma_nguoi_muon
      AND l.thoi_diem_tra IS NULL
GROUP BY b.ma_nguoi_muon, b.ho_ten
ORDER BY b.ma_nguoi_muon;

-- ================================================================
-- PHẦN B: KHUNG NHÌN
-- ================================================================

-- V1 | View thường: danh sách phiếu mượn đầy đủ (người, máy, nhóm, trạng thái)
-- Luôn đọc trực tiếp bảng gốc nên luôn phản ánh dữ liệu mới nhất.
-- Kỳ vọng: 200 dòng; trang_thai = 'Đang mượn' có 5 dòng.
CREATE OR REPLACE VIEW v_phieu_muon_chi_tiet AS
SELECT l.ma_phieu,
       b.ma_nguoi_muon,
       b.ho_ten,
       e.ma_thiet_bi,
       e.ten_thiet_bi,
       c.ten_nhom,
       l.thoi_diem_muon,
       l.han_tra,
       l.thoi_diem_tra,
       CASE WHEN l.thoi_diem_tra IS NULL THEN 'Đang mượn' ELSE 'Đã trả' END AS trang_thai
FROM loans l
JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
JOIN equipment_categories c ON c.ma_nhom = e.ma_nhom;

-- MV1 | Materialized view: tổng hợp lượt mượn theo nhóm thiết bị
-- Kết quả được lưu sẵn nên KHÔNG tự cập nhật khi bảng gốc đổi.
-- Dữ liệu tổng hợp cần REFRESH: cột so_luot_muon và so_dang_muon.
-- Khi có phiếu mới hoặc khi trả thiết bị, chạy:
--   REFRESH MATERIALIZED VIEW mv_luot_muon_theo_nhom;
-- (PostgreSQL không có CREATE OR REPLACE MATERIALIZED VIEW nên dùng DROP IF EXISTS.)
-- Kỳ vọng: 5 dòng; tổng so_luot_muon = 200; tổng so_dang_muon = 5.
DROP MATERIALIZED VIEW IF EXISTS mv_luot_muon_theo_nhom;
CREATE MATERIALIZED VIEW mv_luot_muon_theo_nhom AS
SELECT c.ma_nhom,
       c.ten_nhom,
       count(l.ma_phieu) AS so_luot_muon,
       count(l.ma_phieu) FILTER (WHERE l.thoi_diem_tra IS NULL) AS so_dang_muon
FROM equipment_categories c
LEFT JOIN equipment e ON e.ma_nhom = c.ma_nhom
LEFT JOIN loans l ON l.ma_thiet_bi = e.ma_thiet_bi
GROUP BY c.ma_nhom, c.ten_nhom
WITH DATA;

-- DEMO REFRESH (chạy trong giao dịch rồi ROLLBACK để không làm bẩn dữ liệu)
-- Kỳ vọng ba kết quả SELECT: 200, 200, 201.
-- Khi demo trên pgAdmin: chạy từng lệnh một để thấy kết quả từng SELECT.
BEGIN;
SELECT sum(so_luot_muon) AS truoc_khi_them FROM mv_luot_muon_theo_nhom;             -- 200

INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
VALUES ('NM06', 'TB08', now() - interval '2 days', now() - interval '1 day',
        now() - interval '1 day', 'Demo refresh');

SELECT sum(so_luot_muon) AS sau_khi_them_chua_refresh FROM mv_luot_muon_theo_nhom;  -- vẫn 200
REFRESH MATERIALIZED VIEW mv_luot_muon_theo_nhom;
SELECT sum(so_luot_muon) AS sau_refresh FROM mv_luot_muon_theo_nhom;                -- 201
ROLLBACK;

-- Kiểm tra sau demo: dữ liệu trở lại như cũ.
SELECT * FROM v_phieu_muon_chi_tiet LIMIT 10;
SELECT * FROM mv_luot_muon_theo_nhom;

-- ================================================================
-- BÀN GIAO (Trang)
-- Chạy lại: sau 01_schema.sql và 02_data.sql, chạy file này trên CSDL trống.
--
-- | Đối tượng              | Loại              | Kết quả kỳ vọng (dữ liệu mẫu 02)   |
-- |------------------------|-------------------|------------------------------------|
-- | Q1                     | JOIN              | 5 dòng                             |
-- | Q2                     | NOT EXISTS        | 18 dòng                            |
-- | Q3                     | GROUP BY / HAVING | 5 dòng, tổng = 200                 |
-- | Q4                     | EXCEPT            | 20 dòng                            |
-- | Q5                     | CTE               | 5 dòng                             |
-- | Q6                     | LEFT JOIN         | 10 dòng (5 người giữ 1, 5 giữ 0)   |
-- | v_phieu_muon_chi_tiet  | View thường       | 200 dòng (5 dòng "Đang mượn")      |
-- | mv_luot_muon_theo_nhom | Materialized view | 5 dòng; thêm phiếu phải REFRESH    |
-- |                        |                   | mới thấy số mới (200 -> 201)       |
--
-- Lệnh mẫu kiểm tra nhanh:
--   SELECT count(*) FROM v_phieu_muon_chi_tiet;                -- 200
--   SELECT sum(so_luot_muon) FROM mv_luot_muon_theo_nhom;      -- 200
-- ================================================================
