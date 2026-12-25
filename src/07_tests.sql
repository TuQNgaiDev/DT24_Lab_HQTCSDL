-- DT24 | Tổng hợp kiểm thử: Nguyễn Triệu Phúc Uy. Chạy bằng psql sau 01–06.
-- Chạy trên CSDL thực hành. Lưu đầu ra psql để đối chiếu mã ca và kết quả.
-- Mỗi đối tượng cần cả ca hợp lệ và vi phạm. Cảnh báo CHỜ GHÉP không tính là đạt.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL TIME ZONE 'Asia/Ho_Chi_Minh';

-- ================================================================
-- HẬU | R1: dữ liệu seed và trigger BEFORE INSERT cấp thiết bị
-- Chạy sau 01_schema.sql, 02_data.sql và phần trigger Hậu trong 06.
-- Các khối DO tự RAISE EXCEPTION nếu kết quả không đúng kỳ vọng.
-- ================================================================

-- Hai lượt mượn cùng máy có thể nối tiếp nhau, không được chồng thời gian.
DO $$
BEGIN
    IF EXISTS (
        SELECT FROM loans a JOIN loans b
          ON a.ma_thiet_bi = b.ma_thiet_bi AND a.ma_phieu < b.ma_phieu
        WHERE tstzrange(a.thoi_diem_muon, a.thoi_diem_tra, '[)')
           && tstzrange(b.thoi_diem_muon, b.thoi_diem_tra, '[)')
    ) THEN
        RAISE EXCEPTION 'H-R1-07 FAIL: lịch sử mượn bị chồng thời gian';
    END IF;
    RAISE NOTICE 'H-R1-07 PASS: không có lượt mượn chồng thời gian';
END $$;

-- H-R1-01: số lượng seed, thiết bị mẫu và phiếu nối đúng người/máy.
DO $$
DECLARE
    v_thiet_bi integer;
    v_phieu integer;
BEGIN
    SELECT count(*) INTO v_thiet_bi FROM equipment;
    SELECT count(*) INTO v_phieu FROM loans;
    IF v_thiet_bi < 20 OR v_phieu < 200 THEN
        RAISE EXCEPTION 'Seed không đủ: % thiết bị, % phiếu', v_thiet_bi, v_phieu;
    END IF;
    IF NOT EXISTS (
        SELECT 1
          FROM loans l
          JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
          JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
         WHERE l.ma_phieu = 196 AND b.ma_nguoi_muon = 'NM01'
           AND e.ma_thiet_bi = 'TB01' AND l.thoi_diem_tra IS NULL
    ) THEN
        RAISE EXCEPTION 'Phiếu mẫu 196 không nối NM01 với TB01 như kỳ vọng';
    END IF;
    RAISE NOTICE 'H-R1-01 PASS: % thiết bị, % phiếu; phiếu 196 là NM01/TB01', v_thiet_bi, v_phieu;
END;
$$;

-- H-R1-02: TB08 đang hoạt động và rảnh, thêm phiếu đang mở (thoi_diem_tra IS NULL) thành công.
-- Kiểm tra phiếu nối đúng người mượn/thiết bị rồi hoàn tác subtransaction để giữ nguyên dữ liệu
-- mẫu và không tạo bản ghi rác trong loan_deletion_log khi có trigger AFTER DELETE.
DO $$
DECLARE
    v_ma_phieu bigint;
    v_ho_ten borrowers.ho_ten%TYPE;
    v_ten_tb equipment.ten_thiet_bi%TYPE;
    v_muon timestamptz := clock_timestamp();
BEGIN
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
        VALUES ('NM01', 'TB08', v_muon, v_muon + interval '3 days', NULL, 'Test H-R1-02')
        RETURNING ma_phieu INTO v_ma_phieu;

        SELECT b.ho_ten, e.ten_thiet_bi
          INTO v_ho_ten, v_ten_tb
          FROM loans l
          JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
          JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
         WHERE l.ma_phieu = v_ma_phieu
           AND l.thoi_diem_tra IS NULL;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'H-R1-02 FAIL: phiếu hợp lệ không được lưu hoặc không nối đúng người/máy';
        END IF;

        RAISE EXCEPTION '__H_R1_02_ROLLBACK__' USING ERRCODE = 'P0001';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> '__H_R1_02_ROLLBACK__' THEN
            RAISE;
        END IF;
    END;

    IF EXISTS (SELECT 1 FROM loans WHERE ma_phieu = v_ma_phieu) THEN
        RAISE EXCEPTION 'H-R1-02 FAIL: phiếu thử % chưa được hoàn tác', v_ma_phieu;
    END IF;
    RAISE NOTICE 'H-R1-02 PASS: thiết bị TB08 được cấp mở cho % (%), phiếu thử % đã hoàn tác sạch',
        v_ho_ten, v_ten_tb, v_ma_phieu;
