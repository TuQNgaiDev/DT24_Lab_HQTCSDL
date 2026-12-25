-- DT24 | Hàm nghiệp vụ
-- Phụ trách: Trang.
-- Đầu vào: 01_schema.sql, 02_data.sql và quy ước mượn–trả đã chốt.
--
-- HỢP ĐỒNG CỦA 3 HÀM
-- | Hàm                       | Tham số                                      | Trả về            | Volatility |
-- |---------------------------|----------------------------------------------|-------------------|------------|
-- | fn_so_ngay_qua_han        | p_han_tra date, p_thoi_diem_tra date,        | integer (>= 0)    | IMMUTABLE  |
-- |                           | p_ngay_kiem_tra date                         |                   |            |
-- | fn_ds_phieu_qua_han       | p_ngay_kiem_tra date DEFAULT CURRENT_DATE    | TABLE (6 cột)     | STABLE     |
-- | fn_thong_ke_nhom_thiet_bi | p_tu_ngay date, p_den_ngay date              | TABLE (6 cột)     | STABLE     |
--
-- GIẢI THÍCH VOLATILITY
-- * IMMUTABLE: cùng đầu vào luôn cho cùng kết quả, không đọc bảng, không đọc
--   đồng hồ, không phụ thuộc cấu hình phiên. Vì vậy fn_so_ngay_qua_han nhận
--   ngày kiểm tra qua tham số (không dùng CURRENT_DATE) và nhận kiểu date
--   (ép timestamptz -> date phụ thuộc TimeZone của phiên nên chỉ là STABLE).
-- * STABLE: kết quả không đổi trong MỘT câu lệnh nhưng phụ thuộc dữ liệu bảng
--   (và CURRENT_DATE), nên hai hàm còn lại là STABLE. Không dùng IMMUTABLE vì
--   bảng loans có thể đổi giữa hai lần gọi. Không cần VOLATILE vì không hàm
--   nào ghi dữ liệu hay gọi random()/clock_timestamp().
--
-- QUY ƯỚC
-- * Quá hạn tính theo NGÀY: số ngày = ngày kiểm tra - ngày hạn trả.
-- * Phiếu đã trả: tính theo ngày trả thực tế (trả muộn vẫn có số ngày > 0).
-- * Chưa quá hạn: trả 0 (không bao giờ âm).
-- * Đầu vào NULL ngoài hợp đồng: RAISE EXCEPTION với ERRCODE 22004
--   (null_value_not_allowed); khoảng ngày sai: ERRCODE 22023.

-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_so_ngay_qua_han(
    p_han_tra       date,
    p_thoi_diem_tra date,   -- NULL nghĩa là phiếu chưa trả
    p_ngay_kiem_tra date    -- chỉ dùng khi phiếu chưa trả
)
RETURNS integer
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_han_tra IS NULL THEN
        RAISE EXCEPTION 'Thiếu hạn trả (p_han_tra không được NULL)'
            USING ERRCODE = '22004';
    END IF;

    IF p_thoi_diem_tra IS NOT NULL THEN
        RETURN GREATEST(p_thoi_diem_tra - p_han_tra, 0);
    END IF;

    IF p_ngay_kiem_tra IS NULL THEN
        RAISE EXCEPTION 'Phiếu chưa trả cần có ngày kiểm tra (p_ngay_kiem_tra)'
            USING ERRCODE = '22004';
    END IF;

    RETURN GREATEST(p_ngay_kiem_tra - p_han_tra, 0);
END;
$$;

