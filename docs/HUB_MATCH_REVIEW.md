# Hub 1v1 từ Figma v010

Nền `3d57712`. APK thử khởi động từ `lib/main.dart` với `LOCAL_MATCH=true` và `LOCAL_MATCH_PROOF=false`. Các nhánh offline và `NETWORK_STAGE2` vẫn có điểm vào riêng. Server Dart dùng loopback 8093 qua adb reverse trên hai AVD. Các lượt mới dùng lệnh bấm và nhập Android qua widget thật. Lượt driver Stage 3 trước đây chỉ là bằng chứng hồi quy.

## Nguồn và đối chiếu

Nguồn editable là `design/figma/source/User-revised-2026-11-12-v010.fig`, SHA-256 `9087c214cd6c0ce53102f4f109aecbbbd0b7b43cef6b4bf5cfa3e0a9f276f1aa`. Tệp gốc giữ ở workspace local. Hai ảnh đóng gói trong APK là bản sao byte của export UI01 và UI02A, theo manifest export v010. Hub giữ nguyên artwork UI01, vùng bấm và nhãn trợ năng dùng Flutter. UI02/03/05 đặt widget dữ liệu thật trên phần nền UI02A. UI04 dùng Scene 3D hiện có và lớp nút Flutter. Không lấy điểm, mã phòng, nhân vật minh họa hoặc đồng hồ mẫu của Figma làm dữ liệu chạy.

Luồng tạo/vào phòng dùng mã sáu chữ số do server cấp. Ready phản ánh hai slot. Server hiện bắt đầu ngay khi đủ hai Ready, nên không có đếm ngược 3–2–1 phía client. Kết quả xác nhận từ server dẫn về Menu. Vòng này chưa hỗ trợ chơi lại cùng phòng.

## Luật và ca biên

Kết thúc ở ngưỡng 11 hoặc deadline 180 giây đơn điệu. Kiểm thời gian tại lúc ghi điểm và từ chối ghi ở sát deadline hoặc sau đó. Lệnh gameplay đến từ deadline hoặc sau kết quả bị khóa. Hòa nếu điểm bằng nhau, rời trận xử thua bên rời, rời sảnh xóa ready. Block xử lý trên cùng mẫu bóng authority. Nếu bóng đã qua rổ, hoặc contact ở mặt phẳng rổ khi đang đi xuống, Block không thể lấy ưu tiên. Không thu hồi điểm đã chốt.

Gói HUD được kiểm trọn trước khi cập nhật dữ liệu UI. Kiểm khóa trường, epoch/mã, hai cờ ready, số Block, mốc thời gian, tính nhất quán của kết quả và chuyển phase. Kết quả đã chốt không đổi. Log HUD và frame Scene giữ riêng vì có thể tới và vẽ ở hai thời điểm khác nhau.

## Phép đo

```powershell
flutter build apk --debug --no-pub --target-platform android-x64 -t lib/main.dart --dart-define=LOCAL_MATCH=true --dart-define=LOCAL_MATCH_PROOF=false --dart-define=NETWORK_URL=ws://127.0.0.1:8093/match/local
dart compile exe tool/local_match_server.dart -o <scratch>/server.exe
node tool/stage3_two_scene_runtime.cjs <adb> emulator-5554 emulator-5556 <apk> <server> <run> hub-deadline
node tool/stage3_two_scene_runtime.cjs <adb> emulator-5554 emulator-5556 <apk> <server> <run> hub-target
```

Bằng chứng ADB ghi nhãn, tọa độ và thời gian từng thao tác, log authority để đối chiếu và ảnh thực của các màn. ADB chưa xác nhận người thao tác trực tiếp. Giữ riêng ca authority thao tác muộn, bóng bay tại deadline, Block theo thứ tự xử lý, hủy giữ ném và lỗi gói HUD. Báo kết quả và giới hạn theo từng ca sau khi chạy.

## Lượt người thao tác trực tiếp

Quang nhận hai cửa sổ AVD và thao tác trực tiếp. Lượt đầu vào cùng phòng và Ready ở cả hai máy nhưng mất phòng sau burst joystick. Log ghi 100 lệnh move của một slot trong 36 tick cuối. Executable trước sửa ghi socket ended, nên không tách được nguyên nhân đóng chỉ từ mã reason. Bản sửa cập nhật trục trong sự kiện pointer, gửi một mẫu mỗi heartbeat 50 ms và gửi tức thời khi nhận hoặc thả tay. Bổ sung thanh canh ném từ snapshot và lý do đóng riêng cho rate limit.

