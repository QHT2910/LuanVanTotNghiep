# Vòng trận 1v1 cục bộ

Nền `feb14ba`. Chế độ thử `LOCAL_MATCH` trên hai AVD Android API 37 x86_64 và một server Dart trên loopback. Server thử cấp mã phòng sáu chữ số và phục vụ một phòng tại một thời điểm. Hai người cùng sẵn sàng mới bắt đầu. Chế độ offline và đường chẩn đoán Bước 3 tiếp tục dùng cấu hình cũ.

## Quy tắc đang kiểm chứng

- Server dùng `Stopwatch.elapsedMicroseconds` để xác định deadline sau 180 giây. Tick mô phỏng phục vụ chuyển động và quỹ đạo. Đồng hồ HUD đọc trạng thái server.
- Trận kết thúc nếu một người đạt ít nhất 11 điểm hoặc tới deadline. Tại deadline, server ngừng nhận thao tác và bước mô phỏng mới. Bóng đang bay giữ vị trí cuối, không ghi điểm từ các bước sau hạn. Một bước đồng bộ đã được nhận trước deadline được xử lý trọn vẹn. Nếu bằng điểm tại deadline, kết quả là hòa.
- Mất kết nối khi đang chơi xử thua bên rời. Trước khi bắt đầu, việc rời phòng xóa trạng thái sẵn sàng. Kết quả đã chốt giữ nguyên nếu người chơi rời sau đó.
- Ném chỉ cho bên đang sở hữu bóng. Đối phương có thể Block khi đang trên không, ở gần bóng đang bay và bóng chưa qua rổ. Block thành công dừng bóng tại vị trí hiện tại, giữ nguyên điểm và chuyển quyền sau khoảng reset lượt tự động. Đây là phép thử tiếp xúc tức thời theo server. Chưa có cơ chế va chạm bóng bật lại hoặc thao tác check-ball thủ công. Phòng và khả năng sẵn sàng dùng giao diện Flutter trên Scene hiện tại.

Các chính sách deadline, rời trận và Block cùng nhịp ghi điểm được báo riêng để Quang chốt. Kịch bản AVD gọi các lệnh bình thường từ client để lặp được phép đo. Bằng chứng thao tác chạm tay cần được ghi riêng nếu thực hiện.

## Lệnh kiểm

```powershell
flutter analyze --no-pub lib/src/network lib/diagnostics tool/local_match_server.dart test/local_match_clock_test.dart test/local_match_room_test.dart
flutter test --no-pub --reporter expanded
dart compile exe tool/local_match_server.dart -o <scratch>/server.exe
flutter build apk --debug --no-pub --target-platform android-x64 -t lib/diagnostics/stage3_network_scene.dart --dart-define=LOCAL_MATCH=true --dart-define=LOCAL_MATCH_PROOF=true --dart-define=NETWORK_URL=ws://127.0.0.1:8093/match/local
node tool/stage3_two_scene_runtime.cjs <adb> emulator-5554 emulator-5556 <apk> <server.exe> <run-dir> deadline
node tool/local_match_evidence.cjs <run-dir> deadline
```

Lặp hai lệnh cuối với `target` và thư mục bằng chứng riêng. Giữ nguyên 180 giây trong executable chạy thật. Bài kiểm thử đồng hồ giả kiểm exact deadline, vượt 11, điểm bất biến, lobby rời ghế và disconnect. Bài kiểm authority kiểm khóa cả di chuyển/nhảy/ném/Dash/Block sau deadline và một Block thành công bằng pose/ball của asset pinned. Nhật ký AVD và verdict được bổ sung khi hai lượt hoàn tất.

## Lượt hết giờ đầu tiên

`deadline1` đạt checker. Cả hai Scene kết quả hòa 0–0, thời gian HUD 0:00, server từ chối lệnh nhảy gửi sau kết thúc từ cả hai slot. Server ghi bắt đầu tại 92.158.832 µs và hết hạn tại 272.158.832 µs của cùng Stopwatch, chênh đúng 180 giây. Mô phỏng chỉ đi tới tick 2631 trong lượt này. Điểm dừng theo đồng hồ thực độc lập với tốc độ tick. APK thử SHA-256 `0d3fd4fa1ec56abb305a484262a3e16e6adbdaf9f8458443ce10138561290145`. Ảnh A thấy kết quả phía trên hộp thoại System UI của Android. Ảnh B hiển thị trọn HUD kết quả. [Log và ảnh](../game/evidence-local-match/deadline1/summary.json)

`target1` không đạt nhánh kết thúc bằng điểm. Server chấp nhận các thao tác move, Dash, jump và release, nhưng chín cú ghi trong log đều trượt. Release đến sau 51–66 tick charge. Lượt kiểm dừng do hết ngân sách của runner. Khi runner dừng A để cleanup, server gửi kết quả xử thua do mất kết nối cho B. Lượt kế tiếp điều chỉnh kịch bản gửi release khi nhận snapshot mới, giữ nguyên logic tính điểm và deadline.

