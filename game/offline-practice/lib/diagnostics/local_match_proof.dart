import '../src/network/stage3/client_v2.dart';

/// Sends ordinary player inputs for the two-AVD acceptance script.
class LocalMatchProof {
  LocalMatchProof(this.scenario);

  final String scenario;
  bool readySent = false, postFinishSent = false;
  int? startedTick, moveTick;
  bool moved = false, dashed = false, jumped = false;
  int? chargeTick, releasedAt;
  int? blockAttemptTick;
  double releaseThreshold = .35;
  bool calibrated = false;

  void receive(Stage3Client client, Map<String, Object?> state) {
    if (state['phase'] == 'lobby') {
      if (!readySent) readySent = client.send('ready', ready: true);
      return;
    }
    if (state['phase'] == 'finished') {
      if (!postFinishSent) postFinishSent = client.send('jump');
      return;
    }
    final frame = client.timeline?.received;
    if (frame == null || !frame.core.ready) return;
    final tick = frame.tick;
    startedTick ??= tick;
    if (tick - startedTick! < 60) return;
    if (scenario == 'block') {
      blockTrial(client);
      return;
    }
    if (scenario != 'target') return;
    final mySlot = client.slot, own = frame.core.owner == mySlot;
    if (!own) {
      chargeTick = null;
      releasedAt = null;
      jumped = false;
      calibrated = false;
      return;
    }
    if (mySlot == 1 && !moved) {
      if (moveTick == null) {
        client.z = -1;
        if (client.send('move')) moveTick = tick;
      } else if (tick - moveTick! >= 51) {
        client.z = 0;
        moved = client.send('move');
      }
      return;
    }
    if (mySlot == 0 && !dashed) {
      client.z = 1;
      client.send('move');
      dashed = client.send('dash');
      client.z = 0;
      client.send('move');
      return;
    }
    final charge = frame.core.players[mySlot].charge;
    if (releasedAt != null) {
      if (!calibrated && frame.core.phase == 'flying') {
        // Feedback from the charge baked into the actual release frame.
        releaseThreshold = (releaseThreshold + (.60 - charge) * .5).clamp(
          .22,
          .52,
        );
        calibrated = true;
      }
      return;
    }
    if (frame.core.phase == 'flying') return;
    if (chargeTick == null) {
      if (client.send('charge')) chargeTick = tick;
    } else if (!jumped && charge >= .16) {
      jumped = client.send('jump');
    } else if (jumped && charge >= releaseThreshold) {
      if (client.send('release')) releasedAt = tick;
    } else if (tick - chargeTick! > 180 && charge == 0) {
      chargeTick = null;
      jumped = false;
    }
  }

  void blockTrial(Stage3Client client) {
    final frame = client.timeline!.received!;
    if (frame.core.owner != 0) return;
    final attacker = frame.core.players[0];
    final defender = frame.core.players[1];
    if (client.slot == 0) {
      if (chargeTick == null) {
        if (defender.position.x > -.8 || defender.position.z > 2.25) return;
        if (client.send('charge')) chargeTick = frame.tick;
      } else if (releasedAt == null &&
          !defender.grounded &&
          attacker.charge >= .44) {
        if (client.send('release')) releasedAt = frame.tick;
      }
      return;
    }
    if (!moved) {
      client.x = defender.position.x > -.96 ? -1 : 0;
      client.z = client.x == 0 && defender.position.z > 2.05 ? -1 : 0;
      if (client.send('move') && client.x == 0 && client.z == 0) moved = true;
      return;
    }
    if (!jumped && attacker.charge >= .31) {
      jumped = client.send('jump');
    } else if (jumped &&
        !defender.grounded &&
        frame.core.phase == 'flying' &&
        blockAttemptTick == null) {
      if (client.send('block')) blockAttemptTick = frame.tick;
    }
  }
}
