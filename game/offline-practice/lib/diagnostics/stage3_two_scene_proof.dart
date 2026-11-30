import '../src/network/stage3/client_v2.dart';

/// Drives the diagnostic input channel from confirmed server state.
class TwoSceneProof {
  int phase = 0;
  int moveTick = 0;
  int? readyTick;
  bool jumped = false;
  bool done = false;

  void receive(Stage3Client client) {
    final frame = client.timeline?.received;
    final slot = client.slot;
    if (client.closed ||
        done ||
        frame == null ||
        !frame.core.ready ||
        frame.core.owner != slot)
      return;
    final charge = frame.core.players[slot].charge;
    if (phase == 0) {
      if (slot == 0) {
        readyTick ??= frame.tick;
        if (frame.tick - readyTick! < 60) return;
        if (client.send('charge')) phase = 2;
      } else {
        client.z = -1;
        if (client.send('move')) {
          moveTick = frame.tick;
          phase = 1;
        }
      }
    } else if (phase == 1 && frame.tick - moveTick >= 51) {
      client.z = 0;
      client.send('move');
      client.send('charge');
      client.send('cancel');
      client.send('release');
      if (client.send('charge')) phase = 2;
    } else if (phase == 2) {
      if (!jumped && charge >= (slot == 0 ? .23 : .30)) {
        jumped = client.send('jump');
      } else if (jumped && charge >= (slot == 0 ? .53 : .50)) {
        if (client.send('release')) {
          phase = 3;
          done = slot == 1;
        }
      }
    } else if (phase == 3 && frame.core.scores[1] == 2) {
      if (client.send('charge')) done = client.send('release');
    }
  }
}