Lượt `manual-deadline` dùng APK SHA-256 `769006b0a8e0a438b4e4b1c71ff0f1cf1af7b973c1fb8eb32aee3fdec1468d56`. Cả hai Ready cùng epoch và nhận hòa 0–0 tại tick 6983. Đồng hồ server ghi 112.414.803 → 292.414.803 µs, chênh 180 giây. 134 frame cùng tick/revision khớp bóng và điểm. Tay sai số tối đa 0 m. Luồng trực tiếp ghi lệnh move, jump, Dash, charge/release và cancel được chấp nhận. Các Block trong lượt này bị từ chối bởi guard. Kết quả không suy từ hoạt ảnh.

Quang bàn giao lại hai AVD sau kết quả. Lead cuộn panel rồi bấm Về Menu qua ADB, lưu ảnh Hub hiện lại. Đường nút này đã chạy với input tự động. Ở cấu hình thử 1212×540, panel kết quả cần cuộn mới thấy nút Về Menu. [Log và ảnh](../game/evidence-hub-match/manual-deadline/summary.json)

## Lượt thử trước bản hoàn thiện

Sau khi Quang nhường hai AVD, `attached-target1` dùng ADB bấm các widget trên APK v3. A ghi 3 điểm, sau đó runner hết thời gian chờ cú ném tiếp theo. Ảnh cho thấy phần điều khiển tràn mép dưới. Bản v4 chỉnh bố cục và runner chờ nút Ném xuất hiện bên có quyền giữ bóng. Lần thử v4 đầu bị hộp thoại toàn màn hình của Android chặn. Hai lượt dưới đây chạy sau khi xử lý hộp thoại. [Lượt ADB v3 chưa đạt](../game/evidence-hub-match/adb-target-attempt)

## Kết quả APK v4 trên hai AVD

Windows 11, Flutter 3.47.8, Dart 3.13.7, Flutter Scene 0.24.3. Hai Android AVD API 37 x86_64 hiển thị game ở 1212×540. Server Dart chạy trên máy chủ cục bộ, cổng 8093. APK debug từ `lib/main.dart` bật `LOCAL_MATCH` và tắt `LOCAL_MATCH_PROOF`. Hai thiết bị cài cùng SHA-256 `94a5116a17f28ebcad42ab557d8db9f85c506646f9afd28d2fcbacadf226bc73` trong cả hai lượt. Server SHA-256 `87f437891bdd073684752727aa56aae75fbca52816aa663d6a3582bddac65ab1`.

| Lượt | Kết quả máy chủ | Đối chiếu hai Scene |
| --- | --- | --- |
| Đạt điểm | Slot 1 thắng 12–9 sau 126,973292 giây, tick 5383, lý do `target` | 95 cặp cùng epoch, tick và revision. 12 birth hiển thị đúng ranh giới release. Mỗi Scene áp FX 1–7 đúng một lần. |
| Hết giờ | Hòa 0–0 sau 180,000000 giây, tick 7194, lý do `deadline` | 92 cặp cùng epoch, tick và revision, không phát FX ghi điểm. Mốc kết thúc hiệu lực trùng deadline của server. |

Hai lượt v4 dùng ADB bấm widget từ Hub, tạo hoặc nhập mã, Ready, vào trận, xem kết quả và trở lại Hub. Cả hai cặp HUD kết quả khớp kết luận máy chủ. Mỗi cặp Scene đã ghép có vị trí bóng và tỷ số khớp theo log. Tại 12 birth, giá trị bóng sau khi áp Scene trùng origin server. Sai số tay lớn nhất ghi trong log là 0 m, với ngưỡng 0,0001 m. Các số này mô tả transform của Scene sau khi áp frame. Trận điểm nhận di chuyển, nhảy, Dash và ném. Nút Block đã gửi một lệnh và server từ chối theo điều kiện phòng thủ. Block thành công được xác nhận ở bài kiểm thử authority với defender đang nhảy trong tầm; chưa quan sát Block thành công qua UI của APK v4. Lượt Quang điều khiển trực tiếp dùng APK v3. [Trận điểm](../game/evidence-hub-match/ui-v4-target/summary.json) · [Trận hết giờ](../game/evidence-hub-match/ui-v4-deadline/summary.json)

