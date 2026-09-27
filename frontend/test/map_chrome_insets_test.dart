import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/features/map/map_control_buttons.dart';
import 'package:cycle_travels/features/routes/route_builder_sheet.dart';
import 'package:cycle_travels/shell/map_chrome_insets.dart';

void main() {
  test('idle scale sits above the bottom bar', () {
    expect(
      MapChromeInsets.scaleBarBottom,
      MapChromeInsets.bottomRowHeight + MapChromeInsets.scaleBarToHudGap,
    );
  });

  test('scale sits just above the home indicator when the drawer is gone', () {
    expect(
      MapChromeInsets.builderScaleMargin(sheetHeight: 0, paddingBottom: 34),
      MapChromeInsets.scaleBarToHudGap,
    );
  });

  test('scale sits above the drawer, without double-counting safe area', () {
    expect(
      MapChromeInsets.builderScaleMargin(sheetHeight: 200, paddingBottom: 34),
      closeTo(200 + 16 - 34, 0.1),
    );
  });

  test('max drawer hides builder map chrome', () {
    expect(
      MapChromeInsets.hidesBuilderMapChrome(
        sheetHeight: 0,
        screenHeight: 900,
        maxFraction: RouteBuilderSheet.maxFraction,
      ),
      isFalse,
    );
    expect(
      MapChromeInsets.hidesBuilderMapChrome(
        sheetHeight: 300,
        screenHeight: 900,
        maxFraction: RouteBuilderSheet.maxFraction,
      ),
      isFalse,
    );
    expect(
      MapChromeInsets.hidesBuilderMapChrome(
        sheetHeight: RouteBuilderSheet.maxFraction * 900,
        screenHeight: 900,
        maxFraction: RouteBuilderSheet.maxFraction,
      ),
      isTrue,
    );
  });

  test('builder chrome fades as the drawer approaches max', () {
    expect(
      MapChromeInsets.builderChromeOpacity(
        sheetHeight: 300,
        screenHeight: 900,
        maxFraction: RouteBuilderSheet.maxFraction,
      ),
      1,
    );
    final max = RouteBuilderSheet.maxFraction;
    expect(
      MapChromeInsets.builderChromeOpacity(
        sheetHeight: (max - 0.10) * 900,
        screenHeight: 900,
        maxFraction: max,
      ),
      1,
    );
    expect(
      MapChromeInsets.builderChromeOpacity(
        sheetHeight: (max - 0.03) * 900,
        screenHeight: 900,
        maxFraction: max,
      ),
      closeTo(0.5, 0.02),
    );
    expect(
      MapChromeInsets.builderChromeOpacity(
        sheetHeight: max * 900,
        screenHeight: 900,
        maxFraction: max,
      ),
      0,
    );
  });

  test('scale bar color keeps RGB and applies fade alpha', () {
    expect(MapChromeInsets.scaleBarArgb(0xff000000, 1), 0xff000000);
    expect(MapChromeInsets.scaleBarArgb(0xffffffff, 0.5), 0x80ffffff);
    expect(MapChromeInsets.scaleBarArgb(0xff000000, 0), 0x00000000);
  });

  testWidgets('builder FABs rest on the home indicator without a drawer', (
    tester,
  ) async {
    late double bottom;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 900),
            padding: EdgeInsets.only(bottom: 34),
          ),
          child: Builder(
            builder: (context) {
              bottom = MapChromeInsets.builderFabBottom(
                context,
                sheetHeight: 0,
              );
              expect(
                MapChromeInsets.builderFabBottom(context, sheetHeight: 180),
                180 + MapChromeInsets.builderChromeGap,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(bottom, 34 + MapChromeInsets.fabChromeGap);
  });

  testWidgets('builder FABs lift with the drawer height', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            key: const ValueKey('map-chrome-stack'),
            children: [MapControlButtons(onCenterLocation: () {}, bottom: 220)],
          ),
        ),
      ),
    );
    final fab = tester.getRect(find.byTooltip('Center on my location'));
    final stack = tester.getSize(
      find.byKey(const ValueKey('map-chrome-stack')),
    );
    expect(fab.bottom, closeTo(stack.height - 220, 1));
  });
}
