// Renders the Bluetooth grid at the phone's own resolution (823 x 384 dp):
// the default set, every widget at every size, lit buttons, the edit mode,
// a widget's menu and the Add catalogue. Set DASH_SHOT=/some/dir to write
// the PNGs (grid-*.png); otherwise it checks they lay out without overflow.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesla_dash/commander.dart' show BtLink, Commander, Press;
import 'package:tesla_dash/glyphs.dart' show ActionIcon;
import 'package:tesla_dash/grid.dart';
import 'package:tesla_dash/grid_view.dart';
import 'dart:async';
import 'package:tesla_dash/main.dart';
import 'package:tesla_dash/panda.dart';

const _dpr = 2.8125; // the S23 Ultra at its display size: 823 x 384 dp
const _size = Size(823.5, 384);

int _zz(int v) => v < 0 ? -v * 2 - 1 : v * 2;

/// On the move, on the Commander's Bluetooth alone (ScanMyTesla off).
Map<int, Object> _driving() => {
      61: 72, 66: 4, 62: 45, // 72 km/h in D, the pedal at 18 %
      28: 38000, 29: _zz(-553), // 380 V, 55.3 A: 21 kW
      51: _zz(16), 53: _zz(26), 33: 24800, 32: 7000, // front 8, rear 13 kW; 248 out, 70 regen
      34: 840, 35: 4088, 36: 2531, 37: 368, 111: 58, 112: 175, // the pack: 58 %, 282 km
      43: 1951, 44: 1949, 41: _zz(50), 42: _zz(46), 49: 0,
      27: _zz(12), 159: _zz(221), 77: _zz(1560), // 12 °C out, 22.1 in, 15.6 V
      105: 2, 110: 70, 109: 3, 108: 0, // Autopilot, limit 70, follow 3
      132: 116, 133: 116, 134: 116, 135: 116, // 2.9 bar
      113: 2, 114: 2, 115: 2, 116: 2, 117: 2, 118: 2, 106: 0, 107: 0,
      101: 1, 93: 2, 119: 1, 81: 0x11, 98: 0, 102: 1, 91: 1,
      6: utf8.encode('Eiffel Tower, Paris'), 7: 31.07, 8: 38.0, 9: 48.0, 10: 4.0,
      14: utf8.encode('Long Way Home'), 13: utf8.encode('The Night Lanes'), 15: utf8.encode('Bluetooth'),
      21: 6, 19: 240, 20: 72,
    };

Commander _bt() => Commander()
  ..show(BtLink.full, 'ready')
  ..navDest = 'Eiffel Tower, Paris'
  ..navMiles = 31.07
  ..navMinutes = 38
  ..navArrivePct = 48
  ..massageLeft = 3;

/// Every widget at every size, the buttons with choices among them.
String _everySize() {
  final b = <String>[];
  for (final t in GwType.values) {
    for (final (w, h) in t.sizes) {
      b.add(switch (t) {
        GwType.stat => 'stat:${w}x$h:${w == 1 ? 'soc' : h == 1 ? 'power' : w == 4 ? 'power' : 'cell_avg'}',
        GwType.act => 'act:${w}x$h:${h == 2 ? 'Autopilot|Follow Distance' : w == 2 ? 'Open|Frunk' : 'Open|Trunk'}',
        GwType.combo => 'combo:${w}x$h:outside,cabin,lv_v',
        GwType.trip => 'trip:${w}x$h:${w == 4 ? 1 : 0}',
        _ => '${t.key}:${w}x$h',
      });
    }
  }
  return b.join(';');
}

/// The old default set: the first page's foot row empty.
const _gappy = 'speed:2x2;power:2x2;battery:2x2;nav:4x1;media:4x1;combo:2x1:outside,cabin,lv_v;clock:1x1;links:1x1;'
    'tyres:2x2;stat:2x1:range;stat:2x1:pack_left;stat:1x1:imbalance;stat:1x1:degradation;act:1x1:Open|Trunk';

const _lit = 'act:1x1:Open|Trunk;act:1x1:Open|Frunk;act:1x1:Heated Seats|Toggle FL;act:1x1:Lock / Unlock|Lock;'
    'act:2x1:Climate Control|Recirculation Fresh;act:2x1:Seat Massage|Left Seat Massage;'
    'act:2x2:Autopilot|Follow Distance;act:2x2:Seat Massage|Left Seat Massage;act:1x1:Open|Glovebox;'
    'act:2x1:Climate Control|Recirculation On;act:1x1:Gear Shift|Set to D;act:1x1:Headlights|Low Beam';

