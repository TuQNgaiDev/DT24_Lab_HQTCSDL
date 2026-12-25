-- DT24 | Chạy bằng psql trên dữ liệu mẫu. Hoàn tác phần nghiệp vụ, giữ log D01–D10.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL TIME ZONE 'Asia/Ho_Chi_Minh';
-- Hai hàm chỉ có trong phiên kiểm thử. Kết quả NULL cũng là lỗi.
CREATE FUNCTION pg_temp.dung(ma text, dat boolean) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    IF dat IS NOT TRUE THEN RAISE EXCEPTION '% FAIL',ma; END IF;
    RAISE NOTICE '% PASS',ma;
END $$;
CREATE FUNCTION pg_temp.chan(ma text, lenh text, loi text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE lenh;
    EXCEPTION WHEN OTHERS THEN
        IF SQLSTATE <> loi THEN RAISE; END IF;
        RAISE NOTICE '% PASS [%] %',ma,SQLSTATE,SQLERRM;
        RETURN;
    END;
    RAISE EXCEPTION '% FAIL: không có lỗi %',ma,loi;
END $$;

DO $$
DECLARE
    a bigint;
    b bigint;
    truoc jsonb;
    bat_dau_xoa timestamptz;
BEGIN
    PERFORM pg_temp.dung('H01 dữ liệu mẫu', (SELECT count(*)=50 FROM students)
        AND (SELECT count(*)=20 FROM subjects) AND (SELECT count(*)=40 FROM course_classes)
        AND (SELECT count(*)=200 FROM registrations));
    PERFORM pg_temp.dung('H02 sĩ số', NOT EXISTS (
        SELECT FROM course_classes c JOIN registrations r USING(ma_lop)
        WHERE r.huy_luc IS NULL GROUP BY c.ma_lop HAVING count(*)>c.si_so_toi_da));
    PERFORM pg_temp.chan('H03 lớp đầy', $q$CALL sp_dang_ky('SV41','HP02-A')$q$, '23514');
    PERFORM pg_temp.chan('H04 lớp đóng', $q$CALL sp_dang_ky('SV41','HP03-B')$q$, '23514');
    PERFORM pg_temp.chan('H05 SV bị khóa', $q$CALL sp_dang_ky('SV50','HP01-B')$q$, '23514');
    PERFORM pg_temp.chan('H06 sai học phần', $q$INSERT INTO registrations(ma_sv,ma_lop,ma_hp)
        VALUES('SV41','HP01-A','HP02')$q$, '23514');
    PERFORM pg_temp.chan('H07 sức chứa bằng 0', $q$UPDATE course_classes SET si_so_toi_da=0 WHERE ma_lop='HP01-A'$q$, '23514');
    -- H08 | Ca hợp lệ trực tiếp cho trigger BEFORE INSERT (R1), hoàn tác subtransaction
    -- để giữ nguyên dữ liệu mẫu cho các ca T01–T10 và R2-01 phía sau.
    BEGIN
        INSERT INTO registrations(ma_sv,ma_lop,ma_hp,ghi_chu)
        VALUES('SV41','HP01-A','HP01','Thử H08 hợp lệ')
        RETURNING ma_dk INTO a;
        IF a IS NULL OR (SELECT count(*) FROM registrations WHERE ma_lop='HP01-A' AND huy_luc IS NULL)<>11 THEN
            RAISE EXCEPTION 'H08 FAIL: đăng ký hợp lệ không được lưu hoặc sai sĩ số';
        END IF;
        RAISE EXCEPTION '__H08_ROLLBACK__' USING ERRCODE='P0001';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> '__H08_ROLLBACK__' THEN RAISE; END IF;
    END;
    PERFORM pg_temp.dung('H08 đăng ký hợp lệ (SV41 -> HP01-A)',
        NOT EXISTS (SELECT FROM registrations WHERE ma_sv='SV41')
        AND (SELECT count(*) FROM registrations WHERE ma_lop='HP01-A' AND huy_luc IS NULL)=10);
    a := NULL;
    PERFORM pg_temp.chan('H09 thêm đăng ký đã hủy', $q$INSERT INTO registrations(ma_sv,ma_lop,ma_hp,huy_luc)
        VALUES('SV41','HP01-B','HP01',clock_timestamp())$q$, '23514');
    PERFORM pg_temp.chan('H10 SV không tồn tại', $q$INSERT INTO registrations(ma_sv,ma_lop,ma_hp)
        VALUES('SV99','HP01-B','HP01')$q$, '23503');
    PERFORM pg_temp.chan('H11 lớp không tồn tại', $q$INSERT INTO registrations(ma_sv,ma_lop,ma_hp)
        VALUES('SV41','XX','HP01')$q$, '23503');
    PERFORM pg_temp.chan('H12 thiếu mã SV (NOT NULL)', $q$INSERT INTO registrations(ma_sv,ma_lop,ma_hp)
        VALUES(NULL,'HP01-B','HP01')$q$, '23502');
    PERFORM pg_temp.chan('H13a họ tên rỗng', $q$INSERT INTO students(ma_sv,ho_ten) VALUES('SV98','   ')$q$, '23514');
    PERFORM pg_temp.chan('H13b tín chỉ ngoài 1..6', $q$INSERT INTO subjects(ma_hp,ten_hp,so_tin_chi) VALUES('HP99','Môn thử',0)$q$, '23514');
    PERFORM pg_temp.chan('H13c cửa sổ bảo trì sai giờ', $q$INSERT INTO maintenance_windows(bat_dau,ket_thuc)
        VALUES(TIMESTAMPTZ '2026-12-25 22:00+07', TIMESTAMPTZ '2026-12-25 22:00+07')$q$, '23514');
    PERFORM pg_temp.chan('H13d hủy trước lúc đăng ký', $q$UPDATE registrations
        SET huy_luc = dang_ky_luc - interval '1 minute' WHERE ma_sv='SV01' AND ma_hp='HP01'$q$, '23514');
    PERFORM pg_temp.chan('H13e pha ddl_audit_log sai', $q$INSERT INTO ddl_audit_log(command_tag,pha)
        VALUES('CREATE TABLE','invalid')$q$, '23514');
    -- H14a–H14b | R1 (BEFORE UPDATE course_classes): HP01-A đang có 10 người,
    -- hạ xuống 10 được, xuống 9 bị chặn (23514), sau đó trả lại 11 cho các ca sau.
    UPDATE course_classes SET si_so_toi_da=10 WHERE ma_lop='HP01-A';
    PERFORM pg_temp.dung('H14a hạ sĩ số tối đa bằng sĩ số hiện tại (HP01-A -> 10)',
        (SELECT si_so_toi_da=10 FROM course_classes WHERE ma_lop='HP01-A'));
    PERFORM pg_temp.chan('H14b hạ sĩ số tối đa dưới sĩ số hiện tại (HP01-A -> 9)',
        $q$UPDATE course_classes SET si_so_toi_da=9 WHERE ma_lop='HP01-A'$q$, '23514');
    UPDATE course_classes SET si_so_toi_da=11 WHERE ma_lop='HP01-A';
    IF (SELECT si_so_toi_da FROM course_classes WHERE ma_lop='HP01-A') <> 11 THEN
        RAISE EXCEPTION 'H14 FAIL: không khôi phục được si_so_toi_da của HP01-A về 11';
    END IF;

    PERFORM pg_temp.dung('T01 tín chỉ',fn_tong_tin_chi('SV01')=14 AND fn_tong_tin_chi('SV41')=0);
    PERFORM pg_temp.chan('T02 SV sai',$q$SELECT fn_tong_tin_chi('SV99')$q$,'22023');
    PERFORM pg_temp.dung('T03 chỗ trống',fn_so_cho_trong('HP01-A')=1 AND fn_so_cho_trong('HP02-A')=0);
    PERFORM pg_temp.chan('T04 lớp sai',$q$SELECT fn_so_cho_trong('XX')$q$,'22023');
    PERFORM pg_temp.dung('T05 tổng lượt',(SELECT count(*)=20 AND sum(luot_dang_ky)=200 FROM fn_thong_ke_hoc_phan()));
    PERFORM pg_temp.dung('T06 loại chỗ lớp đóng',(SELECT cho_con_mo=5 FROM fn_thong_ke_hoc_phan() WHERE ma_hp='HP03'));
    PERFORM pg_temp.chan('T07 ngưỡng âm','SELECT fn_thong_ke_hoc_phan(-1)','22023');
    PERFORM pg_temp.dung('T08 lọc thống kê',NOT EXISTS(SELECT FROM fn_thong_ke_hoc_phan(11)));

    CALL sp_dang_ky('SV41','HP01-A',p_ma_dk=>a);
    PERFORM pg_temp.dung('R2-01 giữ chỗ cuối',a IS NOT NULL AND fn_so_cho_trong('HP01-A')=0);
    PERFORM pg_temp.chan('R2-02 trùng môn khác lớp',$q$CALL sp_dang_ky('SV41','HP01-B')$q$,'23505');
    PERFORM pg_temp.chan('R2-03 lớp không tồn tại',$q$CALL sp_dang_ky('SV41','XX')$q$,'23503');
    PERFORM pg_temp.dung('T09 view cập nhật',(SELECT count(*)=201 FROM v_dang_ky_hien_tai)
        AND (SELECT sum(si_so)=200 FROM mv_si_so_lop));
    REFRESH MATERIALIZED VIEW mv_si_so_lop;
    PERFORM pg_temp.dung('T10 refresh',(SELECT sum(si_so)=201 FROM mv_si_so_lop));
    PERFORM pg_temp.chan('R3-01 chuyển sai môn',format('CALL sp_chuyen_lop(%s, %L)',a,'HP02-B'),'23514');
    CALL sp_chuyen_lop(a,'HP01-B');
    PERFORM pg_temp.dung('R3-02 chuyển cùng môn',fn_so_cho_trong('HP01-A')=1 AND fn_so_cho_trong('HP01-B')=14);
    CALL sp_dang_ky('SV41','HP02-B','Thử chuyển vào lớp đầy',b);
    PERFORM pg_temp.chan('R3-03 chuyển lớp đầy',format('CALL sp_chuyen_lop(%s, %L)',b,'HP02-A'),'23514');
    PERFORM pg_temp.dung('R3-04 giữ lớp cũ',(SELECT ma_lop='HP02-B' FROM registrations WHERE ma_dk=b));
    PERFORM pg_temp.chan('R3-05 đổi SV',format('UPDATE registrations SET ma_sv=%L WHERE ma_dk=%s','SV42',a),'23514');
    PERFORM pg_temp.chan('R3-06 hủy tương lai',format('UPDATE registrations SET huy_luc=now()+interval ''1 day'' WHERE ma_dk=%s',a),'23514');

    -- U01 | R4: phải nhận 23514, giữ nguyên cả dòng và không ghi nhật ký xóa.
    SELECT to_jsonb(r) INTO STRICT truoc FROM registrations r WHERE ma_dk=a AND huy_luc IS NULL;
    BEGIN
        DELETE FROM registrations WHERE ma_dk=a;
        RAISE EXCEPTION 'U01 FAIL: xóa được đăng ký còn hiệu lực';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'U01 [%] %', SQLSTATE, SQLERRM;
    END;
    PERFORM pg_temp.dung('U01 giữ nguyên đăng ký còn hiệu lực, không ghi log',
        EXISTS (SELECT FROM registrations r WHERE ma_dk=a AND to_jsonb(r)=truoc)
        AND NOT EXISTS (SELECT FROM public.registration_deletion_log WHERE ma_dk=a));

    PERFORM pg_temp.chan('R3-07 mã sai trong danh sách',format('CALL sp_huy_dang_ky(ARRAY[%s,-1]::bigint[])',a),'P0002');
    PERFORM pg_temp.dung('R3-08 hoàn tác cả danh sách',fn_tong_tin_chi('SV41')=6);
    CALL sp_huy_dang_ky(ARRAY[a,b]);
    PERFORM pg_temp.dung('R3-09 hủy hai đăng ký',fn_tong_tin_chi('SV41')=0 AND fn_so_cho_trong('HP01-B')=15);
    PERFORM pg_temp.chan('R3-10 hủy lặp',format('CALL sp_huy_dang_ky(ARRAY[%s]::bigint[])',a),'P0002');
    PERFORM pg_temp.chan('R3-11 mở lại',format('UPDATE registrations SET huy_luc=NULL WHERE ma_dk=%s',a),'23514');
    PERFORM pg_temp.chan('R3-12 chuyển sau hủy',format('CALL sp_chuyen_lop(%s,%L)',a,'HP01-A'),'22023');

    -- R3-13 | Toàn: thêm ca kiểm tra mã đăng ký không tồn tại (mã lỗi P0002 và nội dung thông báo)
    BEGIN
        CALL sp_chuyen_lop(999999, 'HP01-B');
        RAISE EXCEPTION 'R3-13 FAIL: không báo lỗi khi mã đăng ký không tồn tại';
    EXCEPTION WHEN SQLSTATE 'P0002' THEN
        IF SQLERRM NOT LIKE '%Không tìm thấy đăng ký 999999%' THEN
            RAISE EXCEPTION 'R3-13 FAIL: sai nội dung thông báo (%)', SQLERRM;
        END IF;
        RAISE NOTICE 'R3-13 PASS [%] %', SQLSTATE, SQLERRM;
    END;

    -- U02 | R4: hủy chỉ UPDATE huy_luc; DELETE mới tạo đúng một bản chụp OLD.
    SELECT to_jsonb(r) INTO STRICT truoc FROM registrations r WHERE ma_dk=a AND huy_luc IS NOT NULL;
    IF EXISTS (SELECT FROM public.registration_deletion_log WHERE ma_dk IN (a,b)) THEN
        RAISE EXCEPTION 'U02 FAIL: đã có nhật ký xóa ngay sau khi hủy';
    END IF;
    bat_dau_xoa := clock_timestamp();
    DELETE FROM registrations WHERE ma_dk=a;
    PERFORM pg_temp.dung('U02 xóa đăng ký đã hủy, lưu đúng OLD, người và thời điểm',
        NOT EXISTS (SELECT FROM registrations WHERE ma_dk=a)
        AND (SELECT count(*)=1 AND bool_and(anh_chup=truoc AND nguoi_xoa=current_user
                AND thoi_diem_xoa BETWEEN bat_dau_xoa AND clock_timestamp())
             FROM public.registration_deletion_log WHERE ma_dk=a));

    CALL sp_dang_ky('SV41','HP02-B',p_ma_dk=>a);
    PERFORM pg_temp.dung('R2-04 đăng ký lại sau hủy',a<>b AND fn_tong_tin_chi('SV41')=3);
END $$;

-- U-R5-04 | Nguyễn Triệu Phúc Uy | ROLLBACK dọn cả tài khoản, schema và log thử.
-- SET ROLE không đổi session_user. Đổi tài khoản phiên để kiểm tra cả hai nhánh R5.
SELECT 'dt24_uy_' || pg_backend_pid() AS uy_role
\gset
CREATE ROLE :"uy_role" LOGIN NOSUPERUSER;
CREATE SCHEMA dt24_uy_r5 AUTHORIZATION :"uy_role";
SET LOCAL SESSION AUTHORIZATION :"uy_role";
CREATE TABLE dt24_uy_r5.dang_ky_thu (id integer);
CREATE INDEX idx_uy_thu ON dt24_uy_r5.dang_ky_thu (id);
/* U-R5-04 */ DROP INDEX dt24_uy_r5.idx_uy_thu;
RESET SESSION AUTHORIZATION;

SELECT pg_temp.dung('U-R5-04 tạo bảng, ghi đúng tài khoản thường ' || :'uy_role',
    NOT has_table_privilege(:'uy_role', 'public.ddl_audit_log', 'INSERT')
    AND (SELECT relowner = :'uy_role'::regrole FROM pg_class
         WHERE oid = 'dt24_uy_r5.dang_ky_thu'::regclass)
    AND EXISTS (SELECT FROM public.ddl_audit_log
                WHERE transaction_id = txid_current() AND pha = 'ddl_command_end'
                  AND command_tag = 'CREATE TABLE' AND doi_tuong = 'dt24_uy_r5.dang_ky_thu'
                  AND nguoi_thuc_hien = :'uy_role')
    AND EXISTS (SELECT FROM public.ddl_audit_log
                WHERE transaction_id = txid_current() AND pha = 'ddl_command_end'
                  AND command_tag = 'DROP INDEX' AND command LIKE '/* U-R5-04 */%'
                  AND nguoi_thuc_hien = :'uy_role'));
\unset uy_role
ROLLBACK;

-- U-R5-01 | Nguyễn Triệu Phúc Uy | Mỗi mã là một lệnh psql gửi riêng.
-- Tạo schema mới để không đụng bảng có sẵn. Giữ log D01–D10 sau COMMIT.
BEGIN;
SET LOCAL TIME ZONE 'Asia/Ho_Chi_Minh';
CREATE SCHEMA dt24_uy;
/* D01 */ CREATE TABLE dt24_uy.drop_test_table (id integer PRIMARY KEY);
/* D02 */ CREATE TABLE dt24_uy.hoc_phan (id integer);
/* D03 */ CREATE TABLE dt24_uy.lop (id integer);
/* D04 */ CREATE TABLE dt24_uy.sinh_vien (id integer);
/* D05 */ ALTER TABLE dt24_uy.drop_test_table ADD COLUMN ghi_chu text;
/* D06 */ ALTER TABLE dt24_uy.hoc_phan ADD COLUMN ten_hoc_phan text;
/* D07 */ ALTER TABLE dt24_uy.lop ADD COLUMN ten_lop text;
/* D08 */ ALTER TABLE dt24_uy.sinh_vien ADD COLUMN ho_ten text;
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
/* U-R5-03 */ ALTER TABLE dt24_uy.hoc_phan ADD COLUMN cot_tam integer;
DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM information_schema.columns WHERE table_schema = 'dt24_uy'
                   AND table_name = 'hoc_phan' AND column_name = 'cot_tam')
       OR NOT EXISTS (SELECT FROM ddl_audit_log WHERE transaction_id = txid_current()
                      AND pha = 'ddl_command_end' AND doi_tuong = 'dt24_uy.hoc_phan'
                      AND command LIKE '/* U-R5-03 */ ALTER TABLE%') THEN
        RAISE EXCEPTION 'U-R5-03 FAIL: thiếu cột hoặc nhật ký trước ROLLBACK';
    END IF;
