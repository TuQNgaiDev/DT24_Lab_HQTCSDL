-- DT24 | Gọi sau khi đã cài trigger trong tệp 06.
-- Tac gia: Nguyễn Đức Toàn
CREATE PROCEDURE sp_dang_ky(IN p_sv text, IN p_lop text,
    IN p_ghi_chu text DEFAULT NULL, INOUT p_ma_dk bigint DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_hp text;
BEGIN
    SELECT ma_hp INTO STRICT v_hp FROM course_classes WHERE ma_lop=p_lop;
    INSERT INTO registrations(ma_sv,ma_lop,ma_hp,ghi_chu)
    VALUES (p_sv,p_lop,v_hp,p_ghi_chu) RETURNING ma_dk INTO p_ma_dk;
EXCEPTION
    WHEN no_data_found THEN
        RAISE EXCEPTION 'Không tìm thấy lớp %',p_lop USING ERRCODE='23503';
    WHEN unique_violation THEN
        RAISE EXCEPTION 'Sinh viên % đã đăng ký học phần %',p_sv,v_hp USING ERRCODE='23505';
END $$;

-- Chuyển bằng một UPDATE. Nếu lớp đích không hợp lệ thì giữ nguyên lớp cũ.
-- Tac gia: Nguyễn Đức Toàn
CREATE PROCEDURE sp_chuyen_lop(IN p_ma_dk bigint, IN p_lop_moi text)
LANGUAGE plpgsql AS $$
DECLARE
    v_dk registrations%ROWTYPE;
BEGIN
    SELECT * INTO STRICT v_dk FROM registrations WHERE ma_dk=p_ma_dk FOR UPDATE;
    IF v_dk.huy_luc IS NOT NULL OR v_dk.ma_lop=p_lop_moi THEN
        RAISE EXCEPTION 'Đăng ký đã hủy hoặc lớp mới trùng lớp cũ' USING ERRCODE='22023';
    END IF;
    UPDATE registrations SET ma_lop=p_lop_moi WHERE ma_dk=p_ma_dk;
    EXCEPTION
    WHEN no_data_found THEN
        RAISE EXCEPTION 'Không tìm thấy đăng ký %', p_ma_dk
            USING ERRCODE = 'P0002';
END $$;

-- Hủy giữ lại lịch sử. Một mã sai làm hoàn tác toàn bộ lệnh CALL.
-- Tac gia: Nguyễn Đức Toàn
CREATE PROCEDURE sp_huy_dang_ky(IN p_ds bigint[])
LANGUAGE plpgsql AS $$
DECLARE
    v_id bigint;
BEGIN
    IF coalesce(cardinality(p_ds),0)=0 THEN
        RAISE EXCEPTION 'Cần ít nhất một mã đăng ký' USING ERRCODE='22023';
    END IF;
    FOREACH v_id IN ARRAY p_ds LOOP
        UPDATE registrations SET huy_luc=clock_timestamp()
        WHERE ma_dk=v_id AND huy_luc IS NULL;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Đăng ký % không tồn tại hoặc đã hủy',v_id USING ERRCODE='P0002';
        END IF;
    END LOOP;
END $$;