Các ca authority xác nhận rời lobby xóa cả hai cờ Ready, hủy charge chặn release cũ, rời trận đang chơi xử thua và hết giờ giữ bóng đang bay ở tọa độ đã chốt. UI kết quả thay các nút gameplay; fixture riêng gửi gameplay muộn và server từ chối. Block có tiếp xúc trước khi bóng qua rổ có thể dừng cú ném. Khi bóng đã qua rổ hoặc tiếp xúc tại mặt phẳng đi xuống chưa xác lập được là sớm hơn, guard giữ kết quả ghi điểm. Fixture đối chiếu hai thứ tự xử lý quanh lần bóng qua rổ; chưa đo contact liên tục trong một tick trên AVD. Kiểm gói HUD xác nhận dữ liệu sai bị loại trước khi cập nhật, gồm ready, thời gian, blocks và chuyển phase. Kênh HUD và frame Scene có lịch áp riêng; phép thử không đo thời điểm hai kênh xuất hiện trong cùng khung vẽ.

Flutter analyze phần thay đổi và build APK v4 đã đạt. Suite Flutter cuối đạt 108/108. `tool/hub_match_evidence.cjs` kiểm lại hai lượt từ raw. Các receipt xác nhận APK kiểm thử đã gỡ trên hai AVD vốn chưa có ứng dụng, thông số hiển thị và reverse được trả về, hai AVD thử đã tắt, cổng 8093 đã đóng, APK tại đường dẫn build khớp baseline. Ảnh ghi kết quả trên giả lập; kiểm tra không bao gồm thiết bị thật, Internet hoặc kết quả render GPU theo timestamp chính xác. [Manifest](../game/evidence-hub-match/manifest.json) · [Cleanup](../game/evidence-hub-match/host-cleanup.json)

QA độc lập qua Orca xác nhận PASS hai lượt v4 trong phạm vi hai AVD cục bộ và input qua nút UI bằng ADB. QA tự ghép 95/92 cặp, đối chiếu khoảng cách tay đến origin tại 12 lần rời bóng và kiểm 61 mục manifest. Lượt v3 ghi `scene-0.jsonl` cho slot 1 và `scene-1.jsonl` cho slot 0; kết quả v3 được ghép theo slot trong log. Research Orca xác minh nguồn Figma v010. Developer Orca bàn giao phương án tích hợp và các ca biên từ lần đọc repo; Lead tích hợp và chạy thử.

## Lượt thao tác tay v4 và sửa khung Hub

Quang vào phòng và trực tiếp thử di chuyển trên hai AVD dùng SwiftShader. Server chấp nhận 67 lệnh move nhưng chỉ chạy 2319 tick trong 180 giây, tương đương 12,88 tick/giây so với 60 tick/giây danh định. Lượt kết thúc hòa 0–0 do hết giờ, không có lần rời bóng. FAIL khả năng điều khiển trong cấu hình này. Chưa nghiệm thu bằng tay trận đạt điểm, Block thành công và về Hub. Hai lượt ADB v4 trước đó giữ kết luận riêng.

Ảnh Hub ở 1212×540 cho thấy phần khuyết màn hình để lề trống bên trái nhưng khung chạm bên phải. Sửa Hub và panel dùng lề an toàn đối xứng, giữ tỷ lệ 724:280 từ Figma. Ảnh APK sửa xác nhận khung cân giữa ở cấu hình này. Analyze phần sửa và build APK debug đạt, SHA-256 `2e0ee3e0112726f2a4ac496f8d477cd7bd3e813694f3504be51f24e635981c09`.

Lượt thử kỹ thuật ngắn bằng ADB trên hai AVD GPU máy chủ chỉ tạo phòng, Ready và lấy mẫu trong trận; kết thúc phép đo bằng đóng client. Trong 8501 ms, hai Scene tiến lần lượt 246 và 252 tick, khoảng 28,9 và 29,6 tick/giây. Số này đo tiến triển frame theo tick, chưa đo FPS hay độ trễ thao tác. Tăng tốc GPU cải thiện nhịp so với lượt SwiftShader nhưng chưa đạt 60 tick/giây. Chưa bàn giao lại cho Quang để chấm thao tác tay. Cả hai lượt đã lưu log, khôi phục APK nền trên từng AVD theo SHA, tắt hai AVD và đóng cổng 8093.

## Hub toàn màn hình, rổ và thử một cửa sổ Android

