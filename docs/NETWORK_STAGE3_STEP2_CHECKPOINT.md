# Network Stage 3 bước 2 — checkpoint chưa nghiệm thu

## Kết quả 29/11/2026

Bước 2 đạt PASS trong phạm vi một Scene Pixel_9a và native peer/server
loopback riêng. Xem `docs/NETWORK_STAGE3_STEP2_REVIEW.md`. Lượt nghiệm thu
đến tick 2082, tỉ số 3:2, birth tại tick 54, 330, 510, 91 cặp frame khớp
ball/score và mỗi client xử lý FX 1/2 đúng một lần. Analyze sạch, 96 test
qua, native smoke 3:2. Đã dừng app/server/peer, port 8092 hết listen và
xác minh SHA-256 bản cài lẫn build output đều là baseline 7da23a38… .
Phần dưới lưu trạng thái bàn giao cũ để đối chiếu các lượt dò lỗi.

Base f79b0b9, ngày22/11/2026. User giao riêng bước2; chưa giao hai AVD/máy thật/trận1v1 hoặc sửa luận văn. Quota live cuối92/62, reserve5%; cần reset được host xác minh trước lượt tích hợp dài tiếp theo. Mọi thay đổi bước2 còn chưa commit; không nhận Stage3 PASS.

## Đã thực hiện

- Các tệp mới stage3/pose_authority.dart, room_v2.dart, birth_timeline.dart, client_v2.dart; stage3_server.dart; diagnostic stage3_network_scene.dart; tool stage3_server/peer/transport_smoke và test stage3_authority_test. Main/offline/Stage2/lib simulation không sửa.
- Server giữ sampler riêng mỗi actor, chốt full67TRS/hand/feet, release dùng cached hand cùng T và Practice.release(displayedOrigin), nhanh cùngT thì freeze; không canonical1.8 fallback. Protocol v2 riêng, endpoint loopback8092; birth fullframe riêng trước snapshot mới.
- Timeline giữ FIFO tối đa8birth và latestordinary, không áp T vàT+n trong cùng callback; decoder kiểm hết finite/schema/TRS trước commit, score tuyệt đối/FX tại display, firstflying baseline không replay. Có snapshot bất biến sâu.
- Analyze và8test mới actualPASS (logs evidence-network-stage3-step2). Native transport smoke với server process riêng và hai nativeclient cùng process: điểm3:2, births1/2, effects1/2 mỗiclient, giữdisplay240ms. Không coi phép kiểm này là AVD.
- AVD đã render hai human thật. Khởi tạo shader trước asset dừng; nạp hai actor trước initializeStaticResources giải quyết được, marker static_ready thực. Không đổi engine/cache hoặc RAM/GPU.
- Một AVD+peer riêng nhận/applied birth1 tại tick9/revision1, handError0. Phân tích partial logs:247cặp Scene-applied/peer-received cùngepoch/tick/revision,0ball/scoremismatch,maxhanderror0. Đây là quan sát partial, không đủ acceptance toàn bộ ca yêu cầu. Scene raw events: game/evidence-network-stage3-step2/scene-quick-events.json; summary runtime-partial-summary.json.

## Finding và việc còn lại

1. Freshness waiting: chính sách Stage2 chỉ gửi một snapshot khiến v2stale; đã đổi riêng Stage3 gửi heartbeat chờ và refresh wall deadline từ packet hợp lệ dù cùng tick. Cần regression test riêng.
2. Seen watchdog ban đầu120tick làm teardown. Thử600tick chỉ để chẩn đoán, vẫn gặp teardown: trace tick1365,seen[915,762] và tick2340,seen[2316,1737]. Không nhận việc tăng ngưỡng là fix. Cần điều tra writer/IO scheduling/backpressure; peer được chạy qua PowerShell stdout redirect, có thể gây blocking/catching-up (giả thuyết, chưa chứng minh). Chuyển controller Node giữ child thực và fs.openSync stdout trực tiếp, hoặc compile kernel rồi dartvm process PID rõ, tránh pipe PS. Không nới watchdog nữa để báo đạt.
3. Server-start Node unref đầu không giữ process; đã dùng unified exec giữ process thật. Các native parent dart.exe có child dartvm.exe. Phải ghi PID thực listen, không suy PIDlauncher là server.
4. Bổ sung raw release metadata origin/velocity/feet/poseTick và actualScene hand hai phía; log hiện chỉ ball/score/handError. Chưa đủ raw fullorigin/flight matching. Cần cryptographic asset guard tại serverentry/core (hiện launcher thử có NodeSHAcheck nhưng Dartentry gọi thẳng chưaguard), explicit birth ack/backpressure thay vì chỉclientqueue8/seenwatchdog.
5. Chưa hoàn tất AVD jump/2–3score/FXonce/quick/cancel/duplicate/burst cùng một phiên ổn định; native tests không thay được. Chưa bổ sung đủ unit effects/new epoch/gap/overflow/2birth/score rollback/Jog/readyclear. Chưa QA/Cindy acceptance bước2.
6. peer --quick-proof vừa thêm sau analyze/build cuối; cần analyze lại trước acceptance. Birth logs hiện không raw sessiontoken, nhưng app log localVMURL phải redact bằng đọc UTF8 bytes trực tiếp, tránh lỗi encoding bước1. Không coi PowerShell exit1 do pidof-empty là cleanup fail; kiểm port/process/hash riêng.

## Bảo toàn và resume

Đã dừng các server/peer Dart thuộc lượt chạy và app; không còn listen8092 sau cleanup. APK installed được khôi phục từ .scratch/stage3-step2-preserve/installed-before.apk, pull lại installed-restored.apk cóSHA7da23a38b33567f74c0196eb9fc008a61ce58fbbc560d1567e6782cfc54af53b. Build output app-debug.apk trả về .scratch/stage3-preserve/app-debug-before.apk. Diagnostic APK các lượt giữ tại .scratch/stage3-step2-preserve, không overwrite baseline. Một AVD còn mở, không service mạng được để chạy. Luận văn sửa tay và brief cũ giữ nguyên.

Resume sau liveusage reset: đọc file này và checkpoint chung; kiểm Git/queues/quota; fix IO/watchdog có căn cứ và assetguard; analyze/tests bổ sung; chạy controlled separate server/nativepeer + một SceneAVD; full evidence/provenance/cleanup; QA hiện có → Lead/Cindy review. Không tự mở bước tiếp hoặc commit bản chưa được review. Thresholdhand1e-4m giữ nguyên; không clocktrận3phút từ fixedtimer.
