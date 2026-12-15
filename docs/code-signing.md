# Ký mã khi tự build

Giữ cùng danh tính ký qua các bản cập nhật để ứng dụng tiếp tục khớp quyền Trợ năng đã cấp. Chỉ giữ bundle ID hoặc đường dẫn là chưa đủ.

## Cấu hình

Liệt kê các danh tính ký có sẵn trong Keychain rồi chọn một danh tính:

```sh
security find-identity -v -p codesigning
NAHTKEY_SIGN_IDENTITY='tên hoặc fingerprint của identity' ./scripts/build-app.sh
```

Để dùng lại cho các lần build sau:

```sh
git config --local nahtkey.signingIdentity 'tên hoặc fingerprint của identity'
```

Build ưu tiên `NAHTKEY_SIGN_IDENTITY`, rồi cấu hình Git local. Nếu cả hai chưa có, script ký ad-hoc; cách này có thể khiến macOS yêu cầu cấp lại quyền sau khi cập nhật. Nếu danh tính đã chọn không ký được, build dừng và báo lỗi.

## Kiểm tra

```sh
codesign --verify --strict dist/NahtKey.app
codesign -d -r- dist/NahtKey.app
```

Khi danh tính ký có Team ID của Apple, app và các thành phần Sparkle bật Hardened Runtime. Bản ký cục bộ không có Team ID giữ chế độ tương thích. Ký mã và notarization là hai bước riêng, script build không thực hiện notarization. Không đưa khóa riêng hoặc thông tin đăng nhập vào Git.

Tham khảo: [Apple — Code Signing Requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements).

## Cập nhật qua GitHub Releases

Ứng dụng nhúng Sparkle 2.11.0. Bản phát hành phải tăng số build và phiên bản trong `scripts/build-app.sh`. Dùng lại danh tính ký của ứng dụng. Khoá xác minh Ed25519 trong `scripts/sparkle.pub` khác với chứng chỉ ký mã macOS.

Công cụ phát hành cục bộ `scripts/ReleaseSigner.swift` dùng CryptoKit và Keychain với tài khoản ký hiện có. Appcast dùng định danh mới `vip.melab.nahtsoft.key`. Trong quy trình ký, định danh cũ chỉ dùng để tra khóa trong Keychain. Chỉ khoá công khai đi vào Git và ứng dụng. Công cụ chỉ tra khóa đã có. Không thay khoá công khai trong một bản phát hành thông thường. Giữ bản sao lưu Keychain an toàn.

Trên máy phát hành, đặt `NAHTSOFT_RELEASE_IDENTITY` thành danh tính ký công cụ phát hành đã dùng trước đó, hoặc cấu hình Git cục bộ `nahtsoft.releaseIdentity`. Chạy `scripts/build-app.sh --universal` rồi `scripts/package-release.sh`. Đưa ZIP, SHA-256 và `appcast.xml` lên cùng bản nháp GitHub Release với tag `v<phiên bản>`. Chỉ đặt làm bản mới nhất sau khi đủ tệp. Không sửa XML đã ký. Dùng `swift scripts/verify-update.swift scripts/sparkle.pub dist/appcast.xml dist/<tên ZIP>` để kiểm tra lại hai tệp tải về mà không cần khoá riêng.


## Chuyển tùy chọn sang MeLab

Từ 0.7.4, sau khi giành được khóa phiên và trước khi khởi tạo bộ gõ hoặc Sparkle, NahtKey đọc miền `vn.nahtkey.mac` một lần. Ứng dụng chỉ chép các mục hợp lệ còn thiếu trong miền `vip.melab.nahtsoft.key` gồm `typingEnabled`, `applicationTypingEnabled`, `inputMethod`, `keyboardPreferences` và `SUEnableAutomaticChecks`. Các mục đã lưu ở miền mới được giữ nguyên. Miền cũ không bị xóa. Việc đặt lại tùy chọn sau đó không kích hoạt nhập lại.

Thư viện từ vẫn dùng `~/Library/Application Support/NahtKey/corrections.json`. Quyền Trợ năng và đăng ký khởi động theo người dùng do macOS quản lý riêng.
