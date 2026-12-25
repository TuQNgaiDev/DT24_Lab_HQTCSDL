-- Nguyễn Ngô Bảo Trang | Hàm nghiệp vụ đăng ký học phần.
-- Cả ba hàm đều dùng STABLE. Lý do:
--  * Không dùng IMMUTABLE: hàm đọc bảng registrations, course_classes... nên
--    cùng tham số có thể cho kết quả khác sau khi có đăng ký hoặc hủy mới.
--  * Không dùng VOLATILE: hàm không ghi dữ liệu và không gọi random() hay
--    clock_timestamp(). Trong một câu lệnh, kết quả ổn định với cùng tham số.
--  * STABLE: đúng với hàm chỉ đọc dữ liệu bảng.
-- Chạy sau 01, 02, 03 (hàm fn_tong_tin_chi đọc view v_dang_ky_hien_tai).
-- Lỗi đầu vào: SQLSTATE 22023 (invalid_parameter_value).

-- Hàm 1 (giá trị vô hướng): tổng tín chỉ đang đăng ký của một sinh viên.
-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE OR REPLACE FUNCTION fn_tong_tin_chi(p_sv text) RETURNS bigint
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF NOT EXISTS (SELECT FROM students WHERE ma_sv=p_sv) THEN
        RAISE EXCEPTION 'Không tìm thấy sinh viên %',p_sv USING ERRCODE='22023';
    END IF;
    RETURN (SELECT coalesce(sum(so_tin_chi),0) FROM v_dang_ky_hien_tai WHERE ma_sv=p_sv);
END $$;

-- Hàm 2 (giá trị vô hướng): số chỗ vật lý còn lại của một lớp.
-- Một lớp đóng có thể vẫn còn ghế.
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

-- Hàm 3 (trả bảng): thống kê theo học phần, chỉ lấy học phần có ít nhất
-- p_min lượt đăng ký. Tính riêng từng lớp để sức chứa không bị nhân với
-- số người đăng ký. Chỉ cộng chỗ của lớp đang mở.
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

-- LỆNH GỌI THỬ:
--   SELECT fn_tong_tin_chi('SV01');                    -- 14
--   SELECT fn_tong_tin_chi('SV41');                    -- 0
--   SELECT fn_tong_tin_chi('SV99');                    -- lỗi 22023
--   SELECT fn_so_cho_trong('HP01-A');                  -- 1
--   SELECT fn_so_cho_trong('HP02-A');                  -- 0
--   SELECT fn_so_cho_trong('XX');                      -- lỗi 22023
--   SELECT * FROM fn_thong_ke_hoc_phan();              -- 20 dòng, tổng luot_dang_ky = 200
--   SELECT * FROM fn_thong_ke_hoc_phan(10);            -- 20 dòng (mỗi học phần 10 lượt)
--   SELECT * FROM fn_thong_ke_hoc_phan(11);            -- 0 dòng
--   SELECT * FROM fn_thong_ke_hoc_phan(-1);            -- lỗi 22023
