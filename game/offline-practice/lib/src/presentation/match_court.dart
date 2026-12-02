import 'dart:math' as math;

import 'package:flutter_scene/scene.dart' as fs;
import 'package:vector_math/vector_math.dart' as v;

import '../simulation/config.dart';
import 'court_hoop.dart';

fs.Node matchCourt(
  PracticeConfig c,
  fs.Material Function(double, double, double) color,
) {
  final root = fs.Node(name: 'match_court');
  final paint = color(.96, .91, .80);
  void box(double w, double d, double x, double y, double z, fs.Material mat) {
    root.add(
      fs.Node(mesh: fs.Mesh(fs.CuboidGeometry(v.Vector3(w, .01, d)), mat))
        ..position = v.Vector3(x, y, z),
    );
  }

  void line(double x1, double z1, double x2, double z2) {
    final x = x2 - x1, z = z2 - z1;
    root.add(
      fs.Node(
          mesh: fs.Mesh(
            fs.CuboidGeometry(v.Vector3(math.sqrt(x * x + z * z), .008, .027)),
            paint,
          ),
        )
        ..position = v.Vector3((x1 + x2) / 2, .009, (z1 + z2) / 2)
        ..rotation = v.Quaternion.axisAngle(
          v.Vector3(0, 1, 0),
          -math.atan2(z, x),
        ),
    );
  }

  final x = c.hoopX, z = c.hoopZ, front = z + 2.85;
  box(
    c.maxX - c.minX,
    c.maxZ - c.minZ,
    (c.maxX + c.minX) / 2,
    -.005,
    (c.maxZ + c.minZ) / 2,
    color(.68, .39, .20),
  );
  box(
    2.6,
    front - c.minZ,
    x,
    .0005,
    (front + c.minZ) / 2,
    color(.13, .34, .43),
  );
  line(c.minX, c.minZ, c.maxX, c.minZ);
  line(c.minX, c.maxZ, c.maxX, c.maxZ);
  line(c.minX, c.minZ, c.minX, c.maxZ);
  line(c.maxX, c.minZ, c.maxX, c.maxZ);
  line(x - 1.3, c.minZ, x - 1.3, front);
  line(x + 1.3, c.minZ, x + 1.3, front);
  line(x - 1.3, front, x + 1.3, front);
  void arc(double radius, double center) {
    for (var i = 0; i < 32; i++) {
      final a = math.pi * i / 32, b = math.pi * (i + 1) / 32;
      final x1 = x + radius * math.cos(a), x2 = x + radius * math.cos(b);
      if (x1 < c.minX || x1 > c.maxX || x2 < c.minX || x2 > c.maxX) continue;
      line(
        x1,
        center + radius * math.sin(a),
        x2,
        center + radius * math.sin(b),
      );
    }
  }

  arc(c.arcRadius, z);
  arc(1.3, front);
  addCourtHoop(root, c, color);
  return root;
}