END;
$$;

-- H-R1-03: TB02 ngừng sử dụng; trigger phải chặn trước khi ghi phiếu.
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans WHERE ma_thiet_bi = 'TB02';
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB02', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-03 FAIL: trigger đã cho mượn TB02';
    EXCEPTION WHEN check_violation THEN
        NULL; -- SQLSTATE 23514 là lỗi dự kiến từ trigger Hậu.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans WHERE ma_thiet_bi = 'TB02';
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-03 FAIL: số phiếu TB02 đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-03 PASS: TB02 bị từ chối (23514), số phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-R1-04: TB01 đang có phiếu 196 chưa trả; chỉ mục duy nhất chặn lượt mượn trùng.
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans WHERE ma_thiet_bi = 'TB01';
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM02', 'TB01', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-04 FAIL: thiết bị đang bận lại được cấp';
    EXCEPTION WHEN unique_violation THEN
        NULL; -- SQLSTATE 23505 là lỗi dự kiến từ chỉ mục một phiếu mở.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans WHERE ma_thiet_bi = 'TB01';
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-04 FAIL: số phiếu TB01 đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-04 PASS: TB01 đang bận bị từ chối (23505), số phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-R1-05: TB03 đang bảo trì; trigger phải chặn trước khi ghi phiếu (23514).
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans WHERE ma_thiet_bi = 'TB03';
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB03', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-05 FAIL: trigger đã cho mượn TB03 đang bảo trì';
    EXCEPTION WHEN check_violation THEN
        NULL; -- SQLSTATE 23514 là lỗi dự kiến từ trigger Hậu.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans WHERE ma_thiet_bi = 'TB03';
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-05 FAIL: số phiếu TB03 đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-05 PASS: TB03 bảo trì bị từ chối (23514), số phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-R1-06: Thiết bị không tồn tại (TB99); trigger phát lỗi 23503 và không tạo phiếu.
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans;
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB99', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-06 FAIL: cho mượn thiết bị không tồn tại TB99';
    EXCEPTION WHEN foreign_key_violation THEN
        NULL; -- SQLSTATE 23503 là lỗi dự kiến từ trigger Hậu.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans;
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-06 FAIL: tổng số phiếu đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-06 PASS: thiết bị TB99 không tồn tại bị từ chối (23503), tổng phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-CK-01: Kiểm tra ràng buộc CHECK trên loans và maintenance_windows (01_schema.sql).
DO $$
DECLARE
    v_muon timestamptz := clock_timestamp();
BEGIN
    -- han_tra <= thoi_diem_muon vi phạm ck_loans_han_tra
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB08', v_muon, v_muon);
        RAISE EXCEPTION 'H-CK-01 FAIL: không chặn han_tra <= thoi_diem_muon';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    -- thoi_diem_tra < thoi_diem_muon vi phạm ck_loans_thoi_diem_tra
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra)
        VALUES ('NM01', 'TB08', v_muon, v_muon + interval '1 day', v_muon - interval '1 hour');
        RAISE EXCEPTION 'H-CK-01 FAIL: không chặn thoi_diem_tra < thoi_diem_muon';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    -- bat_dau >= ket_thuc vi phạm ck_maintenance_windows_thoi_gian
    BEGIN
        INSERT INTO maintenance_windows (bat_dau, ket_thuc, mo_ta)
        VALUES (v_muon, v_muon, 'Cửa sổ sai');
        RAISE EXCEPTION 'H-CK-01 FAIL: không chặn bat_dau >= ket_thuc';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    RAISE NOTICE 'H-CK-01 PASS: các ràng buộc CHECK trên loans và maintenance_windows hoạt động đúng (23514)';
END;
$$;

-- ================================================================
-- TRANG | Hàm nghiệp vụ (05), truy vấn và khung nhìn (03)
-- Chạy sau 01, 02, 03, 05. Mỗi khối tự RAISE EXCEPTION nếu sai kỳ vọng.
-- ================================================================

