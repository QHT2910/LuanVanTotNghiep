# Network Stage 3 Bước 3

Base `4a654da`. Kiểm chứng hai Flutter Scene Android dùng cùng một APK chẩn đoán và một server Dart cục bộ. Kịch bản gửi lệnh qua client v2 từ trạng thái server đã xác nhận. Nó đo việc đồng bộ và hiển thị, còn thao tác chạm tay là phạm vi khác.

## Môi trường và lệnh chạy

Windows 11 Home Single Language build 26200. Hai AVD Android API 37, x86_64, dùng system image sẵn có. A là Pixel_9a (`emulator-5554`). B là cấu hình Stage3_B tạm (`emulator-5556`). Runner dùng kích thước 540 × 1212 và khôi phục kích thước hiển thị trước đó. Hai lượt 12–13 thử riêng 360 × 808. Server bind 127.0.0.1:8092. Mỗi AVD dùng một ánh xạ `adb reverse` cho cổng này.

Trên mỗi thiết bị, runner kiểm SHA-256 của APK đã cài bằng bản pull. Cả hai Scene làm nóng tám callback trước khi runner cho phép kết nối. Runner gửi tín hiệu một lần vào thư mục riêng của app trên A, chờ slot 0, rồi làm tương tự trên B và chờ slot 1. Cơ chế này dành cho APK chẩn đoán có cờ `STAGE3_TWO_SCENE_PROOF`.

```powershell
flutter analyze --no-pub lib/diagnostics lib/src/network/stage3_server.dart
flutter build apk --debug --no-pub --target-platform android-x64 -t lib/diagnostics/stage3_network_scene.dart --dart-define=STAGE3_TWO_SCENE_PROOF=true --dart-define=NETWORK_URL=ws://127.0.0.1:8092/room/stage3
dart compile exe tool/stage3_server.dart -o <scratch>/server.exe
node tool/stage3_two_scene_runtime.cjs <adb> emulator-5554 emulator-5556 <apk> <server.exe> <run-dir>
node tool/stage3_two_scene_evidence.cjs <run-dir>
```

## Đối chiếu

Ghép hai log `scene_applied` theo epoch, tick và revision. Đối chiếu tọa độ bóng đã nhận lẫn tọa độ đọc từ Scene, tỷ số tuyệt đối và FX. Nối birth với lệnh release được server chấp nhận theo slot và seq. Tại từng birth, so tay, chân và quả bóng với origin/feet cùng tick. Trong 24 tick đầu, tính lại vị trí bóng từ origin, vận tốc và trọng lực. Ngưỡng vị trí là 0,0001 m cho từng phép so.

Kịch bản gồm ready, cú nhảy ném 3 điểm của A, B di chuyển vào vùng 2 điểm, cancel rồi release bị từ chối, B nhảy ném 2 điểm, và quick release của A. Runner force-stop A để gây ngắt kết nối có chủ đích và kiểm trạng thái phía B. FX được đếm theo ID tại lần Scene áp dữ liệu.

## Các lượt trước và giới hạn đo

Hai lượt đầu dừng ở ADB daemon và UIAutomator. Tự kết nối khi Scene chưa làm nóng dẫn tới lỗi handshake hoặc watchdog 120 tick. Đợi callback làm nóng trên cả hai máy đã giúp nối đúng hai slot. Các lượt 6 và 7 ghi lần lượt 0:2 và 3:0 vì một cú trượt rổ. Lượt 8 và 9 dừng ở bước đợi callback của A. Sau khi khởi động nguội, lượt 10 có 78 frame chung khớp tọa độ bóng và tỷ số. Cả hai Scene áp birth tại tick 48 và 330 rồi kết thúc 3:0. Server nhận release của B sau 51 tick charge. Kịch bản mới gửi release khi trạng thái charge đã xác nhận đạt 0,53 ở A và 0,50 ở B. Điểm do luật và quỹ đạo hiện có quyết định. Số tick charge thực được ghi trong log server.

Phạm vi gồm hai AVD cục bộ với APK chẩn đoán. Không gian đo của tay và origin là tọa độ Scene. Bằng chứng FX là sự kiện Scene commit, không phải phép đo âm thanh. Ngắt kết nối dùng force-stop thay cho điều khiển UI. Vòng trận 11 điểm/3 phút, Internet và máy thật nằm ngoài phép kiểm này.

## Lượt 11

Cả hai AVD cài APK SHA-256 `4b30d3b1ea675dbede24d7cb193b39851f19028442927043c971ac1cbaed4143` và nối epoch `41b96023d10d92404738c9783bc0cdfb`. Hai Scene cùng áp ba birth, kết thúc 3:2, mỗi Scene nhận các ID hiệu ứng 1 và 2 đúng một lần. Có 59 frame trùng epoch/tick/revision với tọa độ bóng và tỷ số khớp. B nhận trạng thái disconnected khi dừng A. APK và cấu hình thiết bị được khôi phục.

