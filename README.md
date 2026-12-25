# DT24 · Event trigger kiểm soát thay đổi cấu trúc

Đồ án môn **Hệ quản trị cơ sở dữ liệu (31241283)** · PostgreSQL 18 · SQL và PL/pgSQL

Phòng thực hành cần biết ai đang giữ máy chiếu, khi nào phải trả và thiết bị nào còn rảnh. Nhóm dùng bài toán mượn–trả để trả lời câu hỏi chính của DT24. **Làm sao biết ai đã thay đổi cấu trúc cơ sở dữ liệu và chặn việc xóa bảng ngoài giờ bảo trì?**

> **Trạng thái tích hợp 25/12/2026** — Đã ghép phần Hậu, Trang, Uy và Tú. Còn chờ Toàn bàn giao 3 thủ tục, trigger bảo vệ phiếu khi cập nhật và các ca kiểm thử tương ứng. Bộ kiểm thử đang có 24 ca, chưa bao gồm phần Toàn. Xem [kiểm thử riêng của Tú](lab/tu/README.md).

## Bắt đầu từ đâu?

| Bạn muốn biết | Tài liệu cần đọc |
| --- | --- |
| Đề yêu cầu gì, chấm điểm thế nào, nộp những gì? | [Yêu cầu và thang điểm](Tai_Lieu/YeuCau.md) · [PDF gốc, DT24 ở trang 10](Tai_Lieu/HQTCSDL.pdf#page=10) |
| Các bảng liên kết ra sao và quy tắc R1–R6 có ý nghĩa gì? | [Kế hoạch và ví dụ mượn máy chiếu](Tai_Lieu/KeHoach.md) |
| Mình làm phần nào, kiểm tra ra sao, gửi cho ai? | [Phân công và ca kiểm thử từng thành viên](Tai_Lieu/PhanCong.md) |
| Cần cài gì, chạy tệp nào trước, sao lưu và phục hồi thế nào? | [Hướng dẫn kỹ thuật và mẫu bàn giao](src/README.md) |

## Hai tình huống cả nhóm cần trình diễn

1. **Mượn thiết bị.** NM01 mượn máy chiếu TB01 và nhận phiếu PM01. Khi PM01 chưa trả, lần mượn tiếp theo của TB01 phải bị từ chối. Sau khi trả, máy có thể được mượn lại. Đây là phần kiểm soát dữ liệu trên từng phiếu.
2. **Xóa bảng thử.** Dùng cùng tài khoản có quyền xóa và cùng bảng thử có dữ liệu. Ngoài giờ bảo trì, giữ thông báo lỗi và đọc lại dữ liệu để chứng minh bảng còn nguyên. Trong giờ, kiểm tra bảng đã bị xóa và đối chiếu nhật ký. Đây là phần kiểm soát cấu trúc bằng event trigger.

Chỉ thử xóa trên bảng dành cho thực hành. Tú dùng `drop_table_lab` để thử độc lập. Nhóm dùng `equipment_loans` để tích hợp và `equipment_loans_restore` để kiểm tra phục hồi.

## Việc đầu tiên của mỗi người

| Thành viên | Tệp bắt đầu | Kết quả cần gửi trong lần ghép đầu |
| --- | --- | --- |
| Hậu | [01_schema](src/01_schema.sql) · [02_data](src/02_data.sql) | Gửi cả nhóm tên cột, kiểu, khóa và dữ liệu gồm một người, một nhóm thiết bị và hai máy |
| Toàn | [04_procedures](src/04_procedures.sql) | Gửi Uy lệnh lập phiếu, mã phiếu trả về và bằng chứng mượn trùng không tạo thêm phiếu |
| Trang | [03_queries_views](src/03_queries_views.sql) · [05_functions](src/05_functions.sql) | Gửi Uy truy vấn nối người với máy và kết quả tính số ngày quá hạn |
| Uy | [06_triggers](src/06_triggers.sql) · [07_tests](src/07_tests.sql) | Gửi Tú một lệnh sửa bảng cùng dòng nhật ký tương ứng, tổng hợp ca thử của nhóm |
| Tú | [06_triggers](src/06_triggers.sql) · [README kỹ thuật](src/README.md) | Gửi Uy hai kết quả xóa bảng trong và ngoài giờ, ghép các phần của tệp 06 |

Hậu, Toàn, Uy và Tú cùng sửa [06_triggers.sql](src/06_triggers.sql). Mỗi người sửa đúng phần có tên mình, giữ nguyên các phần còn lại. Viết hàm xử lý trước trigger tương ứng.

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
git commit -m "Tạo lược đồ và dữ liệu mẫu mượn thiết bị"
git push origin hau
```

### 4. Bàn giao qua Pull Request

1. Mở [Pull Requests](https://github.com/TuQNgaiDev/DT24_Lab_HQTCSDL/pulls), chọn **New pull request**. Đặt **base** là `main` và **compare** là nhánh cá nhân.
2. Ghi phần đã làm, cách chạy lại, kỳ vọng và kết quả thực tế. Nếu cần sửa, tiếp tục commit và push lên cùng nhánh để cập nhật Pull Request đang mở.
3. Tú kiểm tra và ghép vào `main`. Giữ lại nhánh cá nhân sau khi ghép để dùng tiếp. Tú cũng dùng nhánh `tu` cho phần code của mình.

Đặt `-- Tac gia: <họ tên>` ngay trên `CREATE` của mỗi thủ tục, hàm hoặc trigger. Gửi Uy ít nhất một ca hợp lệ và một ca vi phạm cho từng đối tượng. Cập nhật nhật ký nhóm hằng tuần và giữ lịch sử commit để nộp.

## Trước khi tổng duyệt

- [ ] Chạy tuần tự 01–07 trên CSDL trống theo [hướng dẫn kỹ thuật](src/README.md). Kiểm tra đủ 7 bảng theo kế hoạch, ít nhất 20 thiết bị và 200 phiếu.
- [ ] Kiểm tra 6 truy vấn, 2 khung nhìn, 3 thủ tục, 3 hàm nghiệp vụ, 3 trigger bảng và 2 event trigger.
- [ ] Đối chiếu nhật ký với ít nhất 10 lệnh DDL thành công và lưu riêng ca xóa bị chặn. Chuẩn bị bảng so sánh hai loại trigger.
- [ ] Phục hồi bản sao lưu vào CSDL trống, kiểm tra lại dữ liệu và cơ chế chặn xóa.
- [ ] Đối chiếu [hồ sơ nộp và tiêu chí chấm](Tai_Lieu/YeuCau.md). Tệp `.backup` cần có trong ZIP nộp bài dù được loại khỏi Git.