-- T-F1-01 | fn_so_ngay_qua_han | hợp lệ: hạn 15/12, kiểm tra 17/12, chưa trả => 2
DO $$
BEGIN
    IF fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-17') <> 2 THEN
        RAISE EXCEPTION 'T-F1-01 FAIL';
    END IF;
    RAISE NOTICE 'T-F1-01 PASS: quá hạn 2 ngày';
END;
$$;

-- T-F1-02 | biên: đúng hạn => 0; chưa tới hạn => 0; trả muộn 3 ngày => 3
DO $$
BEGIN
    IF fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-15') <> 0
       OR fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-10') <> 0
       OR fn_so_ngay_qua_han(DATE '2025-12-15', DATE '2025-12-18', NULL) <> 3 THEN
        RAISE EXCEPTION 'T-F1-02 FAIL';
    END IF;
    RAISE NOTICE 'T-F1-02 PASS: các ca biên 0, 0, 3';
END;
$$;

-- T-F1-03 | vi phạm: hạn trả NULL phải báo 22004
DO $$
BEGIN
    BEGIN
        PERFORM fn_so_ngay_qua_han(NULL, NULL, DATE '2025-12-17');
        RAISE EXCEPTION 'T-F1-03 FAIL: không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'T-F1-03 PASS: hạn NULL bị từ chối (22004)';
    END;
END;
$$;

-- T-F2-01 | fn_ds_phieu_qua_han | hợp lệ: 5 phiếu mở đều quá hạn, đối chiếu với 03 (Q5)
DO $$
DECLARE
    v_ham integer;
    v_q5 integer;
BEGIN
    SELECT count(*) INTO v_ham FROM fn_ds_phieu_qua_han();
    SELECT count(*) INTO v_q5 FROM loans WHERE thoi_diem_tra IS NULL AND han_tra::date < CURRENT_DATE;
    IF v_ham <> 5 OR v_ham <> v_q5 THEN
        RAISE EXCEPTION 'T-F2-01 FAIL: hàm % dòng, truy vấn đối chiếu % dòng', v_ham, v_q5;
    END IF;
    RAISE NOTICE 'T-F2-01 PASS: 5 phiếu quá hạn';
END;
$$;

-- T-F2-02 | ngày rất xa trong quá khứ => rỗng; ngày NULL => lỗi 22004
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM fn_ds_phieu_qua_han(DATE '2000-01-01')) THEN
        RAISE EXCEPTION 'T-F2-02 FAIL: danh sách phải rỗng';
    END IF;
    BEGIN
        PERFORM * FROM fn_ds_phieu_qua_han(NULL);
        RAISE EXCEPTION 'T-F2-02 FAIL: ngày NULL không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'T-F2-02 PASS: rỗng khi ngày cũ, NULL bị từ chối (22004)';
    END;
END;
$$;

-- T-F2-03 | Kiểm tra ngày đến hạn theo giờ Việt Nam. Không giữ lại phiếu thử.
SAVEPOINT trang_han_hom_nay;
DO $$
DECLARE
    v_phieu bigint;
BEGIN
    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
    VALUES ('NM06', 'TB08', CURRENT_DATE - 1, CURRENT_DATE)
    RETURNING ma_phieu INTO v_phieu;

    IF EXISTS (SELECT FROM fn_ds_phieu_qua_han() WHERE ma_phieu = v_phieu)
       OR EXISTS (SELECT FROM loans WHERE ma_phieu = v_phieu
                  AND thoi_diem_tra IS NULL AND han_tra::date < CURRENT_DATE)
       OR fn_so_ngay_qua_han(CURRENT_DATE, NULL, CURRENT_DATE) IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'T-F2-03 FAIL: tính trễ ngay trong ngày đến hạn';
    END IF;
    IF NOT EXISTS (SELECT FROM fn_ds_phieu_qua_han(CURRENT_DATE + 1)
                   WHERE ma_phieu = v_phieu AND so_ngay_qua_han = 1) THEN
        RAISE EXCEPTION 'T-F2-03 FAIL: sang ngày kế tiếp phải trễ một ngày';
    END IF;
    RAISE NOTICE 'T-F2-03 PASS: hôm nay đúng hạn, ngày mai trễ 1 ngày';
END;
$$;
ROLLBACK TO trang_han_hom_nay;
RELEASE SAVEPOINT trang_han_hom_nay;