Hub và các panel lấp đầy viewport bằng nền chuyển sắc. Ảnh nguyên bản v010 và vùng bấm cùng nằm trong khung có tỷ lệ 724:280, với lề an toàn đối xứng. Trong trận, Scene phủ viewport và các nút điều khiển đặt về hai mép để vùng nhân vật và rổ ở giữa nhìn rõ. Sân tập và sân mạng dùng chung hình học bảng, trụ và vành. Tâm vành lấy từ `PracticeConfig` tại (0; 3,05; −3), dùng bán kính trong 0,45 m của vùng tính điểm.

Trong trận cục bộ, chủ bóng dùng pose tay lấy từ khung đầu của clip ném khi giữ bóng, thân giữ clip Idle, Jog hoặc nhảy tương ứng. Bóng theo điểm lòng bàn tay do máy chủ tính từ pose đã chốt. Khi thả ném, máy chủ giữ nguyên quy tắc lấy origin cùng tick rồi mô phỏng quỹ đạo. Đây là hoạt ảnh mang bóng, chưa có động tác đập bóng.

Lượt thử dùng một Pixel_9a API 37 x86_64 với GPU máy chủ và peer Dart riêng trên loopback. APK `606555f473464ad25f6a73a3f7381288427860eada18a7fb89a5d11e68de3fee`, `LOCAL_MATCH_PROOF=false`. Một cú ném qua nút UI được máy chủ chấp nhận tại tick 1494, Scene và peer ghi [3,0]. Vị trí bóng khi rời tay trùng origin máy chủ, sai số tay 0 m. Bảy frame Jog với pose giữ bóng có sai số tay–bóng 0 m và 22 cặp Scene/peer cùng tick/revision khớp bóng và tỷ số. Clip dùng ADB điều khiển Android và peer tự động; chưa dùng để nghiệm thu thao tác tay. [Ảnh, clip và log](../game/evidence-hub-match/one-avd-carry)

Lượt ADB trước khi thu gọn nút tiến tới màn kết quả 3–0 sau đủ 180 giây. Bản thu gọn được kiểm ảnh trong trận và đánh dấu riêng. Hai trận ADB trên hai AVD ở bản v4 trước đây giữ nguyên phạm vi PASS. Analyze các tệp thay đổi và 12 bài kiểm liên quan luật, phòng và HUD đạt. Trận đạt điểm và Block thành công qua thao tác tay vẫn cần ghi riêng.

Để thử với một cửa sổ, khởi động `dart run tool/local_match_server.dart`, chuyển cổng 8093 đến máy chủ với `adb reverse tcp:8093 tcp:8093`, rồi mở Hub và tạo phòng. Chạy `dart run tool/hub_single_window_opponent.dart <mã phòng>` ở terminal riêng. Peer vào theo mã, tự sẵn sàng và tự ném ở lượt của nó. Người chơi chỉ thao tác trên cửa sổ Android.

### Lượt Quang chơi với một cửa sổ

Quang thao tác trực tiếp trên AVD 5554 sau khi Lead mở sảnh. Peer Dart điều khiển slot 1. Peer hết thời gian chờ trước lúc bắt đầu và được nối lại vào cùng phòng. Hai Ready được máy chủ chấp nhận trước khi đồng hồ chạy. Quang thắng 12–0 do đạt ngưỡng tại tick 5860, sau 118,677465 giây. Máy chủ, màn kết quả Android và peer cùng ghi kết quả.

Máy chủ nhận 226 lệnh di chuyển của slot 0. Có 33 mẫu Jog giữ bóng với sai số tay–bóng 0 m và 17 lần rời bóng khớp origin trên Scene. 126 cặp frame Scene/peer khớp bóng và tỷ số, mỗi bên nhận đúng sáu hiệu ứng điểm. Quang Block thành công tại tick 2163, sau release T2151 của đối thủ. Sáu frame quan sát tới lúc đổi quyền T2226 giữ tỷ số 2–0 và không có hiệu ứng điểm. [Ảnh kết quả và log](../game/evidence-hub-match/one-avd-manual)

Lượt này xác nhận thao tác tay đạt ngưỡng và Block trên một Android AVD với peer Dart. Quang xác nhận đã tự về Hub và điều khiển ổn. Lead đọc các nhãn Hub qua Android và chụp ảnh sau khi Quang trở về. APK nền đã được khôi phục và kiểm SHA-256 trực tiếp từ AVD, cùng với kích thước hiển thị và reverse. AVD và máy chủ thử đã tắt. Hai Scene Android vẫn thuộc phạm vi các lượt ADB trước đó.

