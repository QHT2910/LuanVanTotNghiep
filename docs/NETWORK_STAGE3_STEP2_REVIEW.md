# Network Stage 3 Bước 2

**Kết luận PASS cho phạm vi chẩn đoán Bước 2.** Runner và bộ đối chiếu
đều thoát mã 0. Scene và peer hiển thị tỉ số 3:2 với hai cú ghi điểm
trên không, một quick release và đúng một lần xử lý mỗi ID score FX.

Ngày 29/11/2026, base `f79b0b9`. Phạm vi kiểm chứng gồm một Scene AVD
Pixel_9a (`emulator-5554`), một Dart native peer và một Dart native server
riêng trên loopback TCP 8092. Native smoke dùng hai client Dart trong một
tiến trình riêng. Kết quả native smoke và unit test được ghi riêng với
kết quả Scene AVD.

## Điều kiện và phương pháp

- Server kiểm SHA-256 của GLB trước khi listen. Client chờ heartbeat 250 ms
  khi phòng chỉ có một peer. Khi phòng sẵn sàng, server giữ một snapshot
  thường chờ `seen`, ưu tiên birth và đợi ACK birth đã hiển thị trước khi
  gửi snapshot thường tiếp theo. Watchdog trở về 120 tick.
- Runner Node giữ PID thật của executable Dart AOT và ghi stdout/stderr
  trực tiếp vào file descriptor. Cách chạy này loại PowerShell redirect
  khỏi hai tiến trình mạng. Các lần chạy thay đồng thời cơ chế gửi snapshot
  và cách thu log, nên chưa cô lập được nguyên nhân duy nhất của watchdog cũ.
- Cú 3 điểm dùng tùy chọn chẩn đoán `STAGE3_AIR_PROOF` trên AVD để điều
  khiển thao tác charge, jump và release qua cùng đường gửi input của UI.
  Cú 2 điểm và các ca cancel, duplicate và burst do native peer phát input.
  Quick release dùng ADB tap lên nút Hold/release sau khi quyền ném trở về AVD.
- Bộ đối chiếu ghép các frame theo epoch, tick và revision. Tại birth, nó
  so payload server với hai client, đối chiếu tay Scene với origin, so X/Z
  chân và độ cao nhân vật với releaseFeet và releasePlayerY, rồi dùng
  origin/velocity/gravity để tính lại mẫu quỹ đạo 24 tick đầu. Ngưỡng sai số
  ấn định là 0,0001 m. Score FX được đếm theo ID tại lần hiển thị.

## Lệnh chạy

Chạy từ `game/offline-practice`. Runner dùng bản APK baseline đã pull và
xác minh checksum trước khi build cài. Các executable, APK và bản pull
kiểm tra khôi phục nằm dưới `.scratch/stage3-step2-preserve`.

```powershell
flutter pub get --offline
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
flutter build apk --debug --no-pub -t lib/diagnostics/stage3_network_scene.dart --dart-define=STAGE3_AIR_PROOF=true
$out = '../../.scratch/stage3-step2-preserve'
dart compile exe tool/stage3_server.dart -o "$out/server.exe"
dart compile exe tool/stage3_peer.dart -o "$out/peer.exe"
dart compile exe tool/stage3_transport_smoke.dart -o "$out/smoke.exe"
$adb = "$env:LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"
node tool/stage3_runtime.cjs $adb emulator-5554 $out 128 2298
node tool/stage3_evidence.cjs
```

## Evidence

Thư mục `game/evidence-network-stage3-step2` chứa `resume-server.txt`
(input, turn, birth, teardown), `resume-peer.txt` (receipt và display),
`resume-scene.jsonl` (receipt và Scene apply), `resume-native-raw.json`
(hai native client), `resume-native.txt`, `resume-runner.txt`,
`resume-summary.json` và ảnh Scene. Log Scene lọc theo marker
`stage3_scene` để giữ sự kiện chẩn đoán. Các log lần thử trước được giữ
cùng thư mục, trong đó có lượt sai tọa độ ADB, lượt charge theo thời gian
thực trượt 3 điểm và các lượt thử ngưỡng charge. Kết quả nghiệm thu dùng
cặp server/peer/Scene của cùng lượt chạy.