-- T-F3-01 | fn_thong_ke_nhom_thiet_bi | hợp lệ: tổng 200 lượt, 5 đang mượn, 5 nhóm
DO $$
DECLARE
    v_nhom integer;
    v_luot bigint;
    v_dang bigint;
    v_mv bigint;
BEGIN
    SELECT count(*), sum(so_luot_muon), sum(so_dang_muon)
      INTO v_nhom, v_luot, v_dang
      FROM fn_thong_ke_nhom_thiet_bi(DATE '2000-01-01', DATE '2100-01-01');
    SELECT sum(so_luot_muon) INTO v_mv FROM mv_luot_muon_theo_nhom;
    IF v_nhom <> 5 OR v_luot <> 200 OR v_dang <> 5 OR v_luot <> v_mv THEN
        RAISE EXCEPTION 'T-F3-01 FAIL: % nhóm, % lượt, % đang mượn, mv=%',
            v_nhom, v_luot, v_dang, v_mv;
    END IF;
    RAISE NOTICE 'T-F3-01 PASS: 5 nhóm, 200 lượt, 5 đang mượn, khớp materialized view';
END;
$$;

-- T-F3-02 | khoảng không có phiếu => 5 nhóm toàn 0; ngày đầu > ngày cuối => 22023
DO $$
DECLARE
    v_tong bigint;
BEGIN
    SELECT sum(so_luot_muon) INTO v_tong
      FROM fn_thong_ke_nhom_thiet_bi(DATE '2090-01-01', DATE '2100-01-01');
    IF v_tong <> 0 THEN
        RAISE EXCEPTION 'T-F3-02 FAIL: tổng phải bằng 0, nhận %', v_tong;
    END IF;
    BEGIN
        PERFORM * FROM fn_thong_ke_nhom_thiet_bi(DATE '2025-01-01', DATE '2024-01-01');
        RAISE EXCEPTION 'T-F3-02 FAIL: khoảng ngày ngược không báo lỗi';
    EXCEPTION WHEN invalid_parameter_value THEN
        RAISE NOTICE 'T-F3-02 PASS: khoảng rỗng cho 0, khoảng ngược bị từ chối (22023)';
    END;
END;
$$;

-- T-V-01 | v_phieu_muon_chi_tiet: 200 dòng, 5 dòng 'Đang mượn'
DO $$
DECLARE
    v_tong integer;
    v_mo integer;
BEGIN
    SELECT count(*), count(*) FILTER (WHERE trang_thai = 'Đang mượn')
      INTO v_tong, v_mo FROM v_phieu_muon_chi_tiet;
    IF v_tong <> 200 OR v_mo <> 5 THEN
        RAISE EXCEPTION 'T-V-01 FAIL: % dòng, % đang mượn', v_tong, v_mo;
    END IF;
    RAISE NOTICE 'T-V-01 PASS: view 200 dòng, 5 đang mượn';
END;
$$;

-- T-MV-01 | materialized view chỉ đổi sau REFRESH (200 -> 200 -> 201), rồi dọn dữ liệu thử
DO $$
DECLARE
    v_truoc bigint;
    v_chua bigint;
    v_sau bigint;
    v_ma_phieu bigint;
BEGIN
    SELECT sum(so_luot_muon) INTO v_truoc FROM mv_luot_muon_theo_nhom;
    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
    VALUES ('NM06', 'TB08', now() - interval '2 days', now() - interval '1 day',
            now() - interval '1 day', 'Test T-MV-01')
    RETURNING ma_phieu INTO v_ma_phieu;
    SELECT sum(so_luot_muon) INTO v_chua FROM mv_luot_muon_theo_nhom;
    REFRESH MATERIALIZED VIEW mv_luot_muon_theo_nhom;
    SELECT sum(so_luot_muon) INTO v_sau FROM mv_luot_muon_theo_nhom;
    DELETE FROM loans WHERE ma_phieu = v_ma_phieu;
    REFRESH MATERIALIZED VIEW mv_luot_muon_theo_nhom;
    IF v_truoc <> 200 OR v_chua <> 200 OR v_sau <> 201 THEN
        RAISE EXCEPTION 'T-MV-01 FAIL: % -> % -> %', v_truoc, v_chua, v_sau;
    END IF;
    RAISE NOTICE 'T-MV-01 PASS: 200 -> 200 -> 201, đã dọn và refresh lại';
END;
$$;