END;
$$;
ROLLBACK TO truoc_alter;
DO $$
BEGIN
    IF EXISTS (SELECT FROM ddl_audit_log WHERE transaction_id = txid_current()
               AND command LIKE '/* U-R5-03 */%')
       OR EXISTS (SELECT FROM information_schema.columns WHERE table_schema = 'dt24_uy'
                  AND table_name = 'hoc_phan' AND column_name = 'cot_tam') THEN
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

-- DDL-R6-04 đến 06 | Trần Văn Tú | Lịch đang trống, tức là ngoài giờ bảo trì.
DO $$
BEGIN
    BEGIN
        DROP SCHEMA dt24_uy CASCADE;
        RAISE EXCEPTION 'DDL-R6-04 FAIL: xóa được schema có bảng ngoài giờ';
    EXCEPTION WHEN SQLSTATE 'P6001' THEN
        RAISE NOTICE 'DDL-R6-04 [%] %', SQLSTATE, SQLERRM;
    END;
    IF (SELECT count(*) FROM dt24_uy.drop_test_table) <> 1 THEN
        RAISE EXCEPTION 'DDL-R6-04 FAIL: dữ liệu thay đổi';
    END IF;
    RAISE NOTICE 'DDL-R6-04 PASS: DROP SCHEMA CASCADE bị chặn, bảng còn nguyên';

    CREATE SCHEMA dt24_rong;
    DROP SCHEMA dt24_rong;
    CREATE TEMP TABLE bang_tam (id integer);
    DROP TABLE bang_tam;
    IF to_regnamespace('dt24_rong') IS NOT NULL OR to_regclass('pg_temp.bang_tam') IS NOT NULL THEN
        RAISE EXCEPTION 'DDL-R6-05 FAIL: schema rỗng hoặc bảng tạm chưa bị xóa';
    END IF;
    RAISE NOTICE 'DDL-R6-05 PASS: schema rỗng và bảng tạm xóa được ngoài giờ';

    INSERT INTO maintenance_windows (bat_dau, ket_thuc)
    VALUES (clock_timestamp() - interval '5 minutes', clock_timestamp() + interval '5 minutes');
    CREATE TABLE dt24_uy.cha (id integer) PARTITION BY RANGE (id);
    CREATE TABLE dt24_uy.con PARTITION OF dt24_uy.cha FOR VALUES FROM (0) TO (10);
    DROP TABLE dt24_uy.cha;
    IF (SELECT array_agg(doi_tuong ORDER BY doi_tuong) FROM ddl_audit_log
        WHERE transaction_id = txid_current() AND pha = 'sql_drop')
       IS DISTINCT FROM ARRAY['dt24_uy.cha', 'dt24_uy.con'] THEN
        RAISE EXCEPTION 'DDL-R6-06 FAIL: nhật ký không đủ bảng cha và bảng con';
    END IF;
    RAISE NOTICE 'DDL-R6-06 PASS: nhật ký có cả bảng cha và bảng con';