`target2` ghi 6–8 trước hạn chờ của runner. `target3` bị stale snapshot ở B. Lead giảm việc dựng lại HUD khi điểm, quyền bóng và giây hiển thị giữ nguyên, khởi động nguội hai AVD và giữ timeout mạng. Kịch bản thử tự hiệu chỉnh thời điểm gửi release từ mức charge ghi ở frame cú ném đã nhận. Thay đổi này thuộc driver kiểm thử, không áp dụng cho thao tác của người chơi.

## Lượt kết thúc bằng điểm

`target4` đạt checker. Slot A thắng **12–4** sau **114,937802 giây**, tại tick 1609. Cả hai Scene có cùng kết quả, 61 frame chung khớp vị trí bóng và tỷ số, sáu FX ID từ 1 đến 6 áp đúng một lần mỗi Scene. Sai số tay tối đa 0 m. Server ghi các lệnh di chuyển, Dash, nhảy và ném được chấp nhận, sau đó từ chối nhảy ở cả hai slot tại tick 1609. APK SHA-256 `b8e72a0994a8838b447080fd802de4797bbcb1c58821d7eeea3861b92480de0a`. Ảnh A có cảnh báo Pixel Launcher che một phần Scene nhưng HUD kết quả đọc được. Ảnh B đọc được toàn HUD. [Log và ảnh](../game/evidence-local-match/target4/summary.json)

## Lượt hết giờ trên cùng APK

`deadline4` dùng chính APK của `target4`. Hai Scene cùng hòa **0–0** tại 0:00. Đồng hồ server ghi 63.685.317 → 243.685.317 µs, đúng 180 giây, tại tick mô phỏng 2311. Checker ghép được 97 frame chung, vị trí bóng và tỷ số khớp, sai số tay tối đa 0 m. Server từ chối nhảy của cả hai slot tại tick kết thúc. Ảnh A có cảnh báo Pixel Launcher che một phần Scene, HUD kết quả vẫn đọc được. [Log và ảnh](../game/evidence-local-match/deadline4/summary.json)

## Block và mất kết nối

Lượt `block4` ghi release ở tick 201 và Block bị từ chối ở tick 210 khi người phòng thủ không còn ở trong vùng tiếp xúc. Cho B đứng gần đường bóng hơn và A ném từ mặt sân trong driver thử. Vùng Block, luật tính điểm, client và executable server giữ nguyên.

Lượt `block5` ghi release ở tick 219, Block của B được chấp nhận ở tick 231. Hai Scene nhận bộ đếm một Block và áp trạng thái 0–0. Server chuyển quyền sang B ở tick 294. Runner dừng A khi dọn lượt và B nhận kết quả thắng do mất kết nối ở tick 303, với tỷ số vẫn 0–0. APK của ca Block khác APK hai trận vì thay đổi riêng driver thử, SHA-256 `68c2b29f450cf21442190f8a788abfcbd897c9527f1c87ef2179b25cd4e3ad25`, được cài giống nhau trên cả hai AVD. [Log và ảnh Block](../game/evidence-local-match/block5/summary.json)

## Các cổng kiểm và cleanup

Flutter Scene 0.24.3, Android API 37 x86_64, Windows build 26200, server cục bộ cổng 8093. Analyze, build và 102/102 bài Flutter test đạt. Lead xem hai ảnh ở mỗi trận và hai ảnh Block. Pixel Launcher của A che một phần Scene trong các ảnh cuối. Bằng chứng vị trí đồng bộ dùng log cùng tick, kết quả HUD dùng ảnh và log.

Runner khôi phục APK trên A, gỡ khỏi B vì ban đầu chưa cài, trả kích thước màn hình và bỏ adb reverse. Lead xác minh hash baseline của APK tại đường dẫn build, dừng hai AVD đã mở và xác minh không còn server listen cổng 8093. Hồ sơ công khai chỉ giữ tên tệp backup trong receipt. [Cleanup](../game/evidence-local-match/host-cleanup.json) · [Manifest](../game/evidence-local-match/manifest.json)

QA Orca OpenAI xác nhận PASS trong phạm vi hai AVD và driver. QA tự ghép 61, 97 và 14 frame tương ứng target4, deadline4 và block5, xác minh 37/37 mục manifest, và xác nhận B nhận kết quả khi A dừng. Deadline đo theo thời điểm hết hạn hiệu lực trên Stopwatch. Phép đo chưa định lượng độ trễ từ server tới lúc HUD vẽ kết quả.

Gói HUD riêng kiểm epoch, mã phòng, phase, khoảng thời gian còn lại, miền winner và điểm cuối. Trường ready, số lần Block, các mốc thời gian và chuyển phase chưa có mức kiểm schema và bất biến như snapshot BirthTimeline. Ba lượt lưu không ghi lỗi giao thức hoặc chuẩn bị Scene. Phạm vi QA là driver thử cục bộ. Thao tác chạm tay, thiết bị thật, Internet và chính sách sản phẩm cuối còn ngoài nghiệm thu này.
