# DT24 · Kiểm soát thay đổi cấu trúc CSDL đăng ký học phần

**PostgreSQL 18 · SQL và PL/pgSQL · Hệ quản trị cơ sở dữ liệu**

Nếu sinh viên hủy một học phần, trường cần giữ lại lịch sử. Nếu quản trị viên xóa nhầm cả bảng đăng ký, kết quả của mọi sinh viên có thể bị mất. Dự án minh họa hai cách xử lý bằng trigger trên bảng và event trigger trong CSDL.

## Bắt đầu

1. [Yêu cầu và thang điểm](Tai_Lieu/YeuCau.md) · [Đề gốc, trang 10](Tai_Lieu/HQTCSDL.pdf#page=10).
2. [Nghiệp vụ và quy tắc R1–R6](Tai_Lieu/KeHoach.md) · [Phân công](Tai_Lieu/PhanCong.md).
3. [Dựng CSDL, chạy kiểm thử và phục hồi](src/README.md).
4. [Kịch bản demo 5 phút](demo/HuongDanDemo.md) · [Mã demo](demo/Demo.sql).

## Một tình huống xuyên suốt

SV41 chưa có tín chỉ. HP01 là môn Hệ quản trị cơ sở dữ liệu, có hai lớp A và B. Lớp A chỉ còn một chỗ. Khi SV41 đăng ký, sĩ số tăng từ 10 lên 11 và SV42 bị từ chối. SV41 chuyển sang B vẫn giữ 3 tín chỉ. Khi hủy, tổng tín chỉ về 0 nhưng lịch sử vẫn còn.

| Thao tác | Kết quả có thể quan sát |
| --- | --- |
| Hủy bằng thủ tục | Cập nhật thời điểm hủy trên đúng lượt đăng ký |
| Xóa một dòng đã hủy | Trigger lưu nội dung cũ vào `registration_deletion_log` |
| Thêm cột vào bảng thử | Event trigger lưu lệnh và đối tượng trong `ddl_audit_log` |
| Xóa bảng thử ngoài giờ | Lỗi P6001, bảng và dữ liệu còn nguyên |
| Xóa bảng thử trong giờ | Bảng biến mất, nhật ký có pha `sql_drop` và `ddl_command_end` |

## Phạm vi

Một học kỳ, 50 sinh viên, 20 học phần, 40 lớp và 200 lượt đăng ký giả lập. Có 6 truy vấn, 2 khung nhìn, 3 thủ tục, 3 hàm nghiệp vụ, 3 trigger bảng và 2 event trigger. Bộ thử chung gồm 44 ca. [Bộ thử riêng của Tú](lab/tu/README.md) kiểm tra thêm 9 tình huống về giờ bảo trì và quyền tài khoản.

## Làm việc chung trên GitHub

**Mỗi người chỉ push code lên nhánh cá nhân cố định của mình.** Không push trực tiếp lên `main`, không push lên nhánh của người khác và không dùng force push. Nhánh `main` dùng để tích hợp các phần đã được kiểm tra.

| Thành viên | Nhánh cá nhân | Lệnh chuyển nhánh |
| --- | --- | --- |
| Tú | `tu` | `git switch tu` |
| Hậu | `hau` | `git switch hau` |
| Toàn | `toan` | `git switch toan` |
| Trang | `trang` | `git switch trang` |
| Uy | `uy` | `git switch uy` |

### 1. Lấy dự án lần đầu

Các nhánh đã có trên GitHub. Nếu đã clone, bỏ qua hai lệnh đầu và mở thư mục dự án. Ví dụ bên dưới dành cho Hậu. Các thành viên khác thay `hau` bằng tên nhánh của mình.

```sh
git clone https://github.com/TuQNgaiDev/DT24_Lab_HQTCSDL.git
cd DT24_Lab_HQTCSDL
git fetch origin
git switch hau
git branch --show-current
```

### 2. Cập nhật trước mỗi buổi làm việc

Khi thư mục làm việc sạch, lấy thay đổi mới từ nhánh cá nhân và ghép bản mới nhất của `main` vào nhánh đó.

```sh
git switch hau
git pull --ff-only origin hau
git fetch origin
git merge origin/main
```

Nếu có xung đột, kiểm tra cùng tác giả phần liên quan trước khi ghép, đặc biệt với `src/06_triggers.sql`. Giữ đầy đủ phần của các thành viên khác và chạy lại ca thử bị ảnh hưởng.

### 3. Commit và push phần đã kiểm tra

Ví dụ Hậu vừa hoàn thành lược đồ và dữ liệu mẫu. Chỉ thêm các tệp thuộc phần việc của mình. Kiểm tra dòng đầu của `git status -sb` để chắc chắn đang ở đúng nhánh trước khi commit.

```sh
git status -sb
git add src/01_schema.sql src/02_data.sql
git diff --cached
git commit -m "Tạo lược đồ và dữ liệu mẫu đăng ký học phần"
git push origin hau
```

### 4. Bàn giao qua Pull Request

1. Mở [Pull Requests](https://github.com/TuQNgaiDev/DT24_Lab_HQTCSDL/pulls), chọn **New pull request**. Đặt **base** là `main` và **compare** là nhánh cá nhân.
2. Ghi phần đã làm, cách chạy lại, kỳ vọng và kết quả thực tế. Nếu cần sửa, tiếp tục commit và push lên cùng nhánh để cập nhật Pull Request đang mở.
3. Tú kiểm tra và ghép vào `main`. Giữ lại nhánh cá nhân sau khi ghép để dùng tiếp. Tú cũng dùng nhánh `tu` cho phần code của mình.

Đặt `-- Tac gia: <họ tên>` ngay trên `CREATE` của mỗi thủ tục, hàm hoặc trigger. Gửi Uy ít nhất một ca hợp lệ và một ca vi phạm cho từng đối tượng. Cập nhật nhật ký nhóm hằng tuần và giữ lịch sử commit để nộp.