END;
$$;
ROLLBACK TO truoc_thu_chan;
-- Một cửa sổ riêng theo đồng hồ CSDL. Chỉ xóa dòng vừa tạo sau khi thử.
INSERT INTO maintenance_windows (bat_dau, ket_thuc, mo_ta)
VALUES (now() - interval '5 minutes', clock_timestamp() + interval '5 minutes', 'DT24 D09–D10')
RETURNING ma_cua_so AS cua_so_thu
\gset
SELECT current_user, clock_timestamp() AS gio_csdl, bat_dau, ket_thuc
FROM maintenance_windows WHERE ma_cua_so = :cua_so_thu;
/* D09 */ DROP TABLE dt24_uy.drop_test_table;
/* D10 */ DROP TABLE dt24_uy.hoc_phan, dt24_uy.lop, dt24_uy.sinh_vien;
DELETE FROM maintenance_windows WHERE ma_cua_so = :cua_so_thu;

-- Đối chiếu từng câu trong giao dịch này. D01 còn tạo chỉ mục cho khóa chính.
DO $$
DECLARE
    v_thieu text;
    v_so_dong integer;
    v_so_lenh integer;
BEGIN
    WITH ky_vong (ma, tag, bang) AS (VALUES
        ('D01', 'CREATE TABLE', 'drop_test_table'), ('D02', 'CREATE TABLE', 'hoc_phan'),
        ('D03', 'CREATE TABLE', 'lop'),            ('D04', 'CREATE TABLE', 'sinh_vien'),
        ('D05', 'ALTER TABLE', 'drop_test_table'),  ('D06', 'ALTER TABLE', 'hoc_phan'),
        ('D07', 'ALTER TABLE', 'lop'),             ('D08', 'ALTER TABLE', 'sinh_vien'),
        ('D09', 'DROP TABLE', 'drop_test_table'),   ('D10', 'DROP TABLE', 'hoc_phan')
    )
    SELECT string_agg(k.ma, ', ' ORDER BY k.ma) INTO v_thieu FROM ky_vong k
    WHERE NOT EXISTS (
        SELECT FROM ddl_audit_log l
        WHERE l.transaction_id = txid_current() AND l.nguoi_thuc_hien = session_user
          AND l.pha = 'ddl_command_end' AND l.command_tag = k.tag
          AND l.thoi_diem >= transaction_timestamp()
          AND starts_with(l.command, '/* ' || k.ma || ' */ ' || k.tag || ' dt24_uy.' || k.bang)
          AND (k.tag = 'DROP TABLE' OR (l.doi_tuong = 'dt24_uy.' || k.bang
               AND l.schema_name = 'dt24_uy' AND l.object_type = 'table'))
    );
    IF v_thieu IS NOT NULL THEN
        RAISE EXCEPTION 'U-R5-01 FAIL: thiếu hoặc sai nhật ký %', v_thieu;
    END IF;
    -- D01 tạo cả bảng và chỉ mục. D09, D10 mỗi lệnh có một dòng ở pha cuối.
    SELECT count(DISTINCT command), count(*) INTO v_so_lenh, v_so_dong
    FROM ddl_audit_log
    WHERE transaction_id = txid_current() AND pha = 'ddl_command_end' AND command LIKE '/* D%';
    IF v_so_lenh <> 10 OR v_so_dong <> 11 OR NOT EXISTS (
        SELECT FROM ddl_audit_log WHERE transaction_id = txid_current()
          AND pha = 'ddl_command_end' AND command LIKE '/* D01 */ CREATE TABLE%'
          AND command_tag = 'CREATE INDEX' AND object_type = 'index'
          AND doi_tuong = 'dt24_uy.drop_test_table_pkey' AND nguoi_thuc_hien = session_user
    ) THEN
        RAISE EXCEPTION 'U-R5-01 FAIL: cần 10 lệnh, 11 dòng gồm chỉ mục D01; nhận % lệnh, % dòng',
            v_so_lenh, v_so_dong;
    END IF;
    RAISE NOTICE 'U-R5-01 PASS: % lệnh D01–D10, % dòng ddl_command_end', v_so_lenh, v_so_dong;

    IF EXISTS (
        SELECT FROM (VALUES ('dt24_uy.drop_test_table'), ('dt24_uy.hoc_phan'),
                            ('dt24_uy.lop'), ('dt24_uy.sinh_vien')) AS d(bang)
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
SELECT substring(command FROM 4 FOR 3) AS ma_ca, ma_nhat_ky, thoi_diem, nguoi_thuc_hien,
       command_tag, pha, doi_tuong, command, transaction_id
FROM ddl_audit_log
WHERE transaction_id = txid_current() AND (command LIKE '/* D%' OR pha = 'sql_drop')
ORDER BY ma_nhat_ky;
DROP SCHEMA dt24_uy;
COMMIT;