-- R2–R3 | Thử trên hai máy rảnh, hoàn tác toàn bộ phiếu thử.
SAVEPOINT thu_muon_tra;
DO $$
DECLARE
    a bigint;
    b bigint;
    han_cu timestamptz;
    luc_tra timestamptz;
BEGIN
    CALL sp_lap_phieu_muon('NM01', 'TB08', p_ma_phieu => a);
    SELECT han_tra INTO STRICT han_cu FROM loans WHERE ma_phieu = a
        AND ma_thiet_bi = 'TB08' AND thoi_diem_tra IS NULL
        AND han_tra = thoi_diem_muon + interval '7 days';
    RAISE NOTICE 'R2-01 PASS: lập phiếu 7 ngày';
    BEGIN
        CALL sp_lap_phieu_muon('NM02', 'TB08', 3, NULL, b);
        RAISE EXCEPTION 'R2-02: cho phép mượn trùng';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'R2-02 PASS: chặn mượn trùng';
    END;
    CALL sp_gia_han_phieu(a, 3);
    IF NOT EXISTS (SELECT FROM loans WHERE ma_phieu=a AND han_tra=han_cu+interval '3 days'
                   AND thoi_diem_tra IS NULL) THEN RAISE EXCEPTION 'R3-01'; END IF;
    RAISE NOTICE 'R3-01 PASS: gia hạn thêm 3 ngày';
    UPDATE loans SET ghi_chu='Thử R3' WHERE ma_phieu=a;
    IF NOT FOUND THEN RAISE EXCEPTION 'R3-02'; END IF;
    RAISE NOTICE 'R3-02 PASS: cho phép sửa ghi chú';
    BEGIN
        UPDATE loans SET ma_thiet_bi='TB09' WHERE ma_phieu=a;
        RAISE EXCEPTION 'R3-03: cho phép đổi thiết bị';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'R3-03 PASS: chặn đổi thiết bị';
    END;
    CALL sp_lap_phieu_muon('NM02', 'TB09', 3, NULL, b);
    BEGIN
        CALL sp_tra_thiet_bi(ARRAY[a], NULL);
        RAISE EXCEPTION 'R3-04: chấp nhận thời điểm NULL';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'R3-04 PASS: chặn thời điểm trả NULL';
    END;
    BEGIN
        CALL sp_tra_thiet_bi(ARRAY[a,b], clock_timestamp() + interval '1 day');
        RAISE EXCEPTION 'R3-09: cho phép trả trong tương lai';
    EXCEPTION WHEN invalid_parameter_value THEN
        RAISE NOTICE 'R3-09 PASS: thủ tục từ chối trả trong tương lai';
    END;
    BEGIN
        UPDATE loans SET thoi_diem_tra = clock_timestamp() + interval '1 day' WHERE ma_phieu=a;
        RAISE EXCEPTION 'R3-10: UPDATE ghi ngày trả trong tương lai';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'R3-10 PASS: chặn UPDATE ngày trả tương lai';
    END;
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, han_tra, thoi_diem_tra)
        VALUES ('NM01','TB10',clock_timestamp()+interval '7 days',clock_timestamp()+interval '1 day');
        RAISE EXCEPTION 'R3-11: INSERT ghi ngày trả trong tương lai';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'R3-11 PASS: chặn INSERT ngày trả tương lai';
    END;
    BEGIN
        CALL sp_tra_thiet_bi(ARRAY[a,-1]);
        RAISE EXCEPTION 'R3-12: chấp nhận mã phiếu không tồn tại';
    EXCEPTION WHEN no_data_found THEN
        IF EXISTS (SELECT FROM loans WHERE ma_phieu IN (a,b) AND thoi_diem_tra IS NOT NULL)
            THEN RAISE EXCEPTION 'R3-12: trả dở dang'; END IF;
        RAISE NOTICE 'R3-12 PASS: lỗi ở phiếu sau hoàn tác cả lượt trả';
    END;
    luc_tra := clock_timestamp();
    CALL sp_tra_thiet_bi(ARRAY[a,b], luc_tra);
    IF (SELECT count(*) FROM loans WHERE ma_phieu IN (a,b) AND thoi_diem_tra=luc_tra) <> 2
        THEN RAISE EXCEPTION 'R3-05'; END IF;
    RAISE NOTICE 'R3-05 PASS: trả hai phiếu';
    BEGIN
        CALL sp_tra_thiet_bi(ARRAY[a]);
        RAISE EXCEPTION 'R3-06: cho trả lại';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'R3-06 PASS: chặn trả lặp';
    END;
    BEGIN
        CALL sp_gia_han_phieu(a, 1);
        RAISE EXCEPTION 'R3-07: cho gia hạn sau trả';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'R3-07 PASS: chặn gia hạn sau trả';
    END;
    BEGIN
        UPDATE loans SET thoi_diem_tra=NULL WHERE ma_phieu=a;
        RAISE EXCEPTION 'R3-08: cho mở lại phiếu';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'R3-08 PASS: chặn mở lại phiếu đã trả';
    END;
