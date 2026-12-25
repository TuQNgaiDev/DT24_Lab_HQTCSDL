-- Chạy bằng psql trên bản thực hành riêng vừa nạp. Cuối buổi hoàn tác dữ liệu demo.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL TIME ZONE 'Asia/Ho_Chi_Minh';
DO $$
BEGIN
    IF current_database() NOT IN ('course_registration','course_registration_restore')
       OR fn_so_cho_trong('HP01-A')<>1 OR fn_tong_tin_chi('SV41')<>0 THEN
        RAISE EXCEPTION 'Cần CSDL course_registration hoặc course_registration_restore với dữ liệu mẫu ban đầu';
    END IF;
END $$;
\echo '1. HP01-A còn một chỗ. SV41 đăng ký học phần Hệ quản trị CSDL.'
SELECT ma_lop, si_so_toi_da, fn_so_cho_trong(ma_lop) AS con_lai FROM course_classes WHERE ma_hp='HP01';
CALL sp_dang_ky('SV41','HP01-A')
\gset
SELECT :p_ma_dk AS ma_dk,fn_tong_tin_chi('SV41') AS tin_chi,fn_so_cho_trong('HP01-A') AS con_lai;
DO $$
DECLARE v_id bigint;
BEGIN
    CALL sp_dang_ky('SV42','HP01-A',p_ma_dk=>v_id);
    RAISE EXCEPTION 'Không chặn lớp đầy';
EXCEPTION WHEN check_violation THEN RAISE NOTICE 'Từ chối: %',SQLERRM;
END $$;
\echo '2. Chuyển lớp, sau đó hủy. Bản ghi vẫn còn.'
CALL sp_chuyen_lop(:p_ma_dk,'HP01-B');
SELECT * FROM v_dang_ky_hien_tai WHERE ma_sv='SV41';
CALL sp_huy_dang_ky(ARRAY[:p_ma_dk]::bigint[]);
SELECT ma_dk,ma_lop,huy_luc,fn_tong_tin_chi('SV41') AS tin_chi FROM registrations WHERE ma_dk=:p_ma_dk;
\echo '3. Xóa riêng dòng đã hủy. Trigger trên bảng giữ bản chụp.'
DELETE FROM registrations WHERE ma_dk=:p_ma_dk;
SELECT ma_dk,anh_chup,nguoi_xoa FROM registration_deletion_log WHERE ma_dk=:p_ma_dk;
\echo '4. Tạo và sửa bảng thử. Xem nhật ký DDL.'
CREATE SCHEMA dt24_demo;
CREATE TABLE dt24_demo.dang_ky_thu (ma_sv text);
ALTER TABLE dt24_demo.dang_ky_thu ADD COLUMN ma_lop text;
INSERT INTO dt24_demo.dang_ky_thu VALUES ('SV41','HP01-A');
SELECT nguoi_thuc_hien,command_tag,doi_tuong FROM ddl_audit_log WHERE transaction_id=txid_current() ORDER BY ma_nhat_ky;
\echo '5. Ngoài giờ, lệnh xóa bảng bị từ chối.'
DELETE FROM maintenance_windows;
DO $$
BEGIN
    DROP TABLE dt24_demo.dang_ky_thu;
    RAISE EXCEPTION 'Thiếu cơ chế chặn R6';
EXCEPTION WHEN SQLSTATE 'P6001' THEN RAISE NOTICE '[%] %',SQLSTATE,SQLERRM;
END $$;
TABLE dt24_demo.dang_ky_thu;
\echo '6. Trong giờ, chạy lại cùng lệnh rồi xem log.'
INSERT INTO maintenance_windows(bat_dau,ket_thuc)
VALUES (clock_timestamp()-interval '1 minute',clock_timestamp()+interval '5 minutes');
DROP TABLE dt24_demo.dang_ky_thu;
SELECT to_regclass('dt24_demo.dang_ky_thu') IS NULL AS da_xoa;
SELECT nguoi_thuc_hien,command_tag,pha,doi_tuong FROM ddl_audit_log
WHERE transaction_id=txid_current() AND command_tag='DROP TABLE' ORDER BY ma_nhat_ky;
ROLLBACK;