## Kết quả runtime Scene AVD

Epoch `63b6f2ed4daf72f1d2d424ec41dff817`. Hai human được nạp,
`static_ready` xuất hiện và Scene render trên AVD. APK chẩn đoán có
SHA-256 `5d31656b5874a45d4bbe1da78cb80b3513ae5ae6f4e58fc7446a0d34ede2a588`.

| Ca | Tick và kết quả | Sai số |
| --- | --- | --- |
| AVD jump shot 3 điểm | Birth 1, tick 54/rev 1, seq 24, charge 45 tick, cao 1,05855 m | Origin 0 m, chân 1,91×10⁻¹⁰ m, quỹ đạo 1,44×10⁻¹⁵ m trên 2 mẫu |
| Peer jump shot 2 điểm | Birth 2, tick 330/rev 1, seq 120, charge 45 tick, cao 0,6396375 m | Origin 0 m, chân 2,98×10⁻⁸ m, quỹ đạo 4,48×10⁻¹⁶ m trên 2 mẫu |
| AVD quick release | Birth 3, tick 510/rev 1, charge seq 185 và release seq 186 cùng tick | Origin 0 m, chân 0 m, quỹ đạo 2,39×10⁻¹⁵ m trên 3 mẫu |
| Cancel rồi release | Peer hủy tại tick 285, seq 101. Release seq 102 bị từ chối | 0 birth |
| Duplicate/burst | Peer lặp seq 120. Năm lệnh seq 121–125 bị từ chối tại tick 330 | 0 birth bổ sung |

- 91 cặp frame cùng epoch/tick/revision khớp tuyệt đối ball và scores.
  Sai số tay Scene lớn nhất 0 m. Mỗi client hiển thị birth 1, 2, 3 một
  lần và trước tick tiếp theo. Nguồn velocity, origin, feet và độ cao
  cho từng birth được lưu đầy đủ trong `resume-summary.json` và raw log.
- Scene và peer đều xử lý score FX ID 1 và 2 đúng một lần. Bằng chứng
  FX là ID tại display commit và bộ đếm HUD. Hiệu ứng đồ họa hoặc âm
  thanh riêng nằm ngoài phép đo này.
- Sau quick release, runner quan sát thêm 30 giây. Scene đến tick 2082,
  không thấy watchdog teardown hoặc lỗi protocol trong lượt này.
- Các lượt dò ngưỡng đã có cú trượt do thời lượng charge thực tế lệch
  khỏi vùng ghi điểm. Lượt nghiệm thu dùng ngưỡng charge chẩn đoán 0,45
  cho AVD và 0,51 cho peer. Kết quả chứng minh lượt chạy ghi trong
  evidence, với độ lặp lại của cách bấm chưa được đo.

## Native test và QA

- `flutter analyze --no-pub` sạch. `flutter test --no-pub --reporter expanded`
  đạt 96 test, trong đó 13 test Bước 2. Các ca bổ sung xác minh kiểm tra
  SHA-256 của GLB, heartbeat chờ, FIFO tám birth và từ chối birth thứ chín,
  watermark/gap/score rollback/epoch mới, chuyển Jog và xóa pose freeze
  khi reset. Hai CJS runner/đối chiếu qua `node --check`.
- Native smoke đạt 3:2, births 1/2 và effects 1/2 trên cả hai client.
  Giữ display 240 ms sau khi nhận birth để kiểm tra server giữ snapshot
  thường cho đến khi birth được hiển thị.
- QA đọc độc lập kiểm tra ACK, watchdog, nguồn sai số chân và cách thu
  evidence. Runner nghiệm thu lọc logcat theo PID Scene. Bộ đối chiếu
  kiểm tra cả trạng thái không mang trường epoch.

## Cleanup

Dừng ba tiến trình AOT thuộc lượt chạy và force-stop app. AVD
`emulator-5554` còn mở. TCP 8092 không còn listen. APK cài trên AVD sau
khi pull lại và APK build sau khi khôi phục đều có SHA-256
`7da23a38b33567f74c0196eb9fc008a61ce58fbbc560d1567e6782cfc54af53b`.
Phạm vi nghiệm thu dừng tại Bước 2.