END $$;
ROLLBACK TO thu_muon_tra;
RELEASE SAVEPOINT thu_muon_tra;

-- U-R4-01, U-R4-02 | Nguyễn Triệu Phúc Uy | AFTER DELETE trên loans.
-- Tạo phiếu thử riêng, giữ nguyên 200 phiếu mẫu và hoàn tác cả nhật ký thử.
DO $$
DECLARE
    v_da_tra loans%ROWTYPE;
    v_dang_muon loans%ROWTYPE;
BEGIN
    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra)
    VALUES ('NM01', 'TB08', now() - interval '2 days', now() + interval '1 day', now())
    RETURNING * INTO v_da_tra;
    DELETE FROM loans WHERE ma_phieu = v_da_tra.ma_phieu;
    IF EXISTS (SELECT FROM loans WHERE ma_phieu = v_da_tra.ma_phieu)
       OR (SELECT count(*) FROM loan_deletion_log WHERE ma_phieu = v_da_tra.ma_phieu) <> 1
       OR NOT EXISTS (
           SELECT FROM loan_deletion_log
           WHERE ma_phieu = v_da_tra.ma_phieu AND anh_chup = to_jsonb(v_da_tra)
             AND nguoi_xoa = current_user AND thoi_diem_xoa >= transaction_timestamp()
       ) THEN
        RAISE EXCEPTION 'U-R4-01 FAIL: sai phiếu hoặc bản chụp sau khi xóa';
    END IF;
    RAISE NOTICE 'U-R4-01 PASS: phiếu % đã xóa, đúng 1 bản chụp OLD, người xóa %',
        v_da_tra.ma_phieu, current_user;

    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, han_tra)
    VALUES ('NM01', 'TB08', now() + interval '1 day') RETURNING * INTO v_dang_muon;
    BEGIN
        DELETE FROM loans WHERE ma_phieu = v_dang_muon.ma_phieu;
        RAISE EXCEPTION 'U-R4-02 FAIL: xóa được phiếu đang mượn';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'U-R4-02 [%] %', SQLSTATE, SQLERRM;
    END;
    IF NOT EXISTS (SELECT FROM loans l WHERE l.ma_phieu = v_dang_muon.ma_phieu
                   AND to_jsonb(l) = to_jsonb(v_dang_muon))
       OR EXISTS (SELECT FROM loan_deletion_log WHERE ma_phieu = v_dang_muon.ma_phieu) THEN
        RAISE EXCEPTION 'U-R4-02 FAIL: phiếu thay đổi hoặc xuất hiện nhật ký xóa';
    END IF;
    RAISE NOTICE 'U-R4-02 PASS: phiếu % còn nguyên, không ghi nhật ký xóa', v_dang_muon.ma_phieu;
END;
$$;
ROLLBACK;

-- U-R5-01 | Nguyễn Triệu Phúc Uy | Mỗi mã là một lệnh psql gửi riêng.
-- Tạo schema mới để không đụng bảng có sẵn. Giữ log D01–D10 sau COMMIT.
BEGIN;
SET LOCAL TIME ZONE 'Asia/Ho_Chi_Minh';
CREATE SCHEMA dt24_uy;
/* D01 */ CREATE TABLE dt24_uy.drop_test_table (id integer PRIMARY KEY);
/* D02 */ CREATE TABLE dt24_uy.may (id integer);
/* D03 */ CREATE TABLE dt24_uy.nhom (id integer);
/* D04 */ CREATE TABLE dt24_uy.nguoi (id integer);
/* D05 */ ALTER TABLE dt24_uy.drop_test_table ADD COLUMN ghi_chu text;
/* D06 */ ALTER TABLE dt24_uy.may ADD COLUMN ten_may text;
/* D07 */ ALTER TABLE dt24_uy.nhom ADD COLUMN ten_nhom text;
/* D08 */ ALTER TABLE dt24_uy.nguoi ADD COLUMN ho_ten text;
INSERT INTO dt24_uy.drop_test_table VALUES (24, 'DT24');