/// A layout of its own for the edit tests (the speedometer first, Lock on the
/// first of two pages): what they drag and resize, whatever the default set.
const _editSet = // the default set before its pages by what the car is doing
    'speed:2x2;power:2x2;battery:2x2;clock:1x1;links:1x1;combo:2x1:outside,cabin,lv_v;nav:4x1;media:4x1;'
    'trip:2x1:0;warn:2x1;act:1x1:Lock / Unlock|Lock;act:1x1:Open|Trunk;act:1x1:Open|Frunk;'
    'act:1x1:Open|Glovebox;|;tyres:2x2;battery:4x2;stat:2x1:range;stat:2x1:pack_left;'
    'act:2x2:Autopilot|Follow Distance;act:1x1:Heated Seats|Toggle FL;act:1x1:Heated Seats|Toggle FR;'
    'act:1x1:Climate Control|Steering Wheel Heater;act:1x1:Climate Control|Defog/Defrost;'
    'act:1x1:Climate Control|Recirculation Toggle;act:1x1:Climate Control|AC Toggle;'
    'act:1x1:Mirrors|Fold mirrors;act:1x1:Charging|Charge Port;act:1x1:Accessibility|Hazard Lights;'
    'act:1x1:Seat Cooling|Toggle FL;act:1x1:Seat Cooling|Toggle FR;act:1x1:Climate Control|Vent Windows';

