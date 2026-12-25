-- DT24 | Thủ tục mượn, gia hạn và trả thiết bị
-- Phụ trách: Toàn.
-- Đầu vào: 01_schema.sql và các quy tắc R1–R3. Chạy thử CALL sau 06_triggers.sql.

-- Tac gia: Nguyễn Đức Toàn
CREATE OR REPLACE PROCEDURE sp_lap_phieu_muon(
    IN p_ma_nguoi_muon text,
    IN p_ma_thiet_bi text,
    IN p_so_ngay_muon integer DEFAULT 7,
    IN p_ghi_chu text DEFAULT NULL,
    INOUT p_ma_phieu bigint DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_dang_hoat_dong boolean;
    v_tinh_trang     equipment.tinh_trang%TYPE;
    v_muon           timestamptz := clock_timestamp();
    v_han_tra        timestamptz;
BEGIN
    -- Kiểm tra tham số đầu vào
    IF p_so_ngay_muon IS NULL OR p_so_ngay_muon <= 0 THEN
        RAISE EXCEPTION 'Số ngày mượn phải lớn hơn 0 (nhận được: %)', p_so_ngay_muon
            USING ERRCODE = '22023';
    END IF;

    -- Kiểm tra người mượn
    SELECT b.dang_hoat_dong
      INTO v_dang_hoat_dong
      FROM borrowers AS b
     WHERE b.ma_nguoi_muon = p_ma_nguoi_muon;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy người mượn %', p_ma_nguoi_muon
            USING ERRCODE = '23503';
    END IF;

    IF NOT v_dang_hoat_dong THEN
        RAISE EXCEPTION 'Người mượn % đang bị ngừng hoạt động', p_ma_nguoi_muon
            USING ERRCODE = '23514';
    END IF;

    -- Kiểm tra thiết bị
    SELECT e.tinh_trang
      INTO v_tinh_trang
      FROM equipment AS e
     WHERE e.ma_thiet_bi = p_ma_thiet_bi;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy thiết bị %', p_ma_thiet_bi
            USING ERRCODE = '23503';
    END IF;

    IF v_tinh_trang <> 'dang_su_dung' THEN
        RAISE EXCEPTION 'Thiết bị % không được phép cho mượn (tình trạng: %)',
            p_ma_thiet_bi, v_tinh_trang
            USING ERRCODE = '23514';
    END IF;

    -- Kiểm tra thiết bị đang có phiếu mở (R1)
    IF EXISTS (
        SELECT 1
          FROM loans AS l
         WHERE l.ma_thiet_bi = p_ma_thiet_bi
           AND l.thoi_diem_tra IS NULL
    ) THEN
        RAISE EXCEPTION 'Thiết bị % hiện đang được mượn bởi một phiếu khác chưa trả',
            p_ma_thiet_bi
            USING ERRCODE = '23505';
    END IF;

    -- Tính hạn trả bằng biến cục bộ
    v_han_tra := v_muon + make_interval(days => p_so_ngay_muon);

    -- Thêm phiếu mới và trả về mã phiếu qua tham số INOUT
    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, ghi_chu)
    VALUES (p_ma_nguoi_muon, p_ma_thiet_bi, v_muon, v_han_tra, p_ghi_chu)
    RETURNING ma_phieu INTO p_ma_phieu;

EXCEPTION
    WHEN unique_violation THEN
        RAISE EXCEPTION 'Thiết bị % vừa được người khác mượn (vi phạm R1)', p_ma_thiet_bi
            USING ERRCODE = '23505';
END;
$$;

-- Tac gia: Nguyễn Đức Toàn
CREATE OR REPLACE PROCEDURE sp_gia_han_phieu(
    IN p_ma_phieu bigint,
    IN p_so_ngay_them integer
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_thoi_diem_tra loans.thoi_diem_tra%TYPE;
    v_han_tra_cu    loans.han_tra%TYPE;
BEGIN
    IF p_so_ngay_them IS NULL OR p_so_ngay_them <= 0 THEN
        RAISE EXCEPTION 'Số ngày gia hạn phải lớn hơn 0 (nhận được: %)', p_so_ngay_them
            USING ERRCODE = '22023';
    END IF;

    SELECT l.thoi_diem_tra, l.han_tra
      INTO v_thoi_diem_tra, v_han_tra_cu
      FROM loans AS l
     WHERE l.ma_phieu = p_ma_phieu
       FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy phiếu mượn %', p_ma_phieu
            USING ERRCODE = 'P0002';
    END IF;

    IF v_thoi_diem_tra IS NOT NULL THEN
        RAISE EXCEPTION 'Không thể gia hạn phiếu % vì phiếu đã được trả lúc %',
            p_ma_phieu, v_thoi_diem_tra
            USING ERRCODE = '23514';
    END IF;

    UPDATE loans
       SET han_tra = v_han_tra_cu + make_interval(days => p_so_ngay_them)
     WHERE ma_phieu = p_ma_phieu;
END;
$$;

-- Tac gia: Nguyễn Đức Toàn
CREATE OR REPLACE PROCEDURE sp_tra_thiet_bi(
    IN p_ds_ma_phieu bigint[],
    IN p_thoi_diem_tra timestamptz DEFAULT clock_timestamp()
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ma_phieu       bigint;
    v_thoi_diem_tra  loans.thoi_diem_tra%TYPE;
    v_thoi_diem_muon loans.thoi_diem_muon%TYPE;
BEGIN
    IF p_ds_ma_phieu IS NULL OR cardinality(p_ds_ma_phieu) = 0 THEN
        RAISE EXCEPTION 'Danh sách mã phiếu cần trả không được để trống'
            USING ERRCODE = '22023';
    END IF;

    IF p_thoi_diem_tra IS NULL THEN
        RAISE EXCEPTION 'Thiếu thời điểm trả' USING ERRCODE = '22004';
    END IF;

    IF p_thoi_diem_tra > clock_timestamp() THEN
        RAISE EXCEPTION 'Thời điểm trả không được nằm trong tương lai'
            USING ERRCODE = '22023';
    END IF;

    FOREACH v_ma_phieu IN ARRAY p_ds_ma_phieu
    LOOP
        SELECT l.thoi_diem_muon, l.thoi_diem_tra
          INTO v_thoi_diem_muon, v_thoi_diem_tra
          FROM loans AS l
         WHERE l.ma_phieu = v_ma_phieu
           FOR UPDATE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Không tìm thấy phiếu mượn %', v_ma_phieu
                USING ERRCODE = 'P0002';
        END IF;

        IF v_thoi_diem_tra IS NOT NULL THEN
            RAISE EXCEPTION 'Phiếu mượn % đã được trả trước đó (lúc %)',
                v_ma_phieu, v_thoi_diem_tra
                USING ERRCODE = '23514';
        END IF;

        IF p_thoi_diem_tra < v_thoi_diem_muon THEN
            RAISE EXCEPTION 'Thời điểm trả (%) không được nhỏ hơn thời điểm mượn (%) của phiếu %',
                p_thoi_diem_tra, v_thoi_diem_muon, v_ma_phieu
                USING ERRCODE = '23514';
        END IF;

        UPDATE loans
           SET thoi_diem_tra = p_thoi_diem_tra
         WHERE ma_phieu = v_ma_phieu;
    END LOOP;
END;
$$;
