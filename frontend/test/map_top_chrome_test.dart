import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cycle_travels/shell/map_top_chrome.dart';

void main() {
  test('light theme on the main map uses white status bar icons', () {
    final style = mapShellSystemUi(darkTheme: false, mapChromeVisible: true);
    expect(style.statusBarIconBrightness, Brightness.light);
    expect(style.statusBarBrightness, Brightness.dark);
    expect(style.systemNavigationBarIconBrightness, Brightness.dark);
  });

  test('light theme under a list overlay uses dark status bar icons', () {
    final style = mapShellSystemUi(darkTheme: false, mapChromeVisible: false);
    expect(style.statusBarIconBrightness, Brightness.dark);
    expect(style.statusBarBrightness, Brightness.light);
  });

  test('dark theme keeps light status bar icons', () {
    final style = mapShellSystemUi(darkTheme: true, mapChromeVisible: true);
    expect(style.statusBarIconBrightness, Brightness.light);
    expect(style.statusBarBrightness, Brightness.dark);
  });
}