-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_ds_phieu_qua_han(
    p_ngay_kiem_tra date DEFAULT CURRENT_DATE
)
RETURNS TABLE (
    ma_phieu        bigint,
    ma_nguoi_muon   text,
    ho_ten          text,
    ma_thiet_bi     text,
    han_tra         timestamptz,
    so_ngay_qua_han integer
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_ngay_kiem_tra IS NULL THEN
        RAISE EXCEPTION 'Thiếu ngày đối chiếu (p_ngay_kiem_tra không được NULL)'
            USING ERRCODE = '22004';
    END IF;

    RETURN QUERY
    SELECT l.ma_phieu,
           l.ma_nguoi_muon,
           b.ho_ten,
           l.ma_thiet_bi,
           l.han_tra,
           fn_so_ngay_qua_han(l.han_tra::date, NULL, p_ngay_kiem_tra) AS so_ngay_qua_han
    FROM loans l
    JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
    WHERE l.thoi_diem_tra IS NULL
      AND l.han_tra::date < p_ngay_kiem_tra
    ORDER BY l.han_tra, l.ma_phieu;
END;
$$;

-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_thong_ke_nhom_thiet_bi(
    p_tu_ngay  date,
    p_den_ngay date
)
RETURNS TABLE (
    ma_nhom        text,
    ten_nhom       text,
    so_thiet_bi    bigint,
    so_luot_muon   bigint,
    so_dang_muon   bigint,
    so_ngay_muon_tb numeric
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_tu_ngay IS NULL OR p_den_ngay IS NULL THEN
        RAISE EXCEPTION 'Khoảng ngày không được NULL'
            USING ERRCODE = '22004';
    END IF;
    IF p_tu_ngay > p_den_ngay THEN
        RAISE EXCEPTION 'Ngày đầu (%) lớn hơn ngày cuối (%)', p_tu_ngay, p_den_ngay
            USING ERRCODE = '22023';
    END IF;

    -- Lượt mượn tính theo ngày mượn trong [p_tu_ngay, p_den_ngay] (gồm cả hai đầu).
    -- LEFT JOIN để nhóm không có lượt nào vẫn hiện với số 0.
    RETURN QUERY
    SELECT c.ma_nhom,
           c.ten_nhom,
           (SELECT count(*) FROM equipment e2 WHERE e2.ma_nhom = c.ma_nhom),
           count(l.ma_phieu),
           count(l.ma_phieu) FILTER (WHERE l.thoi_diem_tra IS NULL),
           round(avg(l.thoi_diem_tra::date - l.thoi_diem_muon::date), 2)
    FROM equipment_categories c
    LEFT JOIN equipment e ON e.ma_nhom = c.ma_nhom
    LEFT JOIN loans l
           ON l.ma_thiet_bi = e.ma_thiet_bi
          AND l.thoi_diem_muon::date BETWEEN p_tu_ngay AND p_den_ngay
    GROUP BY c.ma_nhom, c.ten_nhom
    ORDER BY c.ma_nhom;
END;
$$;

-- ================================================================
-- VÍ DỤ SELECT VÀ CA THỬ (kỳ vọng theo dữ liệu mẫu 02_data.sql)
-- ================================================================
-- Hàm 1 (vô hướng)
--   SELECT fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-17');          -- 2  (mốc PM01)
--   SELECT fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-15');          -- 0  (biên: đúng hạn)
--   SELECT fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-10');          -- 0  (chưa tới hạn)
--   SELECT fn_so_ngay_qua_han(DATE '2025-12-15', DATE '2025-12-18', NULL);          -- 3  (đã trả muộn)
--   SELECT fn_so_ngay_qua_han(NULL, NULL, DATE '2025-12-17');                       -- LỖI 22004
--   SELECT fn_so_ngay_qua_han(DATE '2025-12-15', NULL, NULL);                       -- LỖI 22004
-- Hàm 2 (trả bảng)
--   SELECT * FROM fn_ds_phieu_qua_han(DATE '2024-02-01');   -- 0 dòng (5 phiếu mở có hạn 19/03/2024, chưa tới hạn)
--   SELECT * FROM fn_ds_phieu_qua_han(DATE '2024-03-20');   -- 5 dòng, mỗi phiếu quá hạn 1 ngày
--   SELECT count(*) FROM fn_ds_phieu_qua_han();             -- 5 (cả 5 phiếu mở đều mượn từ 2024)
--   SELECT * FROM fn_ds_phieu_qua_han(DATE '2000-01-01');   -- 0 dòng (danh sách rỗng hợp lệ)
--   SELECT * FROM fn_ds_phieu_qua_han(NULL);                -- LỖI 22004
-- Hàm 3 (thống kê)
--   SELECT * FROM fn_thong_ke_nhom_thiet_bi(DATE '2000-01-01', DATE '2100-01-01');
--       -- 5 dòng; tổng so_luot_muon = 200; tổng so_dang_muon = 5; mỗi nhóm 5 thiết bị
--   SELECT * FROM fn_thong_ke_nhom_thiet_bi(DATE '2090-01-01', DATE '2100-01-01');  -- 5 dòng toàn 0
--   SELECT * FROM fn_thong_ke_nhom_thiet_bi(DATE '2025-01-01', DATE '2024-01-01');  -- LỖI 22023
