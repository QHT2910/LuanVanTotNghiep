import 'package:flutter_scene/scene.dart' as fs;
import 'package:vector_math/vector_math.dart' as v;

import '../simulation/config.dart';

void addCourtHoop(
  fs.Node root,
  PracticeConfig config,
  fs.Material Function(double, double, double) color,
) {
  void box(
    String name,
    v.Vector3 size,
    v.Vector3 position,
    fs.Material material,
  ) {
    root.add(
      fs.Node(name: name, mesh: fs.Mesh(fs.CuboidGeometry(size), material))
        ..position = position,
    );
  }

  final x = config.hoopX, y = config.rimY, z = config.hoopZ;
  box(
    'hoop_support',
    v.Vector3(.12, y + .35, .12),
    v.Vector3(x, (y + .35) / 2, z - .8),
    color(.15, .15, .18),
  );
  box(
    'backboard',
    v.Vector3(1.8, 1, .1),
    v.Vector3(x, y + .35, z - .6),
    color(.95, .95, .95),
  );
  root.add(
    fs.Node(
      name: 'rim',
      mesh: fs.Mesh(
        fs.TorusGeometry(
          radius: config.rimInnerRadius + config.rimTubeRadius,
          tubeRadius: config.rimTubeRadius,
          radialSegments: 32,
          tubularSegments: 8,
        ),
        color(1, .35, .03),
      ),
    )..position = v.Vector3(x, y, z),
  );
}