QA độc lập qua Orca xác nhận PASS trận đạt ngưỡng và Block. Trên 126 cặp khung thường, tọa độ bóng trong snapshot khớp tuyệt đối; tọa độ bóng đọc lại từ Scene khớp tọa độ peer trong ngưỡng 0,0001 m, có sai khác làm tròn Float32. Tại cả 17 lần rời bóng, sai số bóng–origin và tay–origin đều bằng 0 m. Ảnh về Hub và khôi phục môi trường do Lead kiểm tra.

## Bản demo chỉnh chuyển động và HUD

Bản demo giữ nguyên model GLB và rig đã kiểm. Hai dấu chân trên sân phân biệt hai người chơi, màu bóng tách hơn khỏi màu model, HUD có vạch canh lực 60% và trạng thái kết nối. Hub, sảnh và kết quả tiếp tục dùng artwork Figma v010 cùng bố cục landscape đã chạy.

Chế độ 1v1 cục bộ pha pose thân trong 0,10 giây mô phỏng khi chuyển clip đứng, chạy, nhảy và tiếp đất. Mỗi lần đổi clip bắt đầu từ pose máy chủ đã áp gần nhất. Xương tay dùng đường chuyển tiếp riêng của carry và ném. Điểm rời bóng vẫn lấy từ bàn tay tại tick đã chốt. Đây là carry, với động tác chân chạy và tư thế tay giữ bóng từ asset hiện có.

Flutter analyze các tệp thay đổi đạt. 21 bài kiểm tập trung vào authority và luật phòng đạt. Hai bài mới kiểm chuyển đứng–chạy–dừng và khóa origin khi nhả, cùng pose bắt đầu tiếp đất khớp pose trên không trước đó.

APK debug Android x86_64 mới lưu ở `.scratch/hub-match/demo-polish/demo.apk`, SHA-256 `55de8c28cf7d1aa329141b741756fe4cf41e440855771345abb8996c7b108221`. Cấu hình build và lệnh server/peer ở trên. Bản rollback đã PASS thao tác tay lưu ở `.scratch/hub-match/one-avd/hub-carry-compact.apk`, SHA-256 `606555f473464ad25f6a73a3f7381288427860eada18a7fb89a5d11e68de3fee`, tương ứng baseline 175ce18.

Lượt ADB trên một Pixel_9a API 37 x86_64 và peer Dart dùng GPU máy chủ ở chế độ không cửa sổ. APK cùng SHA với tệp pull từ AVD. Đi từ Hub, tạo phòng, Ready, dùng joystick và nút Ném ghi 3 điểm. Lead đóng peer có chủ đích để kiểm nhánh rời trận. Máy chủ chốt 3–0 tại tick 819 và AVD về Hub bằng nút trên màn kết quả. Ghép được 14 cặp Scene/peer khớp bóng và điểm, sáu mẫu Jog giữ bóng có sai số tay–bóng 0 m, cú ném T627 có sai số tay–origin 0 m, và Scene áp FX 1 một lần. Ảnh HUD ở 1212×540 cho thấy hai dấu chân, nhân vật, rổ, các nút và vạch canh lực. Clip ghi chạy, dừng và ném qua ADB; chuyển tiếp tiếp đất đã kiểm bằng fixture. Lượt tay đạt ngưỡng 12–0 và Block thuộc bản rollback. AVD đã khôi phục APK nền theo SHA và tắt, reverse/hiển thị đã trả về baseline. [Ảnh, clip và log](../game/evidence-hub-match/demo-polish)

QA Orca độc lập xác nhận PASS tuyến đã chạy, đối chiếu 12 mục manifest và SHA của APK. QA tự ghép 14 cặp, bóng đọc lại từ Scene nằm trong ngưỡng 0,0001 m; tại lần rời bóng T627 sai số 0 m. QA quan sát sáu ảnh; ảnh form cho thấy một phần nút Quay lại bị cắt ở mép panel, dù tuyến tạo phòng hoàn thành.

