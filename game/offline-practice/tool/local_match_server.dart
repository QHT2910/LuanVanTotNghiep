import 'dart:io';

import '../lib/src/network/stage3_server.dart';

Future<void> main() async {
  final server = Stage3Server(
    File('assets/human-ual-standard/HumanBasketballLayered.glb')
        .readAsBytesSync(),
    localMatch: true,
  );
  await server.start(port: 8093);
  stdout.writeln('local match server ${server.uri}');
  ProcessSignal.sigint.watch().listen((_) async {
    await server.close();
    exit(0);
  });
}