-- U-R5-02 | Cột đã tồn tại, không được phát sinh nhật ký thành công.
DO $$
DECLARE
    v_truoc bigint;
BEGIN
    SELECT count(*) INTO v_truoc FROM ddl_audit_log WHERE transaction_id = txid_current();
    BEGIN
        ALTER TABLE dt24_uy.drop_test_table ADD COLUMN ghi_chu text;
        RAISE EXCEPTION 'U-R5-02 FAIL: thêm được cột trùng tên';
    EXCEPTION WHEN duplicate_column THEN
        RAISE NOTICE 'U-R5-02 [%] %', SQLSTATE, SQLERRM;
    END;
    IF (SELECT count(*) FROM ddl_audit_log WHERE transaction_id = txid_current()) <> v_truoc THEN
        RAISE EXCEPTION 'U-R5-02 FAIL: lệnh lỗi vẫn sinh nhật ký';
    END IF;
    RAISE NOTICE 'U-R5-02 PASS: số dòng nhật ký giữ nguyên ở %', v_truoc;
END;
$$;

-- U-R5-03 | Kiểm tra log trước và sau khi hoàn tác một DDL thành công.
SAVEPOINT truoc_alter;
/* U-R5-03 */ ALTER TABLE dt24_uy.may ADD COLUMN cot_tam integer;
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM ddl_audit_log WHERE transaction_id = txid_current()
                   AND pha = 'ddl_command_end' AND command LIKE '/* U-R5-03 */ ALTER TABLE%') THEN
        RAISE EXCEPTION 'U-R5-03 FAIL: thiếu nhật ký trước ROLLBACK';
    END IF;
END;
$$;
ROLLBACK TO truoc_alter;
DO $$
BEGIN
    IF EXISTS (SELECT FROM ddl_audit_log WHERE transaction_id = txid_current()
               AND command LIKE '/* U-R5-03 */%')
       OR EXISTS (SELECT FROM information_schema.columns WHERE table_schema = 'dt24_uy'
                  AND table_name = 'may' AND column_name = 'cot_tam') THEN
        RAISE EXCEPTION 'U-R5-03 FAIL: còn cột hoặc nhật ký sau ROLLBACK';
    END IF;
    RAISE NOTICE 'U-R5-03 PASS: ROLLBACK đã hủy cả cột tạm và nhật ký';
END;
$$;

-- R6 | Tú và Uy | Thiếu trigger phải làm ca thử thất bại.
SAVEPOINT truoc_thu_chan;
-- Cô lập lịch của ca thử trong giao dịch. Khôi phục trước D09.
DELETE FROM maintenance_windows;
DO $$
DECLARE
    v_ca text;
    v_moc timestamptz := clock_timestamp();
    v_bat_dau timestamptz;
    v_ket_thuc timestamptz;
    v_du_lieu text;
BEGIN
    FOR v_ca, v_bat_dau, v_ket_thuc IN VALUES
        ('DDL-R6-01', v_moc + interval '1 hour', v_moc + interval '2 hours'),
        ('DDL-R6-02', v_moc - interval '2 hours', v_moc - interval '1 hour')
    LOOP
        INSERT INTO maintenance_windows (bat_dau, ket_thuc) VALUES (v_bat_dau, v_ket_thuc);
        BEGIN
            DROP TABLE dt24_uy.drop_test_table;
            RAISE EXCEPTION '% FAIL: xóa được bảng ngoài giờ', v_ca;
        EXCEPTION WHEN SQLSTATE 'P6001' THEN
            RAISE NOTICE '% | % | [%, %) | [%] %', v_ca, clock_timestamp(),
                v_bat_dau, v_ket_thuc, SQLSTATE, SQLERRM;
        END;
        SELECT ghi_chu INTO STRICT v_du_lieu FROM dt24_uy.drop_test_table WHERE id = 24;
        IF v_du_lieu IS DISTINCT FROM 'DT24' OR (SELECT count(*) FROM dt24_uy.drop_test_table) <> 1
           OR EXISTS (SELECT FROM ddl_audit_log WHERE transaction_id = txid_current()
                      AND command_tag = 'DROP TABLE') THEN
            RAISE EXCEPTION '% FAIL: dữ liệu thay đổi hoặc xuất hiện log DROP', v_ca;
        END IF;
        RAISE NOTICE '% PASS: còn đúng 1 dòng (24, %)', v_ca, v_du_lieu;
        DELETE FROM maintenance_windows WHERE bat_dau = v_bat_dau AND ket_thuc = v_ket_thuc;
    END LOOP;
