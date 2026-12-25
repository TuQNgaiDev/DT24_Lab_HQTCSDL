-- Chạy qua run.sh, không chạy trên CSDL chính.
DO $$
BEGIN
    IF current_database() <> 'drop_table_lab' OR current_user <> 'tu_lab' THEN
        RAISE EXCEPTION 'Sai môi trường thử R6';
    END IF;
END $$;

-- Chỉ bắt đúng mã lỗi R6. Nếu xóa được hoặc gặp lỗi khác, dừng kiểm thử.
CREATE PROCEDURE public.thu_bi_chan(ma text)
LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        DROP TABLE public.drop_test_table;
        RAISE EXCEPTION '%: bảng bị xóa ngoài giờ', ma;
    EXCEPTION WHEN SQLSTATE 'P6001' THEN
        RAISE NOTICE '%: % (%)', ma, SQLERRM, SQLSTATE;
    END;
    IF (SELECT count(*) FROM public.drop_test_table) <> 2
       OR NOT EXISTS (SELECT FROM public.drop_test_table WHERE id = 1 AND ten = 'Hệ quản trị CSDL')
       OR NOT EXISTS (SELECT FROM public.drop_test_table WHERE id = 2 AND ten = 'Mạng máy tính') THEN
        RAISE EXCEPTION '%: dữ liệu đã thay đổi', ma;
    END IF;
    RAISE NOTICE '% PASS: giữ nguyên cả hai dòng', ma;
END $$;

CALL public.thu_bi_chan('TU01 lịch trống');
INSERT INTO public.maintenance_windows (bat_dau, ket_thuc) VALUES
    (now() + interval '10 min', now() + interval '20 min');
CALL public.thu_bi_chan('TU02 chưa đến giờ');
TABLE public.drop_test_table;
UPDATE public.maintenance_windows SET
    bat_dau = now() - interval '20 min', ket_thuc = now() - interval '10 min';
CALL public.thu_bi_chan('TU03 đã hết giờ');

-- Hai mốc cố định, dùng chung hàm kiểm tra thời gian với trigger.
DO $$
DECLARE
    a timestamptz := '2026-12-22 22:00+07';
    b timestamptz := '2026-12-22 23:00+07';
BEGIN
    UPDATE public.maintenance_windows SET bat_dau = a, ket_thuc = b;
    IF public.r6_trong_gio_bao_tri(a) IS NOT TRUE
       OR public.r6_trong_gio_bao_tri(b) IS NOT FALSE THEN
        RAISE EXCEPTION 'TU04 sai biên thời gian';
    END IF;
    RAISE NOTICE 'TU04 PASS: nhận 22 giờ, loại 23 giờ';
END $$;

UPDATE public.maintenance_windows SET
    bat_dau = now() - interval '5 min', ket_thuc = now() + interval '5 min';
SELECT clock_timestamp() AS gio_thu, bat_dau, ket_thuc FROM public.maintenance_windows;
BEGIN;
DROP TABLE public.drop_test_table;
DO $$
BEGIN
    IF to_regclass('public.drop_test_table') IS NOT NULL THEN
        RAISE EXCEPTION 'TU05 bảng chưa bị xóa';
    END IF;
END $$;
ROLLBACK;
DO $$
BEGIN
    IF (SELECT count(*) FROM public.drop_test_table) <> 2 THEN
        RAISE EXCEPTION 'TU05 không phục hồi đủ dữ liệu';
    END IF;
    IF EXISTS (SELECT FROM public.ddl_audit_log WHERE pha = 'sql_drop') THEN
        RAISE EXCEPTION 'TU05 nhật ký vẫn còn sau ROLLBACK';
    END IF;
    RAISE NOTICE 'TU05 PASS: ROLLBACK khôi phục bảng và hai dòng';
END $$;
TABLE public.drop_test_table;

DROP TABLE public.drop_test_table;
DO $$
BEGIN
    IF to_regclass('public.drop_test_table') IS NOT NULL THEN
        RAISE EXCEPTION 'TU06 bảng vẫn còn';
    END IF;
    IF (SELECT count(*) FROM public.ddl_audit_log
        WHERE pha = 'sql_drop' AND command_tag = 'DROP TABLE'
          AND doi_tuong = 'public.drop_test_table' AND nguoi_thuc_hien = current_user) <> 1 THEN
        RAISE EXCEPTION 'TU06 thiếu hoặc trùng nhật ký';
    END IF;
    RAISE NOTICE 'TU06 PASS: xóa thành công và ghi đúng một dòng sql_drop';
END $$;
