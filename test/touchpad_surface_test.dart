import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moai_pad/widgets/touchpad_surface.dart';

void main() {
  testWidgets('TouchpadSurface emits onMove on drag and click on tap', (tester) async {
    final moves = <Offset>[];
    var leftClicks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: TouchpadSurface(
                    connected: true,
                    statusLabel: 'Conectado',
                    onMove: (dx, dy) => moves.add(Offset(dx, dy)),
                    onLeftClick: () => leftClicks++,
                    onRightClick: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final center = tester.getCenter(find.byType(TouchpadSurface));
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(50, 20));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(50, 20));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 50));

    expect(moves, isNotEmpty);

    await tester.tapAt(center);
    await tester.pump(const Duration(milliseconds: 50));
    expect(leftClicks, 1);
  });
}