APK bàn giao sau sửa form lưu ở `.scratch/hub-match/demo-entry/demo.apk`, SHA-256 `61a4766bba9865b0291ff00d29bd09be1bbc3836eabe2ffcb3a4dc2e49cddf7c`. Hai nút hành động và Quay lại nằm cùng hàng khi có đủ rộng. Analyze/build đạt. Lead kiểm đúng SHA từ AVD và dùng ADB mở từng form Tạo phòng/Vào phòng, thấy trọn nút Quay lại ở 1212×540 và bấm về Hub từ cả hai. APK nền khôi phục theo SHA, AVD tắt. Bản này chỉ thay bố cục form; phép chạy toàn tuyến có QA độc lập thuộc APK 55de8c28…8221 ở trên. [Ảnh form và biên nhận](../game/evidence-hub-match/demo-entry)

## Demo dẫn bóng, sân và trang phục thể thao

Chế độ 1v1 thêm nhịp dẫn 0,52 giây theo tick máy chủ. Tay phải hạ theo nhịp đẩy và thu, bóng tách tay, đi xuống rồi nảy trở lại. Khi dừng hoặc bắt đầu canh ném, biên độ dẫn giảm trong 0,10 giây. Máy chủ tính điểm rời bóng bằng pose tay đã chốt ở tick nhận lệnh nhả. Client áp snapshot pose, bóng và điểm. Phép dẫn dùng đường chuyển động theo nhịp được thiết kế trong mã.

Sau cú ném hoặc Block, luật đổi quyền giữ khoảng chờ hiện có. Tại ranh giới lượt mới, server đưa cả hai về spawn (−1,0,3) và (1,0,3), dọn trục di chuyển, nhảy, Dash, charge và pose tạm trước khi dựng snapshot. Điểm và đồng hồ trận tiếp tục. Hành vi sân tập offline không đổi.

Sân 3D dùng biên và tâm rổ từ cấu hình chấm điểm, thêm mặt sân, vạch biên, cung điểm và khu vực rổ. Model biến thể thể thao giữ mesh, khớp, trọng số skin và clip của Quaternius CC0. Công cụ chỉ nhóm tam giác hiện có vào các vật liệu áo, viền, quần, da, vớ và giày. SHA-256 asset hình ảnh là `42ffb50cead83eacccccfa091cb3e092d10f36213b9e2145ace82186bdda7889`. [Nguồn và quyền sử dụng](../game/offline-practice/assets/human-ual-standard/COURT_UNIFORM.md)

APK x86_64 `.scratch/hub-match/dribble-demo/demo.apk`, SHA-256 `cebb39b915c8bd4d7dce2809a13c072977288fdb51019795e7b27d56d46247db`, build từ main với `LOCAL_MATCH_PROOF=false`. Lượt ADB một AVD + Dart peer ghi cú ném UI 3 điểm ở vị trí chân x≈−1,734 m. Release T756 có sai số tay–origin và bóng–origin 0 m. Server đổi lượt ở T924; Scene nhận T927 với hai vị trí spawn khớp. 19 cặp Scene/peer khớp bóng snapshot và tỷ số. Hai mẫu Jog tách tay quan sát trên AVD có tâm thấp nhất 0,199 m; fixture authority xác nhận tâm bóng chạm bán kính 0,12 m tại sàn và kiểm cả hai người cùng lệch spawn trước reset. Sau đó Lead đóng peer để kết thúc 3–0 và bấm về Hub. Analyze, build và 22 bài kiểm liên quan đạt. APK nền khôi phục theo SHA và AVD tắt. [Ảnh, clip và log](../game/evidence-hub-match/dribble-demo)

Chạy cùng server từ source mới bằng `dart run tool/local_match_server.dart` và peer cùng mã phòng theo hướng dẫn trên. APK 0353aff giữ riêng làm rollback.

QA Orca độc lập xác nhận PASS lượt ADB một AVD và Dart peer. QA tự ghép 19 cặp, kiểm 11 mục manifest và SHA APK, đối chiếu release T756 và hai spawn trên Scene T927. Hai mẫu Jog tách tay rõ có tâm bóng khoảng 0,199 m và 0,626 m; mẫu gần tay cũng có thể còn khoảng cách nhỏ. QA xem ảnh tĩnh sân và reset, kiểm SHA của clip. Hai nhân vật mặc cùng mẫu uniform, dấu chân khác màu để phân biệt. APK chưa thử tay. Nếu bấm nhả ngay khi bóng đang nảy, điểm rời lấy ở lòng bàn tay đã chốt và bóng có thể chuyển nhanh từ quỹ đạo nảy về tay.