void main() {
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!.reset());

  Future<GlobalKey> show(WidgetTester t, Map<String, Object> prefs, Panda o, Commander bt) async {
    SharedPreferences.setMockInitialValues(prefs);
    t.view
      ..physicalSize = _size * _dpr
      ..devicePixelRatio = _dpr;
    final key = GlobalKey();
    await t.pumpWidget(MaterialApp(
        theme: kTheme, debugShowCheckedModeBanner: false, home: RepaintBoundary(key: key, child: DashPage(demo: o, bt: bt))));
    await t.pump(const Duration(milliseconds: 100)); // the settings in
    await t.pump(const Duration(milliseconds: 100));
    return key;
  }

  Future<void> shot(WidgetTester t, GlobalKey key, String name) async {
    expect(t.takeException(), isNull);
    final out = Platform.environment['DASH_SHOT'];
    if (out == null) return;
    await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: _dpr);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$out/grid-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> nextPage(WidgetTester t) async {
    await t.fling(find.byType(PageView), const Offset(-500, 0), 2000);
    await t.pumpAndSettle();
  }

  testWidgets('grid: the default set on Bluetooth alone, its pages by what the car is doing', (t) async {
    final o = Panda()..fromBt(_driving());
    final key = await show(t, {'gridMode': 2}, o, _bt());
    expect(find.byType(PageView), findsOneWidget); // the grid in the dash's place
    expect(find.text('POWER'), findsOneWidget);
    expect(_icon('svg_light_high_beam'), findsOneWidget); // page 1: driving
    await shot(t, key, 'default');
    await nextPage(t);
    expect(_icon('trunk'), findsOneWidget); // page 2: parked
    await shot(t, key, 'default-2');
    await nextPage(t);
    expect(find.text('BATTERY HEATING'), findsOneWidget); // page 3: charging
    await shot(t, key, 'default-3');
    await nextPage(t);
    expect(_icon('massage_l'), findsOneWidget); // page 4: comfort
    await shot(t, key, 'default-4');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: the Grid layout whatever the links do; Full and Basic never the grid', (t) async {
    Future<void> open(Map<String, Object> prefs, Panda o, {bool basic = false}) async {
      SharedPreferences.setMockInitialValues(prefs);
      t.view
        ..physicalSize = _size * _dpr
        ..devicePixelRatio = _dpr;
      await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: _bt(), basic: basic)));
      await t.pump(const Duration(milliseconds: 100));
      await t.pump(const Duration(milliseconds: 100));
    }

    final wifi = Panda()
      ..status = 'live'
      ..fromBt(_driving());
    final bt = Panda()..fromBt(_driving());
    for (final o in [wifi, bt]) {
      await open({'gridMode': 2}, o); // Grid: WiFi live or Bluetooth alone
      expect(find.byType(BtGrid), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await open({'gridMode': 0}, o); // Full
      expect(find.byType(BtGrid), findsNothing);
      await t.pumpWidget(const SizedBox());
    }
    // An old "Bluetooth only", on Bluetooth alone: the layout `basic` says.
    await open({'gridMode': 1}, bt);
    expect(find.byType(BtGrid), findsNothing);
    expect(find.byKey(const ValueKey('left')), findsNothing); // full
    await t.pumpWidget(const SizedBox());
    await open({'gridMode': 1, 'basic': true}, bt, basic: true);
    expect(find.byType(BtGrid), findsNothing);
    expect(find.byKey(const ValueKey('left')), findsOneWidget); // basic's cards
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: every widget at every size', (t) async {
    final o = Panda()..fromBt(_driving());
    final key = await show(t, {'gridMode': 2, 'grid': _everySize()}, o, _bt());
    final (places, pages) = gridPack(gridParse(_everySize()), 8);
    expect(places.every((p) => p.page >= 0), isTrue); // (each one shown, the 4x4s too)
    for (var p = 1; p <= pages; p++) {
      await shot(t, key, 'sizes-$p');
      if (p < pages) await nextPage(t);
    }
    await t.pumpWidget(const SizedBox());
  });

  // On / off and open / shut fill the bars and rings too (full when on, green,
  // or open, amber); a word at 1x2 big in the middle, no bar.
  testWidgets('grid: on / off, open / shut and words in the bars and rings', (t) async {
    final o = Panda()..fromBt({..._driving(), 118: 1}); // the trunk open
    final key = await show(t,
        {'gridMode': 2, 'grid': 'stat:1x2:ac;stat:1x2:gear;stat:2x2:locked;stat:4x4:trunk;stat:2x1:hvac;stat:1x2:trunk'}, o, _bt());
    expect(find.text('OPEN'), findsNWidgets(2));
    expect(find.text('D'), findsOneWidget);
    await shot(t, key, 'sizes-binary');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: buttons lit as the car is, dim', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 4, 118: 1, 101: 2});
    final key = await show(t, {'gridMode': 2, 'grid': _lit, 'gridBg': 5}, o, _bt());
    await shot(t, key, 'buttons-lit');
    expect(find.text('Off'), findsNothing); // (no word on the 2x2s with choices)
    o.fromBt({109: 6}); // a follow distance past the four shown: its word over them
    await t.pump();
    expect(find.text('6'), findsOneWidget);
    await shot(t, key, 'buttons-follow-6');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: a press out, its spinner and edge until the answer', (t) async {
    t.view
      ..physicalSize = _size * _dpr
      ..devicePixelRatio = _dpr;
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1, 118: 1});
    final answer = Completer<void>();
    Press? pressed;
    final key = GlobalKey();
    await t.pumpWidget(MaterialApp(
        theme: kTheme,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
            key: key,
            child: Scaffold(
                body: BtGrid(
                    obd: o,
                    bt: _bt(),
                    layout: _lit,
                    onLayout: (_) {},
                    trips: Trips(),
                    press: (p) {
                      pressed = p;
                      return answer.future;
                    })))));
    Finder spinner() => find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_SpinPainter');
    expect(spinner(), findsNothing); // nothing turning at rest
    expect(_icon('trunk'), findsWidgets); // its icon alone on each button
    expect(_icon('lock'), findsOneWidget);
    expect(find.text('Frunk'), findsNothing);
    await t.tap(_icon('frunk'));
    await t.pump();
    expect(pressed?.id, 2);
    expect(spinner(), findsOneWidget);
    await t.pump(const Duration(milliseconds: 450));
    await shot(t, key, 'buttons-pending');
    answer.complete();
    await t.pump();
    expect(spinner(), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: the edit mode, a widget menu, the catalogue, a drag', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1}); // parked
    final key = await show(t, {'gridMode': 2, 'grid': _editSet}, o, _bt());
    // Moving: no edit mode.
    o.fromBt({61: 40, 66: 4});
    await t.pump();
    await t.longPressAt(const Offset(60, 60));
    await t.pump();
    expect(find.text('Add widget'), findsNothing);
    o.fromBt({61: 0, 66: 1});
    await t.pump();
    await t.longPressAt(const Offset(60, 60));
    await t.pumpAndSettle();
    expect(find.text('Add widget'), findsOneWidget);
    await shot(t, key, 'edit');
    await t.tapAt(const Offset(60, 60)); // the speedometer's menu
    await t.pumpAndSettle();
    expect(find.text('Speedometer'), findsOneWidget);
    expect(find.text('Remove'), findsOneWidget);
    await shot(t, key, 'edit-menu');
    await t.tapAt(const Offset(4, 4)); // off the panel: closed
    await t.pumpAndSettle();
    await t.tap(find.text('Add widget'));
    await t.pumpAndSettle();
    expect(find.text('Add a widget'), findsOneWidget);
    expect(find.text('Android Auto'), findsNothing); // no projection on the phone
    await shot(t, key, 'add');
    await t.tap(find.text('Figures…').first);
    await t.pumpAndSettle();
    expect(find.text('Battery level'), findsOneWidget);
    await shot(t, key, 'add-figures');
    await t.tap(find.text('Cell imbalance'));
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    // (on the page shown, in its free row; the second page's after the "|")
    expect(prefs.getString('grid'), endsWith(';|;stat:2x1@0,0:imbalance')); // (both pages full: a third)
    // Dragging the speedometer onto the power gauge: they swap places.
    final g = await t.startGesture(const Offset(60, 60));
    await g.moveBy(const Offset(40, 0));
    await t.pump();
    await g.moveTo(const Offset(250, 70));
    await t.pump();
    await shot(t, key, 'dragged');
    await g.up();
    await t.pumpAndSettle();
    expect(prefs.getString('grid'), startsWith('power:2x2@0,0;speed:2x2@2,0;')); // (same size: swapped)
    // A drag the system cancels drops nothing.
    final c = await t.startGesture(const Offset(250, 70));
    await c.moveBy(const Offset(40, 0));
    await t.pump();
    await c.moveTo(const Offset(60, 60));
    await t.pump();
    await c.cancel();
    await t.pumpAndSettle();
    expect(prefs.getString('grid'), startsWith('power:2x2@0,0;speed:2x2@2,0;')); // (same size: swapped)
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.text('Add widget'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: a long press off the cards, pages swiped while editing, the last card dragged', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    await show(t, {'gridMode': 2, 'grid': _gappy}, o, _bt());
    // The first page's foot row has room at its right (the tyres went to
    // page 2, the smaller ones filled the rest).
    await t.longPressAt(const Offset(768, 330));
    await t.pumpAndSettle();
    expect(find.text('Add widget'), findsOneWidget);
    // A swipe off the cards turns the page; a page not shown is not built.
    await t.flingFrom(const Offset(768, 290), const Offset(-400, 0), 2000);
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.wifi), findsNothing); // (the first page's connections not built)
    expect(find.text('POWER'), findsNothing);
    await t.flingFrom(const Offset(768, 290), const Offset(400, 0), 2000);
    await t.pumpAndSettle();
    expect(find.text('POWER'), findsOneWidget);
    // The page's last card (the connections, at the right of row 2) onto the
    // speedometer: it takes its place.
    final g = await t.startGesture(const Offset(768, 124));
    await g.moveBy(const Offset(-40, 0));
    await t.pump();
    await g.moveTo(const Offset(60, 60));
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('grid'), startsWith('links:1x1@0,0;')); // (where it was let go; the others made room)
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: Undo brings back the layout from before the last change, once', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    final key = await show(t, {'gridMode': 2, 'grid': _editSet}, o, _bt());
    await t.longPressAt(const Offset(60, 60));
    await t.pumpAndSettle();
    await shot(t, key, 'undo-dim'); // nothing to undo yet: Undo dim
    await t.tapAt(const Offset(60, 60)); // the speedometer's menu
    await t.pumpAndSettle();
    await t.tap(find.text('   4x2'));
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('grid'), startsWith('speed:4x2@0,0;'));
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(prefs.getString('grid'), _editSet); // the layout as it was
    expect(find.text('Speedometer'), findsNothing);
    await t.tap(find.text('Undo')); // once: nothing more
    await t.pumpAndSettle();
    expect(prefs.getString('grid'), _editSet);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: the edit mode\'s remove button takes a widget away at once; Undo brings it back', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1}); // parked
    final key = await show(t, {'gridMode': 2, 'grid': _editSet}, o, _bt());
    await t.longPressAt(const Offset(60, 60));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.close), findsWidgets); // one at each card's top-right corner
    await shot(t, key, 'remove-edit');
    await t.tap(find.byIcon(Icons.close).first); // the speedometer's (the first card)
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('grid'), isNot(contains('speed:')));
    expect(prefs.getString('grid'), contains('power:'));
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(prefs.getString('grid'), _editSet);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: the trips kept as the app goes to the back', (t) async {
    final o = Panda()..fromBt(_driving());
    await show(t, {'gridMode': 2}, o, _bt());
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('trip'), isNull);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pump();
    expect(prefs.getString('trip'), startsWith('-1;0.00,0.000,0,0;'));
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s); // (back, step by step)
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: each widget its own page, a removal floods nothing across', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    final key = await show(t, {'gridMode': 2, 'grid': 'stat:2x2:soc;stat:2x2:power;|;stat:2x1:range'}, o, _bt());
    expect(find.text('BATTERY LEVEL'), findsOneWidget);
    expect(find.text('RANGE'), findsNothing); // on page 2, room on page 1 or not
    await shot(t, key, 'pages');
    await t.longPressAt(const Offset(60, 60));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(60, 60)); // the battery level's menu
    await t.pumpAndSettle();
    await t.tap(find.text('Remove'));
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString('grid'), 'stat:2x2@2,0:power;|;stat:2x1@0,0:range');
    expect(find.text('RANGE'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: the corner handle resizes; a card held at the edge turns the page', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    final key = await show(t, {'gridMode': 2, 'grid': _editSet}, o, _bt());
    await t.longPressAt(const Offset(60, 60));
    await t.pumpAndSettle();
    await shot(t, key, 'handles');
    // The speedometer's handle (its card 2x2 from the top-left) drawn to twice
    // its width: 4x2, kept.
    final h = await t.startGesture(const Offset(195, 152));
    await h.moveBy(const Offset(30, 0));
    await t.pump();
    await h.moveTo(const Offset(409, 161));
    await t.pump();
    await shot(t, key, 'handle-resizing');
    await h.up();
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('grid'), startsWith('speed:4x2@0,0;'));
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(prefs.getString('grid'), _editSet);
    // A tap on a handle is still the widget's menu.
    await t.tapAt(const Offset(195, 152));
    await t.pumpAndSettle();
    expect(find.text('Speedometer'), findsOneWidget);
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    // The speedometer held at the right edge: the next page turns under it;
    // dropped there, it is on a later page (after a "|").
    final d = await t.startGesture(const Offset(60, 60));
    await d.moveBy(const Offset(40, 0));
    await t.pump();
    await d.moveTo(const Offset(805, 120));
    await t.pump();
    await t.pump(const Duration(milliseconds: 700));
    await t.pump();
    await shot(t, key, 'dragged-page');
    // Held on past the last page: dropped, it starts a new one, from its
    // corner, and that page shows.
    await t.pump(const Duration(milliseconds: 700));
    await t.pump();
    await d.up();
    await t.pumpAndSettle();
    final text = prefs.getString('grid')!;
    expect(text.indexOf('speed:2x2'), greaterThan(text.indexOf('|')));
    expect(text, endsWith(';|;speed:2x2@0,0'));
    expect(find.text('km/h'), findsOneWidget);
    await shot(t, key, 'dropped-new-page');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: the top-left handle resizes, the bottom-right corner kept still', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    final key = await show(t, {'gridMode': 2, 'grid': 'stat:2x2@2,0:range'}, o, _bt());
    await t.longPressAt(const Offset(300, 100));
    await t.pumpAndSettle();
    final h = await t.startGesture(const Offset(225, 20)); // its top-left handle
    await h.moveBy(const Offset(-30, 0));
    await t.pump();
    await h.moveTo(const Offset(22, 20)); // a card's width to the left
    await t.pump();
    await shot(t, key, 'tl-edit');
    await h.up();
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString('grid'), 'stat:4x2@0,0:range');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: dropped onto a widget of its size, the two swap places', (t) async {
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    await show(t, {'gridMode': 2, 'grid': 'speed:2x2@0,0;power:2x2@2,0;battery:2x2@4,0'}, o, _bt());
    await t.longPressAt(const Offset(60, 60));
    await t.pumpAndSettle();
    final d = await t.startGesture(const Offset(60, 60));
    await d.moveBy(const Offset(40, 0));
    await t.pump();
    await d.moveTo(const Offset(470, 62)); // the speedometer's corner over the battery's
    await t.pump();
    await d.up();
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString('grid'), 'battery:2x2@0,0;power:2x2@2,0;speed:2x2@4,0');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('grid: a size that would not fit is refused', (t) async {
    // Two batteries and 31 speedometers fill the 8 pages exactly.
    final full = ['battery:2x2', 'battery:2x2', for (var k = 0; k < 31; k++) 'speed:4x2'].join(';');
    final o = Panda()..fromBt({..._driving(), 61: 0, 66: 1});
    await show(t, {'gridMode': 2, 'grid': full}, o, _bt());
    await t.longPressAt(const Offset(90, 80));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(90, 80));
    await t.pumpAndSettle();
    await t.tap(find.text('   4x2'));
    await t.pumpAndSettle();
    expect(find.text('The grid is full: remove a widget first'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('grid'), full);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
  });
}

/// A grid button by its icon (its ActionIcon key).
Finder _icon(String key) => find.byWidgetPredicate((w) => w is ActionIcon && w.icon == key);
