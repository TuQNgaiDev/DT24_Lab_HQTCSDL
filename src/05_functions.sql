-- Nguyễn Ngô Bảo Trang | Cả ba hàm đọc bảng, không ghi và dùng STABLE.
-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE FUNCTION fn_tong_tin_chi(p_sv text) RETURNS bigint
LANGUAGE plpgsql STABLE AS $$
BEGIN
    IF NOT EXISTS (SELECT FROM students WHERE ma_sv=p_sv) THEN
        RAISE EXCEPTION 'Không tìm thấy sinh viên %',p_sv USING ERRCODE='22023';
    END IF;
    RETURN (SELECT coalesce(sum(so_tin_chi),0) FROM v_dang_ky_hien_tai WHERE ma_sv=p_sv);
END $$;

-- Số chỗ vật lý còn lại. Một lớp đóng có thể vẫn còn ghế.
-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE FUNCTION fn_so_cho_trong(p_lop text) RETURNS bigint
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

-- Tính riêng từng lớp để sức chứa không bị nhân với số người đăng ký.
-- Tac gia: Nguyễn Ngô Bảo Trang
CREATE FUNCTION fn_thong_ke_hoc_phan(p_min integer DEFAULT 0)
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