END;
$$;
SELECT current_user, id, ghi_chu FROM dt24_uy.drop_test_table;
ROLLBACK TO truoc_thu_chan;
-- Một cửa sổ riêng theo đồng hồ CSDL. Chỉ xóa dòng vừa tạo sau khi thử.
INSERT INTO maintenance_windows (bat_dau, ket_thuc, mo_ta)
VALUES (now() - interval '5 minutes', clock_timestamp() + interval '5 minutes', 'DT24 D09–D10')
RETURNING ma_cua_so AS cua_so_thu
\gset
SELECT current_user, clock_timestamp() AS gio_csdl, bat_dau, ket_thuc
FROM maintenance_windows WHERE ma_cua_so = :cua_so_thu;
/* D09 */ DROP TABLE dt24_uy.drop_test_table;
/* D10 */ DROP TABLE dt24_uy.may, dt24_uy.nhom, dt24_uy.nguoi;
DELETE FROM maintenance_windows WHERE ma_cua_so = :cua_so_thu;

-- Đối chiếu từng câu trong giao dịch này. D01 còn tạo chỉ mục cho khóa chính.
DO $$
DECLARE
    v_thieu text;
BEGIN
    WITH ky_vong (ma, tag, bang) AS (VALUES
        ('D01', 'CREATE TABLE', 'drop_test_table'), ('D02', 'CREATE TABLE', 'may'),
        ('D03', 'CREATE TABLE', 'nhom'),            ('D04', 'CREATE TABLE', 'nguoi'),
        ('D05', 'ALTER TABLE', 'drop_test_table'),  ('D06', 'ALTER TABLE', 'may'),
        ('D07', 'ALTER TABLE', 'nhom'),             ('D08', 'ALTER TABLE', 'nguoi'),
        ('D09', 'DROP TABLE', 'drop_test_table'),   ('D10', 'DROP TABLE', 'may')
    )
    SELECT string_agg(k.ma, ', ' ORDER BY k.ma) INTO v_thieu FROM ky_vong k
    WHERE NOT EXISTS (
        SELECT FROM ddl_audit_log l
        WHERE l.transaction_id = txid_current() AND l.nguoi_thuc_hien = current_user
          AND l.pha = 'ddl_command_end' AND l.command_tag = k.tag
          AND l.thoi_diem >= transaction_timestamp()
          AND starts_with(l.command, '/* ' || k.ma || ' */ ' || k.tag || ' dt24_uy.' || k.bang)
          AND (k.tag = 'DROP TABLE' OR (l.doi_tuong = 'dt24_uy.' || k.bang
               AND l.schema_name = 'dt24_uy' AND l.object_type = 'table'))
    );
    IF v_thieu IS NOT NULL THEN
        RAISE EXCEPTION 'U-R5-01 FAIL: thiếu hoặc sai nhật ký %', v_thieu;
    END IF;
    RAISE NOTICE 'U-R5-01 PASS: 10 lệnh D01–D10 khớp nhật ký ddl_command_end';

    IF EXISTS (
        SELECT FROM (VALUES ('dt24_uy.drop_test_table'), ('dt24_uy.may'),
                            ('dt24_uy.nhom'), ('dt24_uy.nguoi')) AS d(bang)
        WHERE to_regclass(d.bang) IS NOT NULL OR NOT EXISTS (
            SELECT FROM ddl_audit_log WHERE transaction_id = txid_current() AND pha = 'sql_drop'
              AND command_tag = 'DROP TABLE' AND doi_tuong = d.bang
              AND nguoi_thuc_hien = current_user
        )
    ) THEN
        RAISE EXCEPTION 'DDL-R6-03 FAIL: bảng còn tồn tại hoặc thiếu nhật ký sql_drop';
    END IF;
    RAISE NOTICE 'DDL-R6-03 PASS: trong giờ xóa được bảng, có nhật ký sql_drop';
END;
$$;
SELECT ma_nhat_ky, thoi_diem, nguoi_thuc_hien, command_tag, pha, doi_tuong, command
FROM ddl_audit_log
WHERE transaction_id = txid_current() AND (command LIKE '/* D%' OR pha = 'sql_drop')
ORDER BY ma_nhat_ky;
DROP SCHEMA dt24_uy;
COMMIT;