| Birth | Slot | Tick / revision | Giá trị cú ném | Tick charge | Tay–origin A/B (m) | Mẫu bay 24 tick A/B | Mẫu bay chung |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 0 | 54 / 1 | 3 | 45 | 0 / 0 | 3 / 2 | 0 |
| 2 | 1 | 321 / 1 | 2 | 39 | 0 / 0 | 3 / 3 | 3 |
| 3 | 0 | 492 / 1 | 3 | 0 | 0 / 0 | 1 / 3 | 0 |

Sai số quỹ đạo lớn nhất trên các mẫu bay đã ghi của từng Scene là 2,23 × 10⁻⁷ m. Checker vẫn trả FAIL vì cú 1 và cú 3 thiếu mẫu bay sớm mà cả hai Scene cùng áp đúng tick. Log, ảnh và kết quả checker nằm tại `game/evidence-network-stage3-step3/run11`.

Lượt 12 và 13 dừng trước kết nối khi AVD A biến mất khỏi ADB. Runner đã khôi phục B. Sau mỗi lần A khởi động lại, Lead xác minh APK cài đặt bằng cách pull lại và so SHA-256 baseline `7da23a38b33567f74c0196eb9fc008a61ce58fbbc560d1567e6782cfc54af53b`. A đã bỏ override kích thước và ánh xạ thử. APK ở đường dẫn build cũng được khôi phục về cùng hash.

Lượt 14 trở lại 540 × 1212, kết thúc 3:2 với 41 frame chung. Cú 2 có ba mẫu bay sớm chung, cú 3 có hai, cú 1 thiếu. Lượt 15 thử cap 24 fps, dừng ở warmup A. Sau đó bỏ cap và để kịch bản chờ qua 60 tick ready trước khi charge lần đầu. Server và checker giữ nguyên điều kiện nghiệm thu.

## Lượt 16 đạt checker

Hai AVD nối epoch `addda1326e1f5873513fd5df7dd895ec`, sử dụng cùng APK Android x64 debug, SHA-256 `f9b7e90369439b74bc92a0c9a7858d7f45b3d467d9e3f6291f6e2eb0dc496dcb`. Asset Layered, dữ liệu nguồn và log có SHA-256 trong `game/evidence-network-stage3-step3/manifest.json`. Flutter Scene 0.24.3.

| Birth | Slot | Tick / revision | Giá trị cú ném | Tick charge | Tay–origin A/B (m) | Tick bay sớm chung |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 0 | 108 / 1 | 3 | 45 | 0 / 0 | 120, 126 |
| 2 | 1 | 387 / 1 | 2 | 48 | 0 / 0 | 396, 411 |
| 3 | 0 | 561 / 1 | 3 | 0 | 0 / 0 | 582 |

Hai cú đầu rời bóng trên không ở độ cao chân 1,05855 m. Slot 1 di chuyển từ z = 3 m tới z = 0,75 m trước cú 2 điểm. Server chấp nhận cancel seq 427 ở tick 339 và từ chối release seq 428 cùng tick. Quick release tạo đúng một birth ở tick 561. Bảng điểm cuối là 3:2, mỗi Scene áp FX ID 1 và 2 đúng một lần.

Cả 59 cặp frame cùng epoch, tick và revision khớp tọa độ bóng đọc từ Scene và tỷ số. Tại cả ba birth, vị trí bóng khớp origin, sai số tay–origin 0 m. Sai số quỹ đạo đầu lớn nhất là 1,62 × 10⁻⁷ m. Phép so sử dụng ngưỡng 10⁻⁴ m. Khi dừng A, B chuyển disconnected và server đóng phòng ở tick 663 với lý do socket ended. Ảnh ở các thời điểm chụp riêng, bằng chứng cùng tick lấy từ log.

Analyze ba tệp Dart đạt, build Android x64 debug và compile server đạt, 96/96 bài Flutter test đạt. Lead đã xem ba ảnh của lượt 16. Runner khôi phục APK cài trên A đúng SHA baseline, gỡ APK thử khỏi B, trả kích thước và bỏ ánh xạ. Lead kiểm tra lại cổng 8092, APK ở đường dẫn build và dừng hai AVD đã mở. Xem `run16/server.txt`, `run16/scene-0.jsonl`, `run16/scene-1.jsonl`, `run16/summary.json` và `run16/host-cleanup.json` trong thư mục evidence.

QA độc lập qua Orca Worker trên OpenAI xác nhận PASS cho lượt 16. QA tự ghép 59 cặp frame, tính lại sai số của ba cú và xác minh đủ 30/30 mục trong manifest. Sai số chân lớn nhất 1,91 × 10⁻¹⁰ m. QA đối chiếu tính nhất quán của hồ sơ khôi phục do Lead ghi.
