# My Translator

App phiên dịch hội thoại native cho iPhone — đặt giữa hai người, tự nghe,
tự dịch, tự đọc to, không cần thao tác. Tên hiển thị **My Translator**,
gọi bằng Siri: **“Hey Siri, open My Translator”**.

## Cách hoạt động

- Bấm **Bắt đầu trò chuyện**, để máy giữa hai người.
- App nghe bằng `SFSpeechRecognizer` (tiếng Việt / Tây Ban Nha / Anh,
  xoay ngôn ngữ theo lượt — chỉ một recognizer chạy tại một thời điểm),
  dịch bằng Gemini API (key nhập một lần trong Cài đặt), đọc bản dịch
  bằng giọng hệ thống của iPhone (`AVSpeechSynthesizer`).
- Khi đang đọc bản dịch, mic dừng hẳn (chống vọng) rồi mới nghe tiếp.
- Màn hình hiện câu nghe được + bản dịch lớn (bấm để phóng to) + lịch sử.
- Trạng thái 4 màu: Nghe (xanh lá) / Đang dịch (cam) / Đang nói (tím) /
  Nghỉ (xám). Lỗi 3 lần liên tiếp thì dừng lại để bấm Bắt đầu lại.
- Không có key Gemini, app vẫn dịch bằng MyMemory miễn phí (chất lượng
  thấp hơn).

## Build (.ipa) trên cloud — không cần Mac

1. Tạo repo GitHub mới tên `my-translator`, upload toàn bộ file trong
   thư mục này (giữ nguyên cấu trúc: `project.yml` ở gốc repo,
   `MyTranslator/`, `.github/workflows/build.yml`).
2. GitHub Actions tự chạy workflow **Build My Translator (unsigned .ipa)**
   (cũng chạy tay được ở tab Actions → Run workflow).
3. Tải artifact **MyTranslator-ipa** → file `MyTranslator.ipa`.

## Cài lên iPhone bằng AltStore

1. Cài AltStore + AltServer (như đã làm với app bàn phím).
2. Mở AltStore → My Apps → **+** → chọn `MyTranslator.ipa`, đăng nhập
   Apple ID để ký.
3. Chứng chỉ Apple ID miễn phí có hạn **7 ngày** — AltStore tự gia hạn
   qua Wi-Fi khi máy tính mở AltServer; quá 7 ngày không gia hạn thì
   mở AltStore ký lại.

## Lần chạy đầu

1. Mở app → bấm Bắt đầu → cho phép **Micro** và **Nhận dạng giọng nói**.
2. Bấm bánh răng ⚙️ → dán key Gemini (lấy free tại
   https://aistudio.google.com/apikey) → Xong.
3. Siri: “Hey Siri, open My Translator”, hoặc “Hey Siri, start
   translating in My Translator” để mở thẳng vào chế độ nghe.

## Lưu ý đã biết

- `SFSpeechRecognizer` giới hạn mỗi phiên nghe ~1 phút rồi tự dừng —
  app tự nghe lại, không cần bấm gì.
- Nhận dạng cần mạng (Apple xử lý trên server). TTS dùng giọng hệ thống.
- Chạy khi khóa màn hình / nền: chưa kiểm chứng trên máy thật — bản v1
  giữ app mở trên bàn, cắm sạc khi dùng lâu.
- Build đầu tiên trên cloud có thể lỗi biên dịch — gửi log Actions lại
  để sửa, giống như đã làm với app bàn phím (build đầu lỗi thiếu thư
  mục, sửa xong chạy được).
