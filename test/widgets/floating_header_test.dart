import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism_ui/sheet.dart';
import 'package:prism_ui/sheet_header.dart';

void main() {
  testWidgets('a header learns how far the page under it has scrolled', (
    tester,
  ) async {
    final page = ScrollController();
    final strip = ScrollController();
    addTearDown(page.dispose);
    addTearDown(strip.dispose);
    late BuildContext inner;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: BarScrollScope(
          child: ListView(
            controller: page,
            children: [
              SizedBox(
                height: 60,
                child: ListView(
                  controller: strip,
                  children: const [SizedBox(height: 600)],
                ),
              ),
              Builder(
                builder: (context) {
                  inner = context;
                  return const SizedBox(height: 3000);
                },
              ),
            ],
          ),
        ),
      ),
    );
    final under = BarScrollScope.maybeOf(inner)!;
    expect(under.value, 0);

    strip.jumpTo(50);
    await tester.pump();
    expect(under.value, 0);

    page.jumpTo(50);
    await tester.pump();
    expect(under.value, 1);

    page.jumpTo(0);
    await tester.pump();
    expect(under.value, 0);
  });

  Future<ValueListenable<double>> pumpList(
    WidgetTester tester,
    ScrollController controller, {
    double height = 600,
    bool reverse = false,
  }) async {
    late BuildContext inner;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: height,
            child: BarScrollScope(
              child: ListView(
                controller: controller,
                reverse: reverse,
                children: [
                  Builder(
                    builder: (context) {
                      inner = context;
                      return const SizedBox(height: 3000);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return BarScrollScope.maybeOf(inner)!;
  }

  testWidgets('a reversed list is at its top at its far end', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final under = await pumpList(tester, controller, reverse: true);
    expect(under.value, 1);

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    expect(under.value, 0);
  });

  testWidgets('a header still follows a page that shrank', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await pumpList(tester, controller);
    controller.jumpTo(50);
    final under = await pumpList(tester, controller, height: 150);
    expect(under.value, 1);

    controller.jumpTo(0);
    await tester.pump();
    expect(under.value, 0);
  });

  test('a sheet keeps a round top whatever corners the display reports', () {
    for (final (reported, top) in [(0.0, 28.0), (3.0, 28.0), (55.0, 38.0)]) {
      final radius = floatingSheetRadius(BorderRadius.circular(reported), 1);
      expect(radius.topLeft.x, top);
      expect(radius.topRight.x, top);
    }
  });
}
