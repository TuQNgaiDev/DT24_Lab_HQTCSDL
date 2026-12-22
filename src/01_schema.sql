-- DT24 | Lược đồ cơ sở dữ liệu
-- Phụ trách: Hậu. Bảy bảng cho nghiệp vụ mượn–trả và kiểm soát DDL.

CREATE TABLE borrowers (
    ma_nguoi_muon text PRIMARY KEY,
    ho_ten text NOT NULL CHECK (btrim(ho_ten) <> ''),
    email text UNIQUE,
    so_dien_thoai text,
    ngay_tao timestamptz NOT NULL DEFAULT clock_timestamp(),
    dang_hoat_dong boolean NOT NULL DEFAULT true
);

CREATE TABLE equipment_categories (
    ma_nhom text PRIMARY KEY,
    ten_nhom text NOT NULL UNIQUE CHECK (btrim(ten_nhom) <> ''),
    mo_ta text
);

CREATE TABLE equipment (
    ma_thiet_bi text PRIMARY KEY,
    ma_nhom text NOT NULL REFERENCES equipment_categories(ma_nhom) ON UPDATE CASCADE ON DELETE RESTRICT,
    ten_thiet_bi text NOT NULL CHECK (btrim(ten_thiet_bi) <> ''),
    tinh_trang text NOT NULL DEFAULT 'dang_su_dung'
        CHECK (tinh_trang IN ('dang_su_dung', 'ngung_su_dung', 'bao_tri')),
    ngay_nhap date NOT NULL DEFAULT CURRENT_DATE,
    ghi_chu text
);
CREATE INDEX idx_equipment_ma_nhom ON equipment(ma_nhom);

CREATE TABLE loans (
    ma_phieu bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ma_nguoi_muon text NOT NULL REFERENCES borrowers(ma_nguoi_muon) ON UPDATE CASCADE ON DELETE RESTRICT,
    ma_thiet_bi text NOT NULL REFERENCES equipment(ma_thiet_bi) ON UPDATE CASCADE ON DELETE RESTRICT,
    thoi_diem_muon timestamptz NOT NULL DEFAULT clock_timestamp(),
    han_tra timestamptz NOT NULL,
    thoi_diem_tra timestamptz,
    ghi_chu text,
    CONSTRAINT ck_loans_han_tra CHECK (han_tra > thoi_diem_muon),
    CONSTRAINT ck_loans_thoi_diem_tra CHECK (thoi_diem_tra IS NULL OR thoi_diem_tra >= thoi_diem_muon)
);
-- R1: một thiết bị vật lý chỉ có tối đa một phiếu chưa trả.
CREATE UNIQUE INDEX uq_loans_thiet_bi_dang_muon ON loans(ma_thiet_bi) WHERE thoi_diem_tra IS NULL;
CREATE INDEX idx_loans_nguoi_muon ON loans(ma_nguoi_muon);
CREATE INDEX idx_loans_han_tra_mo ON loans(han_tra) WHERE thoi_diem_tra IS NULL;

CREATE TABLE loan_deletion_log (
    ma_nhat_ky bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ma_phieu bigint NOT NULL,
    anh_chup jsonb NOT NULL,
    nguoi_xoa name NOT NULL DEFAULT current_user,
    thoi_diem_xoa timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX idx_loan_deletion_log_ma_phieu ON loan_deletion_log(ma_phieu);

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
