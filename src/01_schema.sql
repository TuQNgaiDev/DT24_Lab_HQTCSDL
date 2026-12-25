-- DT24 | Lê Trung Hậu | Một đợt đăng ký trong một học kỳ.
CREATE TABLE students (
    ma_sv text PRIMARY KEY CHECK (btrim(ma_sv) <> ''),
    ho_ten text NOT NULL CHECK (btrim(ho_ten) <> ''),
    hoat_dong boolean NOT NULL DEFAULT true
);
CREATE TABLE subjects (
    ma_hp text PRIMARY KEY CHECK (btrim(ma_hp) <> ''),
    ten_hp text NOT NULL UNIQUE CHECK (btrim(ten_hp) <> ''),
    so_tin_chi integer NOT NULL CHECK (so_tin_chi BETWEEN 1 AND 6)
);
CREATE TABLE course_classes (
    ma_lop text PRIMARY KEY CHECK (btrim(ma_lop) <> ''),
    ma_hp text NOT NULL REFERENCES subjects(ma_hp),
    si_so_toi_da integer NOT NULL CHECK (si_so_toi_da > 0),
    mo_dang_ky boolean NOT NULL DEFAULT true,
    UNIQUE (ma_lop, ma_hp)
);
CREATE INDEX idx_course_classes_ma_hp ON course_classes(ma_hp);
CREATE TABLE registrations (
    ma_dk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ma_sv text NOT NULL REFERENCES students(ma_sv),
    ma_lop text NOT NULL,
    ma_hp text NOT NULL,
    dang_ky_luc timestamptz NOT NULL DEFAULT clock_timestamp(),
    huy_luc timestamptz,
    ghi_chu text,
    FOREIGN KEY (ma_lop, ma_hp) REFERENCES course_classes(ma_lop, ma_hp),
    CHECK (huy_luc IS NULL OR huy_luc >= dang_ky_luc)
);
-- Một sinh viên chỉ giữ một lớp của mỗi học phần. Sau hủy được đăng ký lại.
CREATE UNIQUE INDEX uq_sv_hoc_phan ON registrations(ma_sv, ma_hp) WHERE huy_luc IS NULL;
CREATE INDEX idx_lop_hieu_luc ON registrations(ma_lop) WHERE huy_luc IS NULL;
CREATE TABLE registration_deletion_log (
    ma_nhat_ky bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ma_dk bigint NOT NULL,
    anh_chup jsonb NOT NULL,
    nguoi_xoa name NOT NULL DEFAULT current_user,
    thoi_diem_xoa timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX idx_registration_deletion_log_ma_dk ON registration_deletion_log(ma_dk);

CREATE TABLE maintenance_windows (
    ma_cua_so bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    bat_dau timestamptz NOT NULL,
    ket_thuc timestamptz NOT NULL,
    mo_ta text NOT NULL DEFAULT 'Bảo trì định kỳ',
    CONSTRAINT ck_maintenance_windows_thoi_gian CHECK (bat_dau < ket_thuc)
);
CREATE INDEX idx_maintenance_windows_thoi_gian ON maintenance_windows(bat_dau, ket_thuc);

CREATE TABLE ddl_audit_log (
    ma_nhat_ky bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    thoi_diem timestamptz NOT NULL DEFAULT clock_timestamp(),
    nguoi_thuc_hien name NOT NULL DEFAULT current_user,
    command_tag text NOT NULL,
    pha text NOT NULL CHECK (pha IN ('ddl_command_end', 'sql_drop')),
    doi_tuong text,
    schema_name text,
    object_type text,
    command text,
    transaction_id bigint NOT NULL DEFAULT txid_current()
);
CREATE INDEX idx_ddl_audit_log_thoi_diem ON ddl_audit_log(thoi_diem DESC);
CREATE INDEX idx_ddl_audit_log_command_tag ON ddl_audit_log(command_tag);
