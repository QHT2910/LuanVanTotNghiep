import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart' as fs;
import 'package:vector_math/vector_math.dart' as v;

import '../src/presentation/human_actor.dart';
import '../src/presentation/match_court.dart';
import '../src/presentation/figma_hub.dart';
import '../src/network/stage3/client_v2.dart';
import '../src/simulation/config.dart';
import 'hand_cpu.dart' show HandCpu;
import 'local_match_proof.dart';
import 'stage3_two_scene_proof.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: NetworkHuman()));
}

class NetworkHuman extends StatefulWidget {
  const NetworkHuman({super.key, this.hubCreate});
  final bool? hubCreate;
  @override
  State<NetworkHuman> createState() => _NetworkHuman();
}

class _NetworkHuman extends State<NetworkHuman> with WidgetsBindingObserver {
  fs.Scene? scene;
  final actors = <HumanActor>[], nodes = <List<fs.Node>>[];
  final playerMarkers = <fs.Node>[];
  int? previousOwner;
  fs.Node? ball;
  Stage3Client? client;
  String status = 'preparing';
  static const localMatch = bool.fromEnvironment('LOCAL_MATCH');
  static const matchProofEnabled = bool.fromEnvironment('LOCAL_MATCH_PROOF');
  LocalMatchProof? matchProof;
  final roomInput = TextEditingController();
  Map<String, Object?>? matchState;
  String? matchHudScore;
  int? chargePointer;
  bool get canPlay =>
      !background &&
      (!localMatch ||
          (client?.closed == false && matchState?['phase'] == 'running'));
  bool get fromHub => widget.hubCreate != null;
  bool hubCreating = true, hubConnecting = false;
  String? roomError;
  bool get ownsBall => client?.timeline?.displayed?.core.owner == client?.slot;
  int fx = 0;
  TwoSceneProof twoScene = TwoSceneProof();
  static const twoSceneEnabled = bool.fromEnvironment('STAGE3_TWO_SCENE_PROOF');
  int warmupFrames = 0;
  bool checkingStart = false;
  Duration lastStartCheck = Duration.zero;
  int? proofChargeTick;
  bool proofJumped = false, proofReleased = false;
  final camera = fs.PerspectiveCamera(
    position: v.Vector3(0, 7, 11),
    target: v.Vector3(0, 1.55, -.45),
    fovNear: .1,
    fovFar: 80,
  );
  bool leaving = false, background = false;
  @override
  void initState() {
    super.initState();
    hubCreating = widget.hubCreate ?? true;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      prepare();
    });
  }

  bool get alive => mounted && !leaving;
  void log(Map<String, Object?> e) =>
      debugPrintSynchronously('stage3_scene ${jsonEncode(e)}');
  fs.UnlitMaterial color(double r, double g, double b) =>
      fs.UnlitMaterial()..baseColorFactor = v.Vector4(r, g, b, 1);
  Future<void> prepare() async {
    try {
      log({'event': 'mode', 'mode': 'NETWORK_STAGE3_AUTHORITY_HAND_V2'});
      if (!alive) return;
      final asset = await rootBundle.load(HumanActor.asset);
      final data = HandCpu(
        asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
      );
      for (var i = 0; i < 2; i++) {
        final a = await HumanActor.load(
          alive: () => alive,
          log: (_) {},
          visualAsset: fromHub ? HumanActor.uniformAsset : HumanActor.asset,
        );
        if (a == null) return;
        actors.add(a);

        final all = HumanActor.walk(a.model)
            .where((n) => !identical(n, a.model))
            .toList();
        nodes.add([
          for (final n in data.nodes)
            all.singleWhere((actual) => actual.name == n['name']),
        ]);
      }
      log({'event': 'actors_loaded_before_static'});
      await fs.Scene.initializeStaticResources().timeout(
        const Duration(seconds: 30),
      );
      log({'event': 'static_ready'});
      final s = fs.Scene()..antiAliasingMode = fs.AntiAliasingMode.none;
      scene = s;
      for (final a in actors) {
        s.add(a.node);
      }
      if (fromHub) {
        for (final (r, g, b) in [(0.28, 0.77, 1.0), (0.95, 0.86, 0.60)]) {
          final marker = fs.Node(
            mesh: fs.Mesh(fs.DiscGeometry(radius: .28), color(r, g, b)),
          );
          playerMarkers.add(marker);
          s.add(marker);
        }
      }
      s.add(matchCourt(const PracticeConfig(), color));
      ball = fs.Node(
        mesh: fs.Mesh(
          fs.SphereGeometry(radius: .12, segments: 16, rings: 8),
          color(.85, .24, .045),
        ),
      );
      s.add(ball!);
      if (!alive) return;
      if (!twoSceneEnabled && !localMatch) connect();
      setState(() {});
    } catch (e) {
      log({'event': 'prepare_error', 'reason': e.runtimeType.toString()});
      if (alive) setState(() => status = 'Scene preparation failed');
    }
  }

  void connect({bool create = false}) {
    if (!alive || background || scene == null || actors.length != 2) return;
    if (fromHub &&
        !create &&
        !RegExp(r'^\d{6}$').hasMatch(roomInput.text.trim())) {
      setState(() => roomError = 'Nhập mã phòng gồm 6 chữ số');
      return;
    }
    client?.close('reconnect');
    chargePointer = null;
    joystickPointer = null;
    joystickOffset = Offset.zero;
    matchState = null;
    matchHudScore = null;
    fx = 0;
    twoScene = TwoSceneProof();
    proofChargeTick = null;
    proofJumped = proofReleased = false;
    late final Stage3Client c;
    c = Stage3Client(
      (s) {
        log({'event': 'status', 'status': s});
        if (alive && identical(client, c))
          setState(() {
            status = s;
            hubConnecting = false;
            if (fromHub && s != 'connected' && matchState == null) {
              roomError = s == 'room not found'
                  ? 'Không tìm thấy phòng. Kiểm tra lại mã.'
                  : s == 'room unavailable'
                  ? 'Phòng đã đầy hoặc không thể tham gia.'
                  : 'Kết nối bị gián đoạn. Hãy thử lại.';
            }
          });
      },
      (e) {
        if (alive && identical(client, c)) {
          log(e);
          if (matchProof != null &&
              matchState?['phase'] == 'running' &&
              e['event'] == 'received') {
            matchProof!.receive(c, matchState!);
          } else if (twoSceneEnabled) {
            twoScene.receive(c);
          } else if (const bool.fromEnvironment('STAGE3_AIR_PROOF')) {
            airProof(c);
          }
        }
      },
      onMatchState: localMatch
          ? (state) {
              if (!alive || !identical(client, c)) return;
              log({'event': 'match_state', 'slot': c.slot, ...state});
              if (state['phase'] != 'running') {
                c.x = c.z = 0;
                chargePointer = null;
                joystickPointer = null;
                joystickOffset = Offset.zero;
              }
              final previous = matchState;
              final changed =
                  previous == null ||
                  previous['phase'] != state['phase'] ||
                  matchSeconds(previous) != matchSeconds(state) ||
                  !listEquals(
                    previous['ready'] as List?,
                    state['ready'] as List?,
                  );
              matchState = state;
              if (changed) setState(() {});
              if (state['phase'] != 'running') matchProof?.receive(c, state);
            }
          : null,
    );
    client = c;
    const address = String.fromEnvironment(
      'NETWORK_URL',
      defaultValue: localMatch
          ? 'ws://10.0.2.2:8093/match/local'
          : 'ws://10.0.2.2:8092/room/stage3',
    );
    c.connect(
      localMatch
          ? Uri.parse(address)
                .replace(
                  queryParameters: create
                      ? {'create': '1'}
                      : {'code': roomInput.text.trim()},
                )
                .toString()
          : address,
    );
    if (localMatch)
      setState(() {
        status = 'Đang kết nối';
        hubConnecting = true;
        roomError = null;
      });
  }

  // Drive the same input channel as the controls using confirmed server ticks.
  void airProof(Stage3Client c) {
    final frame = c.timeline?.received;
    if (proofReleased ||
        c.slot != 0 ||
        frame == null ||
        !frame.core.ready ||
        frame.core.owner != 0)
      return;
    final start = proofChargeTick;
    if (start == null) {
      if (c.send('charge')) proofChargeTick = frame.tick;
    } else if (!proofJumped && frame.core.players[0].charge >= .23) {
      proofJumped = c.send('jump');
    } else if (proofJumped && frame.core.players[0].charge >= .45) {
      proofReleased = c.send('release');
    }
  }

  // Sole runtime Scene writer. No HumanActor.setPose, Practice.advance, or client ballistic extrapolation.
  void tick(Duration elapsed, double delta) {
    if (!alive || background || scene == null) return;
    if ((twoSceneEnabled || matchProofEnabled) && client == null) {
      if (warmupFrames < 8) {
        if (++warmupFrames == 8) log({'event': 'two_scene_warm'});
      } else if (!checkingStart &&
          elapsed - lastStartCheck >= const Duration(milliseconds: 250)) {
        lastStartCheck = elapsed;
        checkStart();
      }
    }
    if (client?.closed == true) {
      scene!.update(0);
      return;
    }
    final commit = client?.timeline?.next();
    if (commit != null) {
      final f = commit.frame, poses = f.data['poses']! as List<Object?>;
      if (fromHub) chargeLevel.value = f.core.players[client!.slot].charge;
      double maxHandError = 0;
      for (var slot = 0; slot < 2; slot++) {
        final pose = poses[slot]! as Map<String, Object?>,
            local = pose['local']! as List<Object?>,
            feet = (pose['feet']! as List<Object?>).cast<double>();
        actors[slot].node.position = v.Vector3.array(feet);
        if (playerMarkers.isNotEmpty) {
          playerMarkers[slot].position = v.Vector3(feet[0], .007, feet[2]);
        }
        actors[slot].node.rotation = v.Quaternion.axisAngle(
          v.Vector3(0, 1, 0),
          pose['yaw']! as double,
        );
        for (var i = 0; i < 67; i++) {
          final trs = local[i]! as List<Object?>,
              q = (trs[1]! as List<Object?>).cast<double>();
          final node = nodes[slot][i];
          node.position = v.Vector3.array(
            (trs[0]! as List<Object?>).cast<double>(),
          );
          node.rotation = v.Quaternion(q[0], q[1], q[2], q[3]);
          node.scale = v.Vector3.array(
            (trs[2]! as List<Object?>).cast<double>(),
          );
        }
      }
      ball!.position = v.Vector3(f.core.ball.x, f.core.ball.y, f.core.ball.z);
      scene!.update(0);
      for (var slot = 0; slot < 2; slot++) {
        final p = poses[slot]! as Map<String, Object?>,
            expected = v.Vector3.array(
              (p['hand']! as List<Object?>).cast<double>(),
            ),
            e = actors[slot].handWorld().distanceTo(expected);
        if (e > maxHandError) maxHandError = e;
      }
      fx += commit.effects.length;
      final ownerPose = poses[f.core.owner]! as Map<String, Object?>;
      final held = f.core.phase == 'ready' || f.core.phase == 'charging';
      final newTurn = previousOwner != null && previousOwner != f.core.owner;
      previousOwner = f.core.owner;
      log({
        'event': 'scene_applied',
        'epoch': client!.epoch,
        'tick': f.tick,
        'revision': f.revision,
        'birthId': commit.birthId,
        'ball': f.data['ball'],
        'actualBall': ball!.position.storage.toList(),
        'shotKey': f.core.shotKey,
        'ready': f.core.ready,
        'scores': f.core.scores,
        'effectIds': [for (final e in commit.effects) e.id],
        'handErrorMetres': maxHandError,
        if (held)
          'ballHandGapMetres': actors[f.core.owner].handWorld().distanceTo(
            ball!.position,
          ),
        if (held) 'ownerBody': ownerPose['body'],
        if (held) 'ownerArms': ownerPose['arm'],
        if (held) 'owner': f.core.owner,
        if (commit.birthId != null)
          'sceneHands': [
            for (final actor in actors) actor.handWorld().storage.toList(),
          ],
        if (commit.birthId != null || newTurn)
          'sceneFeet': [
            for (final actor in actors) actor.node.position.storage.toList(),
          ],
        if (newTurn) 'newTurn': true,
      });
      if (localMatch) {
        final score = '${f.core.owner}:${f.core.scores.join(':')}';
        if (matchHudScore != score) setState(() => matchHudScore = score);
      } else if (twoSceneEnabled) {
        final nextStatus =
            'slot ${client!.slot} | ${f.core.scores.join(':')} | FX $fx';
        if (status != nextStatus) setState(() => status = nextStatus);
      } else {
        setState(
          () => status =
              'tick ${f.tick}:${f.revision} | ${f.core.scores.join(':')} | FX $fx',
        );
      }
    } else {
      scene!.update(0);
    }
  }

  Future<void> checkStart() async {
    checkingStart = true;
    final signal = File(
      '/data/user/0/com.example.offline_practice/stage3-start',
    );
    try {
      if (await signal.exists() && alive && !background && client == null) {
        final command = matchProofEnabled
            ? (await signal.readAsString()).trim().split(':')
            : null;
        await signal.delete();
        if (!alive || background || client != null) return;
        if (command == null) {
          connect();
        } else if (command.length == 2 &&
            {'target', 'deadline', 'block'}.contains(command[0])) {
          matchProof = LocalMatchProof(command[0]);
          roomInput.text = command[1];
          connect(create: command[1] == 'create');
        }
      }
    } on FileSystemException {
      log({'event': 'prepare_error', 'reason': 'two-scene start signal'});
    } finally {
      checkingStart = false;
    }
  }

  Widget move(String label, double x, double z) => Listener(
    onPointerDown: (_) {
      final c = client;
      if (c != null && canPlay) {
        c.x = x;
        c.z = z;
        c.send('move');
      }
    },
    onPointerUp: (_) {
      final c = client;
      if (c != null) {
        c.x = 0;
        c.z = 0;
        c.send('move');
      }
    },
    onPointerCancel: (_) {
      final c = client;
      if (c != null) {
        c.x = 0;
        c.z = 0;
        c.send('move');
      }
    },
    child: SizedBox(width: 64, height: 48, child: Center(child: Text(label))),
  );
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    background = state != AppLifecycleState.resumed;
    if (background) {
      chargePointer = null;
      joystickPointer = null;
      joystickOffset = Offset.zero;
      client?.close('background disconnected');
    }
    if (alive) setState(() {});
  }

  @override
  void dispose() {
    leaving = true;
    WidgetsBinding.instance.removeObserver(this);
    client?.close('disposed');
    roomInput.dispose();
    chargeLevel.dispose();
    scene?.removeAll();
    for (final a in actors) {
      a.dispose();
    }
    scene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          if (scene != null && actors.length == 2)
            Positioned.fill(
              child: fs.SceneView(scene!, camera: camera, onTick: tick),
            ),
          if (fromHub &&
              (matchState?['phase'] != 'running' || client?.closed == true))
            Positioned.fill(child: hubPanel(context))
          else
            SafeArea(
              child: Column(
                children: [
                  if (fromHub)
                    hubMatchBar(context)
                  else if (localMatch)
                    matchHud()
                  else
                    Text('STAGE3 V2 human authority diagnostic | $status'),
                  const Spacer(),
                  if (fromHub)
                    hubControls()
                  else
                    Wrap(
                      children: [
                        move('Left', 1, 0),
                        move('Right', -1, 0),
                        move('Up', 0, -1),
                        move('Down', 0, 1),
                        if (!localMatch)
                          TextButton(
                            onPressed: background ? null : connect,
                            child: const Text('Connect'),
                          ),
                        TextButton(
                          onPressed: canPlay
                              ? () => client?.send('jump')
                              : null,
                          child: const Text('Jump'),
                        ),
                        if (localMatch) ...[
                          TextButton(
                            onPressed: canPlay
                                ? () => client?.send('dash')
                                : null,
                            child: const Text('Dash'),
                          ),
                          if (!ownsBall)
                            TextButton(
                              onPressed: canPlay
                                  ? () => client?.send('block')
                                  : null,
                              child: const Text('Block'),
                            ),
                        ],
                        if (!localMatch || ownsBall)
                          Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: (e) {
                              if (canPlay &&
                                  chargePointer == null &&
                                  client?.send('charge') == true)
                                chargePointer = e.pointer;
                            },
                            onPointerUp: (e) {
                              if (chargePointer != e.pointer) return;
                              chargePointer = null;
                              if (canPlay) client?.send('release');
                            },
                            onPointerCancel: (e) {
                              if (chargePointer != e.pointer) return;
                              chargePointer = null;
                              client?.send('cancel');
                            },
                            child: const SizedBox(
                              width: 100,
                              height: 48,
                              child: Center(child: Text('Hold/release')),
                            ),
                          ),
                        TextButton(
                          onPressed: canPlay
                              ? () => client?.send('cancel')
                              : null,
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<int> get hubScores =>
      (matchState?['finalScores'] as List?)?.cast<int>() ??
      client?.timeline?.displayed?.core.scores ??
      const [0, 0];

  Widget hubButton(
    String label,
    VoidCallback? action, {
    bool primary = false,
  }) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: primary ? figmaOrange : figmaBlue,
      foregroundColor: primary ? Colors.white : figmaNavy,
      minimumSize: const Size(50, 31),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
    ),
    onPressed: action,
    child: Text(label, textAlign: TextAlign.center),
  );

  void leaveHubRoom(BuildContext context) {
    chargePointer = null;
    client?.x = 0;
    client?.z = 0;
    client?.close('left room');
    Navigator.of(context).pop();
  }

  Widget hubPanel(BuildContext context) {
    final state = matchState;
    final slot = client?.slot ?? 0;
    final scores = hubScores;
    if (state?['phase'] == 'finished') {
      final title = state!['winner'] == null
          ? 'HÒA'
          : state['winner'] == slot
          ? 'BẠN THẮNG'
          : 'BẠN THUA';
      final reason = switch (state['reason']) {
        'target' => 'Đạt ngưỡng điểm',
        'deadline' => 'Hết giờ',
        _ => 'Đối thủ đã rời trận',
      };
      return FigmaMatchPanel(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              hubScore('BẠN', scores[slot]),
              hubScore('ĐỐI THỦ', scores[1 - slot]),
            ],
          ),
          Text(reason),
          hubButton('VỀ MENU', () => leaveHubRoom(context), primary: true),
        ],
      );
    }
    if (state?['phase'] == 'lobby' && client?.closed == false) {
      final ready = (state!['ready'] as List).cast<bool>();
      return FigmaMatchPanel(
        children: [
          Text(
            'MÃ PHÒNG: ${state['code']}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              hubScore('BẠN', ready[slot] ? 'SẴN SÀNG' : 'CHƯA SẴN SÀNG'),
              hubScore(
                'ĐỐI THỦ',
                ready[1 - slot] ? 'SẴN SÀNG' : 'CHƯA SẴN SÀNG',
              ),
            ],
          ),
          const Text('Đang chờ hai người sẵn sàng'),
          Wrap(
            spacing: 10,
            children: [
              hubButton(
                ready[slot] ? 'HỦY SẴN SÀNG' : 'SẴN SÀNG',
                () => client?.send('ready', ready: !ready[slot]),
                primary: true,
              ),
              hubButton('RỜI PHÒNG', () => leaveHubRoom(context)),
            ],
          ),
        ],
      );
    }
    return FigmaMatchPanel(
      children: [
        Wrap(
          spacing: 8,
          children: [
            hubButton(
              'TẠO PHÒNG',
              hubConnecting
                  ? null
                  : () => setState(() {
                      hubCreating = true;
                      roomError = null;
                    }),
            ),
            hubButton(
              'VÀO PHÒNG',
              hubConnecting
                  ? null
                  : () => setState(() {
                      hubCreating = false;
                      roomError = null;
                    }),
            ),
          ],
        ),
        if (hubCreating)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Tạo phòng và chia sẻ mã cho bạn bè'),
          )
        else
          TextField(
            controller: roomInput,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Mã phòng',
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            ),
          ),
        if (roomError != null)
          Text(roomError!, style: const TextStyle(color: Color(0xffffaa91))),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            hubButton(
              hubConnecting
                  ? 'ĐANG KẾT NỐI'
                  : hubCreating
                  ? 'TẠO PHÒNG'
                  : 'VÀO PHÒNG',
              scene == null || hubConnecting
                  ? null
                  : () => connect(create: hubCreating),
              primary: true,
            ),
            hubButton('QUAY LẠI', () => leaveHubRoom(context)),
          ],
        ),
      ],
    );
  }

  Widget hubScore(String label, Object value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    margin: const EdgeInsets.symmetric(vertical: 4),
    decoration: BoxDecoration(
      color: figmaBlue,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: figmaNavy,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text('$value', style: const TextStyle(color: figmaNavy, fontSize: 12)),
      ],
    ),
  );

  Widget hubMatchBar(BuildContext context) {
    final slot = client!.slot, seconds = matchSeconds(matchState!);
    final time =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        hubButton('RỜI TRẬN', () => leaveHubRoom(context)),
        Flexible(
          child: Text(
            'BẠN ${hubScores[slot]}   $time   ${hubScores[1 - slot]} ĐỐI THỦ',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              backgroundColor: figmaNavy,
              fontSize: 13,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            client?.closed == false ? 'Đã kết nối' : 'Mất kết nối',
            style: const TextStyle(
              color: Colors.white,
              backgroundColor: figmaNavy,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }

  int? joystickPointer;
  Offset joystickOffset = Offset.zero;
  final chargeLevel = ValueNotifier<double>(0);

  Widget hubControls() {
    const size = 74.0;
    const center = Offset(size / 2, size / 2);
    void moveTo(PointerEvent event) {
      if (joystickPointer != event.pointer || !canPlay) return;
      final displacement = (event.localPosition - center) / 34;
      final axis = displacement.distance > 1
          ? displacement / displacement.distance
          : displacement;
      final c = client!;
      c.x = -axis.dx;
      c.z = axis.dy;
      // Heartbeat samples these axes every 50 ms. Pointer packets can arrive
      // faster than the room's transport rate limit.
      setState(() => joystickOffset = axis * 29);
    }

    void stop(PointerEvent event) {
      if (joystickPointer != event.pointer) return;
      joystickPointer = null;
      client?.x = 0;
      client?.z = 0;
      if (canPlay) client?.send('move');
      setState(() => joystickOffset = Offset.zero);
    }

    void cancelShot() {
      chargePointer = null;
      if (canPlay) client?.send('cancel');
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            label: 'Di chuyển',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (joystickPointer != null || !canPlay) return;
                joystickPointer = e.pointer;
                moveTo(e);
                client?.send('move');
              },
              onPointerMove: moveTo,
              onPointerUp: stop,
              onPointerCancel: stop,
              child: Container(
                width: size,
                height: size,
                decoration: const BoxDecoration(
                  color: figmaNavy,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Transform.translate(
                  offset: joystickOffset,
                  child: const CircleAvatar(
                    backgroundColor: Colors.white,
                    radius: 21,
                  ),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  hubButton(
                    'NHẢY',
                    canPlay ? () => client?.send('jump') : null,
                  ),
                  hubButton(
                    'DASH',
                    canPlay ? () => client?.send('dash') : null,
                  ),
                ],
              ),
              if (ownsBall)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 68,
                      child: ValueListenableBuilder<double>(
                        valueListenable: chargeLevel,
                        builder: (_, value, _) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [
                            LinearProgressIndicator(
                              value: value,
                              minHeight: 5,
                              color: figmaOrange,
                              backgroundColor: figmaNavy,
                              semanticsLabel: 'Mức canh ném',
                            ),
                            const Positioned(
                              left: 68 * .60 - 1,
                              child: SizedBox(
                                width: 2,
                                height: 5,
                                child: ColoredBox(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        if (canPlay &&
                            chargePointer == null &&
                            client?.send('charge') == true) {
                          chargePointer = e.pointer;
                        }
                      },
                      onPointerUp: (e) {
                        if (chargePointer != e.pointer) return;
                        chargePointer = null;
                        if (canPlay) client?.send('release');
                      },
                      onPointerCancel: (e) {
                        if (chargePointer == e.pointer) cancelShot();
                      },
                      child: const Chip(
                        label: Text('NÉM'),
                        backgroundColor: figmaOrange,
                      ),
                    ),
                    hubButton('HỦY NÉM', canPlay ? cancelShot : null),
                  ],
                )
              else
                hubButton(
                  'BLOCK',
                  canPlay ? () => client?.send('block') : null,
                  primary: true,
                ),
            ],
          ),
        ],
      ),
    );
  }

  int matchSeconds(Map<String, Object?> state) =>
      ((state['remainingMs'] as int) + 999) ~/ 1000;

  Widget matchHud() {
    final state = matchState;
    final slot = client?.slot ?? -1;
    if (state == null || (client?.closed ?? true)) {
      return Column(
        children: [
          Text(status),
          TextField(
            controller: roomInput,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Mã phòng'),
          ),
          Wrap(
            children: [
              TextButton(
                onPressed: scene == null ? null : () => connect(create: true),
                child: const Text('Tạo phòng'),
              ),
              TextButton(
                onPressed: scene == null ? null : () => connect(),
                child: const Text('Vào phòng'),
              ),
            ],
          ),
        ],
      );
    }
    final seconds = matchSeconds(state);
    final time =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    final scores =
        state['finalScores'] as List? ??
        client?.timeline?.displayed?.core.scores ??
        [0, 0];
    final result = state['winner'] == null
        ? 'Hòa'
        : state['winner'] == slot
        ? 'Thắng'
        : 'Thua';
    final ready = state['ready'];
    return Column(
      children: [
        Text('Phòng ${state['code']} | $time'),
        Text('Bạn ${scores[slot]} – ${scores[1 - slot]} Đối thủ'),
        if (state['phase'] == 'lobby' && ready is List && ready.length == 2)
          TextButton(
            onPressed: () => client?.send('ready', ready: ready[slot] != true),
            child: Text(ready[slot] == true ? 'Hủy sẵn sàng' : 'Sẵn sàng'),
          ),
        if (state['phase'] == 'finished') Text('$result · ${state['reason']}'),
      ],
    );
  }
}
