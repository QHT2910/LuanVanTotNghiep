import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../diagnostics/stage3_network_scene.dart';
import 'menu_pages.dart';
import 'practice_page.dart';

const figmaNavy = Color(0xff182d46);
const figmaBlue = Color(0xff99d8f5);
const figmaOrange = Color(0xffff790e);

class _FigmaFrame extends StatelessWidget {
  const _FigmaFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xff83c6e9), Color(0xffc1e5ed), Color(0xffdf9476)],
          stops: [0, .6, .6],
        ),
      ),
      child: SafeArea(
        minimum: EdgeInsets.symmetric(
          horizontal: math.max(padding.left, padding.right),
        ),
        child: Center(
          child: AspectRatio(aspectRatio: 724 / 280, child: child),
        ),
      ),
    );
  }
}

/// Source artwork from the native v010 frame. Hit targets are Flutter buttons.
class FigmaHub extends StatelessWidget {
  const FigmaHub({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: figmaNavy,
    body: _FigmaFrame(
      child: LayoutBuilder(
        builder: (context, box) {
          void push(Widget page) =>
              Navigator.of(context)
                  .push(MaterialPageRoute<void>(builder: (_) => page));
          Widget hit(
            String label,
            double x,
            double y,
            double w,
            double h,
            VoidCallback act,
          ) => Positioned(
            left: x / 724 * box.maxWidth,
            top: y / 280 * box.maxHeight,
            width: w / 724 * box.maxWidth,
            height: h / 280 * box.maxHeight,
            child: Semantics(
              label: label,
              button: true,
              child: InkWell(onTap: act, child: const SizedBox.expand()),
            ),
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.asset('assets/figma-v010/ui01.png', fit: BoxFit.fill),
              hit(
                'Tạo phòng',
                213,
                106,
                309,
                41,
                () => push(const NetworkHuman(hubCreate: true)),
              ),
              hit(
                'Vào phòng',
                213,
                150,
                309,
                38,
                () => push(const NetworkHuman(hubCreate: false)),
              ),
              hit(
                'Tập luyện',
                213,
                191,
                309,
                39,
                () => push(const PracticePage()),
              ),
              hit(
                'Cài đặt',
                267,
                232,
                201,
                40,
                () => push(const OfflineSettingsPage()),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class FigmaMatchPanel extends StatelessWidget {
  const FigmaMatchPanel({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: figmaNavy,
    child: _FigmaFrame(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/figma-v010/ui02a.png', fit: BoxFit.fill),
          Align(
            child: FractionallySizedBox(
              widthFactor: .61,
              heightFactor: .89,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: figmaNavy,
                  border: Border.all(color: Colors.white),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(6),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: Colors.white),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: children,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
