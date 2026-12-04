// Renders the dash in a few real situations at the phone's own resolution,
// so new stats can be judged in place. Set DASH_SHOT=/some/dir to write the
// PNGs; otherwise it only checks they lay out.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesla_dash/commander.dart';
import 'package:tesla_dash/gauge.dart';
import 'package:tesla_dash/glyphs.dart';
import 'package:tesla_dash/main.dart';
import 'package:tesla_dash/car.dart';
import 'package:tesla_dash/panda.dart';


const _dpr = 2.8125; // the S23 Ultra at its display size: 823 x 384 dp

Panda _car() => Panda()
  ..status = 'live'
  ..kph = true
  ..lowBeam = false
  ..highBeam = false
  ..drl = true
  ..tpFL = 2.6
  ..tpFR = 2.6
  ..tpRL = 2.65
  ..tpRR = 2.6
  ..cellVMax = 3.902
  ..cellVMin = 3.898
  ..packKwh = 81.76
  ..packNewKwh = 84
  ..packLeftKwh = 50.62
  ..packBufferKwh = 3.68;

/// The belts' and the grip frames have come: the seat map shows, and GRIP
/// can once it has something to say.
Panda _seen(Panda o) => o
  ..frames[0x2B6] = Frame(0)
  ..frames[0x3A1] = Frame(0);

final _shots = <String, (Size, Panda Function())>{
  // A dark November morning: ice on the bridge, a cold pack, a full car
  // recirculating, a third-row seat unbuckled, signalling right mid-flash.
  'cold-morning': (const Size(823.5, 384), () {
    // Easing off on regen at 380 V: 41.6 A into the pack (15.8 kW) from the
    // motors' 21, less the heat pump's 2.9 kW, the 12 V side's 0.8 and 1.5 kW
    // of the rest (the pack heating). Frames as the car lays them out: the
    // climate figure comes off them as in the car.
    final o = _car()
      ..onFrame(0x118, 1, [0, 0, 0x80, 0, 0, 0, 0, 0])
      ..onFrame(0x132, 1, [0x70, 0x94, 0xA0, 0x01, 0, 0]) // 380.00 V, +41.6 A
      ..onFrame(0x2A7, 1, [0, 0, 0x40, 0x24, 0, 0xF0, 0x05, 0]) // compressor 2.9 kW at 380 V
      ..onFrame(0x2B4, 1, [183, 5, 88, 14, 34, 2]) // 12 V: 14.63 V x 54.6 A
      ..onFrame(0x2E5, 1, [0, 0, 0, 0, 0xD0, 0xF4, 0x0F]) // front -3 kW
      ..onFrame(0x266, 1, [0, 0, 0, 0, 0x88, 0xB8, 0x0F]) // rear -18 kW
      ..speed = 38
      ..gear = 'D'
      ..frontKw = -3
      ..rearKw = -18
      ..pedalPct = 0
      ..socPct = 64
      ..rangeMi = 193
      ..speedLimit = 50
      ..autopilot = 'AP READY'
      ..indR = true
      ..blinkLit = true
      ..lowBeam = true
      ..outsideC = -1.5
      ..washerLow = true
      ..slippery = true
      ..packTempC = 3.5
      ..packHeating = true
      ..regenMaxKw = 24
      ..hvacOn = true
      ..recircOn = true
      ..co2ppm = 1650
      ..cabinC1 = 21
      ..cabinC2 = 19
      ..cabinC3 = 16
      ..fan1 = 'MED'
      ..fan2 = 'MED'
      ..buckled.addAll({'D', 'P', '2L', '2C', '2R', '3R'})
      ..belt3L = true
      ..navRoute = true
      ..navMinutes = 14
      ..navEnergyKwh = 47.9
      // Easing off on regen before the bridge; gentle peaks on the ice.
      ..gLong = -0.1
      ..gLat = 0.02
      ..gMaxAccel = 0.18
      ..gMaxBrake = 0.22
      ..gMaxLat = 0.15;
    o.frames[0x238] = Frame(0);
    o.frames[0x243] = Frame(0);
    o.frames[0x2B6] = Frame(0);
    o.frames[0x3A1] = Frame(0);
    return o;
  }),
  // The motorway on Autopilot, the car asking for a hand on the wheel.
  'highway-cruise': (const Size(823.5, 384), () {
    // The pack (400 V, 113.5 A = 45.4 kW) over the motors' 42: 3.4 kW of
    // other draws, the compressor's 1.7 and the 12 V side's 0.8 among them.
    final o = _car()
      ..onFrame(0x118, 1, [0, 0, 0x80, 0, 0, 0, 0, 0])
      ..onFrame(0x132, 1, [0x40, 0x9C, 0x90, 0xFB, 0, 0])
      ..onFrame(0x2E5, 1, [0, 0, 0, 0, 0xD0, 0x48, 0])
      ..onFrame(0x266, 1, [0, 0, 0, 0, 0x88, 0x60, 0])
      ..onFrame(0x2A7, 1, [150, 137, 75, 21, 46, 188, 5, 129])
      ..onFrame(0x2B4, 1, [183, 5, 88, 14, 34, 2])
      ..speed = 108
      ..gear = 'D'
      ..frontKw = 18
      ..rearKw = 24
      ..pedalPct = 0
      ..socPct = 71
      ..rangeMi = 214
      ..speedLimit = 110
      ..autopilot = 'AUTOPILOT'
      ..handsOn = 3
      ..nagAt = DateTime.now().subtract(const Duration(milliseconds: 3500)) // its chime 6.5 s off
      ..cruiseSet = 110
      ..followGap = 3
      ..lowBeam = true
      ..outsideC = 4.5
      ..packTempC = 24
      ..co2ppm = 820
      ..cabinC1 = 22
      ..cabinC2 = 21
      ..cabinC3 = 20
      ..fan1 = '4'
      ..fan2 = 'HIGH'
      ..buckled.addAll({'D', 'P'})
      ..navRoute = true
      ..navMinutes = 96
      ..navEnergyKwh = 38
      // A long motorway curve to the left; this drive's peaks so far.
      ..gLong = 0.02
      ..gLat = 0.12
      ..gMaxAccel = 0.31
      ..gMaxBrake = 0.42
      ..gMaxLat = 0.28;
    o.frames[0x238] = Frame(0);
    o.frames[0x2B6] = Frame(0);
    o.frames[0x3A1] = Frame(0);
    return o;
  }),
  // Town in the evening: braking on regen for a left turn, the indicator
  // mid-flash, a cyclist in the right blind spot.
  'city-turn': (const Size(823.5, 384), () {
    final o = _car()
      ..speed = 27
      ..gear = 'D'
      ..frontKw = -9
      ..rearKw = -41
      ..pedalPct = 0
      ..braking = true
      ..brakePct = 30
      ..indL = true
      ..blinkLit = true
      ..steerDeg = 150 // into the turn
      ..blindR = true
      ..socPct = 52
      ..rangeMi = 158
      ..speedLimit = 50
      ..autopilot = 'AP READY'
      ..lowBeam = true
      ..outsideC = 12
      ..packTempC = 27
      ..regenMaxKw = 84
      ..co2ppm = 640
      ..cabinC1 = 21
      ..cabinC2 = 21
      ..cabinC3 = 21
      ..fan1 = 'AUTO'
      ..fan2 = 'LOW'
      ..buckled.addAll({'D', 'P', '2L', '2R'})
      ..gLong = -0.24
      ..gLat = -0.05
      ..gMaxAccel = 0.35
      ..gMaxBrake = 0.29
      ..gMaxLat = 0.21;
    o.frames[0x238] = Frame(0);
    o.frames[0x2B6] = Frame(0);
    o.frames[0x3A1] = Frame(0);
    return o;
  }),
  // A rear-motor 5-seater: the pedals on the ring's right, no third row.
  'rear-motor-5-seats': (const Size(823.5, 384), () => _seen(_car()
    ..highBeam = true // a dark country road
    ..car = Car.modelY5Rwd
    ..speed = 64
    ..gear = 'D'
    ..rearKw = 23
    ..pedalPct = 18
    ..socPct = 77
    ..rangeMi = 231
    ..speedLimit = 70
    ..autopilot = 'AP READY'
    ..outsideC = 16
    ..packTempC = 29
    ..regenMaxKw = 70
    ..cabinC1 = 20
    ..cabinC2 = 20
    ..cabinC3 = 19
    ..fan1 = '2'
    ..fan2 = 'OFF'
    ..buckled.addAll({'D', 'P', '2R'}))),
  // A Model 3 braking at dusk, indicating left: its own corner lamps.
  'model-3': (const Size(823.5, 384), () => _seen(_car()
    ..car = Car.model3
    ..drl = true
    ..lowBeam = true
    ..braking = true
    ..indL = true
    ..blinkLit = true
    ..speed = 23
    ..gear = 'D'
    ..frontKw = -8
    ..rearKw = -14
    ..brakePct = 40
    ..socPct = 64
    ..rangeMi = 198
    ..speedLimit = 50
    ..outsideC = 9
    ..cabinC1 = 21
    ..cabinC2 = 21
    ..fan1 = '3'
    ..fan2 = 'OFF'
    ..buckled.addAll({'D', 'P'})
    ..belt2L = true)),
  // A Model Y L by night, indicating right: six seats, light bars as the
  // Y's, the second row's right seat unbuckled.
  'model-y-l': (const Size(823.5, 384), () => _seen(_car()
    ..car = Car.modelYL
    ..drl = true
    ..lowBeam = true
    ..braking = true
    ..indR = true
    ..blinkLit = true
    ..speed = 31
    ..gear = 'D'
    ..frontKw = 6
    ..rearKw = 11
    ..socPct = 71
    ..rangeMi = 250
    ..speedLimit = 50
    ..outsideC = 14
    ..cabinC1 = 21
    ..cabinC2 = 21
    ..cabinC3 = 20
    ..fan1 = '2'
    ..fan2 = '1'
    ..buckled.addAll({'D', 'P', '2L', '3R'})
    ..belt2R = true)),
  // "Car as an outline": the 7-seater's picture as its outline, the seats
  // and lights over it as on the picture, a belt left undone.
  'outline-7-seats': (const Size(823.5, 384), () => _seen(_car()
    ..speed = 0
    ..gear = 'P'
    ..socPct = 67
    ..rangeMi = 214
    ..drl = true
    ..lowBeam = true
    ..cabinC1 = 21
    ..cabinC2 = 21
    ..cabinC3 = 20
    ..fan1 = '2'
    ..buckled.addAll({'D', 'P', '2L'})
    ..belt2R = true
    ..carOutline = true)),
  // The Model 3 as its outline, at dusk, braking.
  'outline-model-3': (const Size(823.5, 384), () => _seen(_car()
    ..car = Car.model3
    ..drl = true
    ..lowBeam = true
    ..braking = true
    ..speed = 23
    ..gear = 'D'
    ..socPct = 64
    ..rangeMi = 198
    ..cabinC1 = 21
    ..cabinC2 = 21
    ..buckled.addAll({'D', 'P'})
    ..carOutline = true)),
  // A Supercharger in the cold: the pack still warming holds it back, the
  // windscreen defrosting.
  'charging': (const Size(823.5, 384), () => _seen(_car()
    ..speed = 0
    ..gear = 'P'
    ..socPct = 46
    ..rangeMi = 140
    ..charging = true
    ..chargeKw = 48
    ..chargeMaxKw = 62
    ..chargeWhy = 'COLD PACK'
    ..chargeLimitPct = 80
    ..chargeMinutes = 35
    ..outsideC = 2
    ..packTempC = 9
    ..packHeating = true
    ..co2ppm = 560
    ..cabinC1 = 20
    ..cabinC2 = 18
    ..cabinC3 = 17
    ..fan1 = 'LOW'
    ..fan2 = 'OFF'
    ..defog = 'DEFROST')), // the windscreen clearing while it charges
  // Plugged in at the charge limit, defrosting: the charger feeds part of it
  // in the background (the capture's 11.2 kW frame first, so its three
  // phases are known: OF 11), the battery the rest.
  'plugged-at-limit': (const Size(823.5, 384), () => _seen(_car()
    ..onFrame(0x264, 1, [0xD0, 0x1B, 0xA8, 0x70, 0xA0, 0x00]) // 235 V, 16 A a line, 11.2 kW: three phases
    ..onFrame(0x264, 1, [0xD0, 0x5B, 0x8B, 0x20, 0xA0, 0x00]) // held at the limit: 3.2 kW
    ..onFrame(0x132, 1, [0x70, 0x94, 0, 0, 0, 0]) // 380 V
    ..onFrame(0x2A7, 1, [0, 0, 0x40, 0x24, 0, 0xF0, 0x05, 0]) // compressor 2.9 kW
    ..packKw = 1.7
    ..speed = 0
    ..gear = 'P'
    ..socPct = 80
    ..rangeMi = 250
    ..chargeLimitPct = 80
    ..outsideC = 2
    ..packTempC = 9
    ..cabinC1 = 24
    ..cabinC2 = 18
    ..cabinC3 = 17
    ..fan1 = 'HIGH'
    ..fan2 = 'OFF'
    ..defog = 'DEFROST')),
  // Beside Google Maps: traction control stepping in on a slushy junction.
  'compact-cold': (const Size(405, 384), () => _seen(_car()
    ..speed = 22
    ..gear = 'D'
    ..frontKw = 30
    ..rearKw = 45
    ..socPct = 64
    ..rangeMi = 193
    ..speedLimit = 50
    ..outsideC = -1.5
    ..gripHeld = true
    ..packTempC = 3.5
    ..regenMaxKw = 24)),
  // WiFi up, none of the newer figures in yet: what the gaps look like.
  'no-new-data': (const Size(823.5, 384), () => _car()
    ..speed = 64
    ..gear = 'D'
    ..frontKw = 10
    ..rearKw = 20
    ..socPct = 58
    ..rangeMi = 175),
  // ScanMyTesla off: the Commander's Bluetooth alone; what only WiFi has
  // (seats, fans) must not show.
  'bluetooth-only': (const Size(823.5, 384), () => Panda()
    ..kph = true
    ..fromBt({61: 72, 66: 4, 51: 30, 53: 50, 111: 58, 112: 175, 110: 70, 81: 0x11,
        80: 0x11, 105: 3, 35: 4088, 36: 2531, 37: 368, 34: 840, 43: 1951, 44: 1949,
        132: 2900, 133: 2875, 134: 2950, 135: 2925, 159: 442, // tyres, cabin 22.1 °C
        125: 172, 126: 168, 127: 104, 128: 100})), // brakes 86, 84, 52, 50 °C
};

/// The Commander's own figures, where a scene has them: with ScanMyTesla off
/// it is linked to the car, so the route comes whole.
final _bts = <String, Commander Function()>{
  'bluetooth-only': () => Commander()
    ..show(BtLink.full, 'live') // all the car data: no WiFi stream
    ..navDest = 'Eiffel Tower, Paris'
    ..navMiles = 31.1
    ..navMinutes = 38
    ..navArrivePct = 48,
};

void main() {
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!.reset());

  for (final MapEntry(key: name, value: (size, car)) in _shots.entries) {
    testWidgets('dash: $name', (t) async {
      t.view
        ..physicalSize = size * _dpr
        ..devicePixelRatio = _dpr;
      final key = GlobalKey();
      await t.pumpWidget(MaterialApp(
          theme: kTheme,
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
              key: key,
              child: DashPage(
                  demo: car(),
                  // As in the car: connected, asking only what WiFi lacks.
                  bt: _bts[name]?.call() ?? (Commander()..show(BtLink.lean, 'ready'))))));
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      // The car's pictures decode off the test's clock: wait for them, or a
      // shot can miss them.
      await t.runAsync(() => Future.wait([
            for (final e in find.byType(Image).evaluate()) precacheImage((e.widget as Image).image, e),
          ]));
      await t.pump();
      final out = Platform.environment['DASH_SHOT'];
      if (out != null) {
        await t.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
              .toImage(pixelRatio: _dpr);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }
      await t.pumpWidget(const SizedBox());
    });
  }

  // The basic layout with the Commander's Bluetooth alone: each card as it
  // shows then (the car with its tyres and the front row's air, the pedal
  // bar where the g-meter was).
  testWidgets('basic layout on Bluetooth only', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view
      ..physicalSize = const Size(823.5, 384) * _dpr
      ..devicePixelRatio = _dpr;
    final (_, car) = _shots['bluetooth-only']!;
    final o = car()..fromBt({62: 80}); // the pedal at 32 %
    final key = GlobalKey();
    await t.pumpWidget(MaterialApp(
        theme: kTheme,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(key: key, child: DashPage(demo: o, basic: true, bt: _bts['bluetooth-only']!()))));
    await t.pump(const Duration(milliseconds: 300));
    Future<void> settle() async {
      await t.runAsync(() => Future.wait([
            for (final e in find.byType(Image).evaluate()) precacheImage((e.widget as Image).image, e),
          ]));
      await t.pump();
    }

    Future<void> shot(String name) async {
      final out = Platform.environment['DASH_SHOT'];
      if (out == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: _dpr);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    await settle();
    final left = find.byType(PageView).first, right = find.byType(PageView).last;
    await shot('basic-bt-1'); // energy, the buttons
    await t.drag(left, const Offset(0, -300));
    await t.pumpAndSettle();
    await t.drag(right, const Offset(0, -300));
    await t.pumpAndSettle();
    await settle();
    expect(find.text('PEDAL'), findsNothing); // a TextSpan: by its rich text below
    expect(find.textContaining('PEDAL', findRichText: true), findsOneWidget);
    expect(find.text('BRAKES'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_BrakeCross'),
        findsOneWidget); // the four figures on the brake cross
    await shot('basic-bt-2'); // the drive card, the route
    await t.drag(left, const Offset(0, -300));
    await t.pumpAndSettle();
    await settle();
    expect(find.image(const AssetImage('assets/car/car.png')), findsWidgets);
    await shot('basic-bt-3'); // the car
    await t.pumpWidget(const SizedBox());
  });

  // The basic layout plugged in at the limit: the energy card's plugged-in
  // table, its figures without the draws (the table has the climate).
  testWidgets('basic layout plugged in at the limit', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view
      ..physicalSize = const Size(823.5, 384) * _dpr
      ..devicePixelRatio = _dpr;
    final key = GlobalKey(), car = _shots['plugged-at-limit']!.$2();
    await t.pumpWidget(MaterialApp(
        theme: kTheme,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
            key: key,
            child: DashPage(demo: car, basic: true, bt: Commander()..show(BtLink.lean, 'ready')))));
    await t.pump(const Duration(milliseconds: 300));
    await t.runAsync(() => Future.wait([
          for (final e in find.byType(Image).evaluate()) precacheImage((e.widget as Image).image, e),
        ]));
    // 0x264 again: plugged in is 2 s fresh on the real clock, which the decode above runs on
    car.onFrame(0x264, 1, [0xD0, 0x5B, 0x8B, 0x20, 0xA0, 0x00]);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('PLUGGED IN · LIMIT 80 %'), findsOneWidget);
    expect(find.text('WALL'), findsOneWidget);
    expect(find.text('BATTERY'), findsOneWidget);
    expect(find.text('CLIMATE'), findsOneWidget); // the table's, not the figures' as well
    expect(find.text('12 V'), findsNothing);
    expect(find.text('FROM THE WALL · OF 11'), findsOneWidget);
    final out = Platform.environment['DASH_SHOT'];
    if (out != null) {
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: _dpr);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/basic-plugged.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
  });

  // The basic layout: the ring between two stacks of cards, one card of
  // each showing; a swipe up brings the next. DASH_SHOT writes both views.
  testWidgets('basic layout: cards beside the ring, swiped', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view
      ..physicalSize = const Size(823.5, 384) * _dpr
      ..devicePixelRatio = _dpr;
    final (_, car) = _shots['city-turn']!;
    final o = car()
      ..navRoute = true
      ..navMinutes = 9
      ..navEnergyKwh = 40.6 // at arrival: 10 kWh of the 50.6 left
      ..lvKw = 0.6
      ..highBeam = true; // the beams reaching past the car card's top
    final key = GlobalKey();
    await t.pumpWidget(MaterialApp(
        theme: kTheme,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
            key: key,
            child: DashPage(
                demo: o,
                basic: true,
                bt: Commander()
                  ..show(BtLink.lean, 'ready')
                  ..navMinutes = 9))));
    await t.pump(const Duration(milliseconds: 300));
    await t.runAsync(() => Future.wait([
          for (final e in find.byType(Image).evaluate()) precacheImage((e.widget as Image).image, e),
        ]));
    await t.pump();
    Future<void> shot(String name) async {
      final out = Platform.environment['DASH_SHOT'];
      if (out == null) return;
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: _dpr);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Future<void> swipe(Finder stack, int cards) async {
      for (var i = 0; i < cards.abs(); i++) {
        await t.drag(stack, Offset(0, cards > 0 ? -300 : 300));
        await t.pumpAndSettle();
      }
      await t.runAsync(() => Future.wait([
            for (final e in find.byType(Image).evaluate()) precacheImage((e.widget as Image).image, e),
          ]));
      await t.pump();
    }

    final left = find.byType(PageView).first, right = find.byType(PageView).last;
    // First cards: energy left (every draw and the pack's health: basic
    // ignores the full layout's switch, off here), the buttons right; no
    // route in the bar.
    expect(find.byType(PageView), findsNWidgets(3)); // the two card stacks and the ring
    expect(find.text('CLIMATE'), findsOneWidget);
    expect(find.text('DEGRADATION'), findsOneWidget);
    expect(find.text('12 V'), findsOneWidget);
    expect(find.text('0.6 kW'), findsOneWidget);
    expect(find.text('IMBALANCE'), findsOneWidget);
    expect(find.text('9 min'), findsNothing); // no route in the bar
    final basicPct = t.getRect(find.text('52%', findRichText: true)).height;
    final basicRing = t.getRect(find.byType(RingGauge)).height;
    final basicRow = t.getRect(find.text('DEGRADATION')).height;
    expect(o.skip, basicSkip(0, 3)); // only what the ring and these two cards read
    // The assist state at the ring's top right, whichever cards show.
    final ring = t.getRect(find.byType(RingGauge));
    final ap = t.getCenter(find.byTooltip('AP READY'));
    expect(ap.dx, greaterThan(ring.center.dx + ring.width * 0.3));
    expect(ap.dy, lessThan(ring.center.dy - ring.height * 0.3));
    await shot('basic-1');
    // One on: the drive left, the route right; the air outside on the ring,
    // as in the full layout, not in the drive card.
    await swipe(left, 1);
    await swipe(right, 1);
    expect(find.textContaining('PEAK'), findsOneWidget);
    expect(find.text('OUTSIDE'), findsNothing);
    final air = t.getCenter(find.text('12°')); // city-turn's 12
    expect(air.dx, lessThan(ring.center.dx - ring.width * 0.3)); // top left
    expect(air.dy, closeTo(ap.dy, 1.5)); // level with the Autopilot icon
    // The g-meter's circle as big as the room, centred (as the power card's
    // dial: checked side by side below).
    Rect painted(String type) =>
        t.getRect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == type));
    final ball = painted('_GPainter');
    expect(ball.height, greaterThan(180));
    expect(ball.center.dy, closeTo(t.getRect(left).center.dy, 2));
    expect(find.text('9 min'), findsOneWidget);
    // At arrival: the battery, and what the route takes of it now (52 %).
    expect(find.text('47% −5', findRichText: true), findsOneWidget);
    // The route's values the figures' size on screen (16 a little enlarged,
    // at a 1.1 line), not scaled up with the card.
    expect(t.getRect(find.text('9 min')).height, closeTo(16 * kBasicFigures * 1.1, 0.6));
    await shot('basic-2');
    // Every card on either side: the left stack on to the route as well.
    await swipe(left, 3);
    expect(find.text('9 min'), findsNWidgets(2));
    // Each side's card is kept for the next start.
    final prefs = await SharedPreferences.getInstance();
    expect((prefs.getInt('cardLeft'), prefs.getInt('cardRight')), (4, 4));
    expect(o.skip, basicSkip(4, 4));
    // Back: the car left, energy right.
    await swipe(left, -2);
    await swipe(right, -4);
    expect(find.text('CLIMATE'), findsOneWidget);
    // The whole car, as tall as the card allows with its beams in view, the
    // cards the screen's whole height (it was 233), its figures their own
    // size whatever the car's.
    final carImage = find.image(const AssetImage('assets/car/car.png'));
    final page = t.getRect(find.byType(PageView).first);
    expect(page.bottom, greaterThan(t.getRect(find.byType(RingGauge)).bottom + 40)); // past the ring, to the foot
    expect(t.getRect(carImage).height, greaterThan(285));
    expect(t.getRect(find.text('38').first).height, closeTo(21.1, 0.6)); // the figures' size kept
    // Going forward it sits low, its beams ahead in view, its tail on the
    // card; in reverse it slides up, its paths behind it in view, its nose on
    // the card.
    final forward = t.getRect(carImage).top;
    expect(forward, greaterThan(60));
    expect(t.getRect(carImage).bottom, lessThanOrEqualTo(page.bottom));
    o
      ..gear = 'R'
      ..notifyListeners();
    await t.pumpAndSettle();
    await shot('basic-reverse');
    expect(t.getRect(carImage).top, lessThan(forward - 30));
    expect(t.getRect(carImage).top, greaterThanOrEqualTo(page.top));
    o
      ..gear = 'D'
      ..notifyListeners();
    await t.pumpAndSettle();
    expect(t.getRect(carImage).top, closeTo(forward, 0.5));
    await shot('basic-3');
    // The ring swiped to the speedometer: one arc and a needle, the speed
    // small on the inner left, the limit on the inner top right, the gear
    // a little higher.
    final gear = t.getCenter(find.text('D'));
    final pages = find.byKey(const ValueKey('ringPages'));
    await t.drag(pages, const Offset(0, -300));
    await t.pumpAndSettle();
    expect(find.byType(RingGauge), findsNothing);
    final face = t.getRect(pages), figure = t.getRect(find.text('27'));
    expect(figure.center.dx, lessThan(face.center.dx - face.width * 0.15));
    final limit = t.getRect(find.text('50'));
    expect(limit.center.dx, greaterThan(face.center.dx)); // the limit top right
    expect(limit.center.dy, lessThan(face.center.dy));
    expect(t.getCenter(find.text('D')).dx, closeTo(gear.dx, 0.5));
    expect(t.getCenter(find.text('D')).dy, lessThan(gear.dy - 10));
    await shot('basic-speedo');
    // The washer low (or the cruise, or charging) line shows here too.
    o
      ..washerLow = true
      ..notifyListeners();
    await t.pump();
    expect(find.text('WASHER LOW'), findsOneWidget);
    await shot('basic-speedo-washer');
    o
      ..washerLow = false
      ..notifyListeners();
    await t.pump();
    // To the full layout by the gear and back: still the speedometer.
    await t.tap(find.text('D'));
    await t.pumpAndSettle();
    await t.tap(find.text('D'));
    await t.pumpAndSettle();
    expect(find.byType(RingGauge), findsNothing);
    // Speeding up: the needle trails a blue glow until the speed holds.
    o
      ..speed = 80
      ..notifyListeners();
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    await shot('basic-speedo-moving');
    await t.pumpAndSettle();
    // Slowing: the glow trails on the needle's other side, falling, at a
    // real drive's pace (here 2 km/h a frame).
    for (var v = 78; v >= 60; v -= 2) {
      o
        ..speed = v.toDouble()
        ..notifyListeners();
      await t.pump(const Duration(milliseconds: 100));
    }
    await shot('basic-speedo-slowing');
    await t.pumpAndSettle();
    // The power card, last on a side: the pack's power round a circle, its
    // figure in the middle.
    o
      ..packKw = 42
      ..notifyListeners();
    await swipe(right, 5);
    final kw = t.getRect(find.text('42.0')), side = t.getRect(right);
    expect(kw.center.dx, closeTo(side.center.dx, side.width * 0.15)); // in the right card, centred
    expect(kw.center.dy, closeTo(side.center.dy, side.height * 0.1)); // in the middle
    await shot('basic-power');
    // The power card left, the speedometer, the g-meter right: the two
    // circles alike, as big and as high.
    await swipe(left, 6);
    await swipe(right, -4);
    final dial = painted('_PowerFace'), meter = painted('_GPainter');
    expect(meter.height, closeTo(dial.height - 10, 1)); // the g-meter's painter sits 5 in
    expect(meter.center.dy, closeTo(dial.center.dy, 1));
    await shot('basic-dials');
    // The battery dial as big on screen as in the full layout, the figures'
    // rows a little bigger: neither scaled up with the rest of the card.
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.getRect(find.text('52%', findRichText: true)).height, closeTo(basicPct, 0.5));
    expect(t.getRect(find.byType(RingGauge)).height, closeTo(basicRing, 0.5)); // the ring the same
    expect(basicRow / t.getRect(find.text('DEGRADATION')).height, closeTo(kBasicFigures, 0.03));
    await t.pumpWidget(const SizedBox());
  });

  // The basic energy card, charging and not: the dial and what is under it
  // (the charge, or the draws) together in the card's middle.
  testWidgets('basic layout: the energy card centred, charging or not', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view
      ..physicalSize = const Size(823.5, 384) * _dpr
      ..devicePixelRatio = _dpr;
    final key = GlobalKey();
    final (_, charging) = _shots['charging']!;
    final o = charging();
    await t.pumpWidget(MaterialApp(
        theme: kTheme,
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
            key: key, child: DashPage(demo: o, basic: true, bt: Commander()..show(BtLink.lean, 'ready')))));
    await t.pump(const Duration(milliseconds: 300));
    final page = t.getRect(find.byType(PageView).first);
    final dial = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_DialPainter');
    // As much room above the dial as under the card's last row.
    void centred() {
      final top = t.getRect(dial).top, bottom = t.getRect(find.text('DEGRADATION')).bottom;
      expect((top - page.top) - (page.bottom - bottom), closeTo(0, 4));
    }

    expect(find.text('CHARGE'), findsOneWidget);
    centred();
    final out = Platform.environment['DASH_SHOT'];
    if (out != null) {
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: _dpr);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/basic-charging.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }
    o
      ..charging = false
      ..notifyListeners();
    await t.pump();
    expect(find.text('CHARGE'), findsNothing);
    expect(find.text('CLIMATE'), findsOneWidget);
    centred();
    await t.pumpWidget(const SizedBox());
  });

  // The full layout charging: no g-meter, so the dial, the charge and the
  // pack's figures sit together in the right column's middle.
  testWidgets('full layout: charging, the right column centred', (t) async {
    t.view
      ..physicalSize = const Size(823.5, 384) * _dpr
      ..devicePixelRatio = _dpr;
    final (_, charging) = _shots['charging']!;
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: charging(), bt: Commander())));
    await t.pump(const Duration(milliseconds: 300));
    final ring = t.getRect(find.byType(RingGauge)); // the row's height
    final dial = find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_DialPainter');
    final top = t.getRect(dial).top, bottom = t.getRect(find.text('DEGRADATION')).bottom;
    expect(find.text('CHARGE'), findsOneWidget);
    expect((top - ring.top) - (ring.bottom - bottom), closeTo(0, 6));
    // Washer low shows charging too: its drop beside the charge cue.
    final o = (t.widget<DashPage>(find.byType(DashPage)).demo!)
      ..washerLow = true
      ..notifyListeners();
    await t.pump();
    expect(find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.washer), findsOneWidget);
    expect(find.textContaining('MAX'), findsOneWidget);
    o.washerLow = false;
    await t.pumpWidget(const SizedBox());
  });

  // The assist state as the car's wheel on a disc at the ring's top right:
  // grey ready, blue steering, flashing amber for the hands-on nag (the wheel
  // dark on it), red and still once Autopilot is locked out. The air outside
  // at the ring's bottom left; the right column reads battery, the pack's
  // figures, then the g-meter.
  testWidgets('full layout: the Autopilot icon and the air outside by the ring, the g-meter under the figures', (t) async {
    t.view
      ..physicalSize = const Size(823, 384)
      ..devicePixelRatio = 1;
    final o = _car()
      ..speed = 60
      ..gear = 'D'
      ..socPct = 64
      ..outsideC = 4.5
      ..gLong = 0.1
      ..autopilot = 'AP READY';
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await t.pump(const Duration(milliseconds: 300));
    Color disc(String words) => (t
            .widget<Container>(find.descendant(of: find.byTooltip(words), matching: find.byType(Container)).first)
            .decoration as BoxDecoration)
        .color!;
    double fade(String words) =>
        t.widget<Opacity>(find.descendant(of: find.byTooltip(words), matching: find.byType(Opacity))).opacity;
    final ring = t.getRect(find.byType(RingGauge)), car = t.getRect(find.image(const AssetImage('assets/car/car.png')));
    final icon = t.getCenter(find.byTooltip('AP READY')), out = t.getRect(find.text('5°')); // 4.5, in whole degrees
    expect(icon.dx, greaterThan(ring.center.dx + ring.width * 0.3)); // top right
    expect(icon.dy, lessThan(ring.center.dy - ring.height * 0.25));
    expect(disc('AP READY'), const Color(0xFF5E5E5E));
    // The air outside at the top left, level with the icon, no label.
    expect(out.center.dx, lessThan(ring.center.dx - ring.width * 0.3));
    expect(out.center.dy, closeTo(icon.dy, 1.5));
    expect(out.left, greaterThan(car.right)); // clear of the car
    expect(find.text('OUTSIDE'), findsNothing);
    // Neither on the arc: the disc (radius 15) and the text's corners nearest
    // the ring wholly outside its outer edge.
    final r = (ring.width / 2 - 6) * 1.0425;
    expect(t.getSize(find.byTooltip('AP READY')), const Size(30, 30));
    expect((icon - ring.center).distance - 15, greaterThan(r));
    expect((out.bottomRight - ring.center).distance, greaterThan(r));
    expect((out.topRight - ring.center).distance, greaterThan(r));
    // The washer fluid low in the ring, between its unit and the gear, in
    // words; beside a cruise cue, its drop alone.
    o
      ..washerLow = true
      ..notifyListeners();
    await t.pump();
    final unit = t.getCenter(find.text('km/h')).dy, gear = t.getCenter(find.text('D')).dy;
    final washer = t.getCenter(find.text('WASHER LOW')).dy;
    expect(washer, allOf(greaterThan(unit + 10), lessThan(gear - 10)));
    Finder drop() => find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.washer);
    expect(drop(), findsOneWidget);
    o
      ..cruiseSet = 90
      ..notifyListeners();
    await t.pump();
    expect(find.text('WASHER LOW'), findsNothing);
    expect(find.text('SET 90'), findsOneWidget);
    expect(drop(), findsOneWidget);
    expect(disc('TACC'), const Color(0xFF0048FF)); // ready, cruise holding: TACC
    o
      ..washerLow = false
      ..cruiseSet = null
      ..notifyListeners();
    await t.pump();
    // The battery dial on top, the pack's figures under it, the g-meter
    // under them.
    final dial = t.getCenter(find.text('64%', findRichText: true)).dy;
    final figures = t.getCenter(find.text('DEGRADATION')).dy;
    expect(dial, lessThan(figures));
    expect(figures, lessThan(t.getCenter(find.textContaining('PEAK')).dy));
    o
      ..autopilot = 'AUTOPILOT'
      ..notifyListeners();
    await t.pump();
    expect(disc('AUTOPILOT'), const Color(0xFF0048FF));
    expect(fade('AUTOPILOT'), 1);
    o
      ..handsOn = 3
      ..notifyListeners();
    await t.pump();
    await t.pump(const Duration(milliseconds: 300)); // past the first blink
    expect(disc('HOLD WHEEL'), kWarn);
    expect(t.widget<GlyphIcon>(find.descendant(of: find.byTooltip('HOLD WHEEL'), matching: find.byType(GlyphIcon))).color,
        Colors.black);
    expect(fade('HOLD WHEEL'), lessThan(0.9)); // flashing
    // Its countdown to the chime round the disc (kNagChime from the warning).
    Finder nagRing() => find.descendant(
        of: find.byTooltip('HOLD WHEEL'),
        matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString() == '_RingPainter'));
    expect(nagRing(), findsOneWidget);
    // Ignored, the car chimes: red, still flashing.
    o
      ..handsOn = 4
      ..notifyListeners();
    await t.pump();
    expect(disc('HOLD WHEEL'), kAlert);
    expect(nagRing(), findsNothing); // chiming: the countdown is over
    o
      ..handsOn = 7
      ..notifyListeners();
    await t.pump();
    expect(disc('AP LOCKED'), kAlert);
    await t.pump(const Duration(milliseconds: 200));
    expect(fade('AP LOCKED'), 1); // still
    await t.pumpWidget(const SizedBox());
  });

  // The nav bar: shown only with a route; the Commander's minutes and % at
  // arrival over the bus's kWh; a long destination trims rather than wraps.
  for (final parked in [false, true]) {
    testWidgets('dash parked=$parked', (t) async {
      t.view
        ..physicalSize = const Size(823, 384)
        ..devicePixelRatio = 1;
      final o = Panda()
        ..status = 'live'
        ..frameHz = 158
        ..kph = true
        ..speed = parked ? 0 : 74
        ..gear = parked ? 'P' : 'D'
        ..frontKw = parked ? 0 : 48
        ..rearKw = parked ? 0 : 96
        ..pedalPct = parked ? 0 : 38
        ..socPct = 59
        ..cellVMax = 3.912
        ..cellVMin = 3.898
        ..packKwh = 76.4
        ..packNewKwh = 78.8
        ..domeLight = 'OFF'
        ..rangeMi = 205
        ..speedLimit = 70
        ..recirc = 'AUTO'
        ..autopilot = parked ? null : 'AUTOPILOT'
        ..tpFL = 2.9
        ..tpFR = 2.9
        ..tpRL = 2.8
        ..tpRR = 2.9
        ..lowBeam = true
        ..drl = true
        ..highBeam = false
        ..navRoute = !parked
        ..navEnergyKwh = parked ? null : 31.4
        ..doorFL = parked
        ..frunk = parked
        ..beltDriver = !parked
        ..belt3L = !parked
        ..blindL = !parked
        ..indR = !parked
        ..blinkLit = !parked
        ..braking = !parked;
      o.frames[0x238] = Frame(0); // the bus carries the route flag
      o.frames[0x2B6] = Frame(0); // the grip frame, saying nothing
      final bt = Commander()
        ..ready = true
        ..navDest = parked ? null : 'Eiffel Tower, Champ de Mars, 5 Av. Anatole France, Paris'
        ..navMiles = parked ? null : 11.2
        ..navMinutes = parked ? null : 16
        ..navArrivePct = parked ? null : 64;
      await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: bt)));
      await t.pump(const Duration(milliseconds: 700));
      expect(find.text('16 min'), parked ? findsNothing : findsOneWidget);
      expect(find.text('64%'), parked ? findsNothing : findsOneWidget);
      expect(find.text('18 km'), parked ? findsNothing : findsOneWidget); // 11.2 mi
      // Only the lights on, DRL first; GRIP has nothing to say.
      expect(find.text('HIGH'), findsNothing);
      expect(find.text('GRIP'), findsNothing);
      expect(t.getTopLeft(find.text('DRL')).dx, lessThan(t.getTopLeft(find.text('LOW')).dx));
      await t.pumpWidget(const SizedBox()); // dispose, cancel blink timer
    });
  }

  // Edge to edge, the camera's cutout widens one side of the safe area:
  // the pedal line must still grow from the ring's centre.
  testWidgets('pedal line centred on the ring beside a cutout', (t) async {
    t.view
      ..physicalSize = const Size(823, 384)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(left: 28)
      ..viewPadding = const FakeViewPadding(left: 28);
    final o = _car()
      ..speed = 60
      ..gear = 'D'
      ..pedalPct = 50;
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await t.pump(const Duration(milliseconds: 300));
    final line = find.byWidgetPredicate((w) => w is Container && w.color == kAccent);
    expect(t.getCenter(line).dx, closeTo(t.getCenter(find.byType(RingGauge)).dx, 0.5));
    await t.pumpWidget(const SizedBox());
  });

  // Frames captured in the car on a short route
  // (8 min to a 4.4 km destination, 60 % now): the energy the route takes
  // and the range it uses, its length to a tenth, and a buckled seat green.
  testWidgets('trip energy, route length and a buckled seat', (t) async {
    t.view
      ..physicalSize = const Size(823, 384)
      ..devicePixelRatio = 1;
    final o = Panda()
      ..status = 'live'
      ..kph = true
      ..gear = 'D'
      ..packKwh = 81.76
      ..packLeftKwh = 50.62
      ..packBufferKwh = 3.68
      ..rangeMi = 192
      ..navRoute = true
      ..navMinutes = 8
      ..navEnergyKwh = 49.44
      ..cabinC1 = 21
      ..cabinC3 = 17
      ..buckled.add('D');
    o.frames[0x238] = Frame(0);
    o.frames[0x3A1] = Frame(0);
    final bt = Commander()..navMiles = 2.734;
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: bt)));
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('1.2 kWh'), findsOneWidget); // 50.62 - 49.44
    expect(find.text('4.4 km'), findsOneWidget);
    // 301 km at arrival, 8 less than the 309 now.
    expect(find.textContaining('301 km', findRichText: true), findsOneWidget);
    expect(find.textContaining('−8', findRichText: true), findsOneWidget);
    // The image's driver seat tinted green; the rest grey, none red.
    Finder seats(Color c) => find.byWidgetPredicate((w) => w is Image && w.color == c);
    expect(seats(kRegen), findsOneWidget);
    expect(t.widget<Image>(seats(kRegen)).image, const AssetImage('assets/car/seat_D.png'));
    expect(seats(kAlert), findsNothing);
    expect(find.text('17°'), findsOneWidget);
    o
      ..belt3R = true // someone sat in the back, unbuckled
      ..notifyListeners();
    await t.pump();
    expect(t.widget<Image>(seats(kAlert)).image, const AssetImage('assets/car/seat_3R.png'));
    // That row's figure steps off the red seat; the others stay.
    expect(find.text('17°'), findsNothing);
    expect(find.text('21°'), findsOneWidget);
    // A 5-seater (as picked): no third row to chime from or show.
    o
      ..car = Car.modelY5
      ..notifyListeners();
    await t.pump();
    expect(seats(kAlert), findsNothing);
    expect(o.anyBeltUnbuckled, isFalse);
    expect(find.image(const AssetImage('assets/car/seat_3R.png')), findsNothing);
    expect(find.text('17°'), findsOneWidget); // the rear air, in the boot
    // The left indicator, mid-flash: lit on the car's left only.
    o
      ..indL = true
      ..blinkLit = true
      ..notifyListeners();
    await t.pump();
    final lights = [
      for (final e in find.byType(CustomPaint).evaluate())
        if ((e.widget as CustomPaint).painter case final p? when p.runtimeType.toString() == '_CarLights') p as dynamic,
    ];
    expect(lights, hasLength(2)); // the glow under the car, the lamps over it
    expect(lights.every((p) => p.left == true && p.right == false), isTrue);
    expect(find.image(const AssetImage('assets/car5/car.png')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  // Before the belts are heard no seat is coloured: the picture's own dark
  // seats show, never a green or red that is not known.
  testWidgets('no seat colour before the belt frame', (t) async {
    t.view
      ..physicalSize = const Size(823, 384)
      ..devicePixelRatio = 1;
    final o = Panda()
      ..status = 'live'
      ..gear = 'D'
      ..beltDriver = true
      ..buckled.add('P'); // neither trusted without the chime's frame
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await t.pump(const Duration(milliseconds: 700));
    expect(find.image(const AssetImage('assets/car/car.png')), findsOneWidget);
    expect(
        find.byWidgetPredicate((w) => w is Image && w.image is AssetImage && (w.image as AssetImage).assetName.contains('seat_')),
        findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  // A Commander that is not a key to the car sends no nav fields: minutes
  // and kWh come off the bus, and values with nothing to show stay hidden.
  testWidgets('nav from the bus alone', (t) async {
    t.view
      ..physicalSize = const Size(823, 384)
      ..devicePixelRatio = 1;
    final o = Panda()
      ..status = 'live'
      ..gear = 'D'
      ..navRoute = true
      ..navMinutes = 16
      ..navEnergyKwh = 31.4;
    o.frames[0x238] = Frame(0);
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('16 min'), findsOneWidget);
    expect(find.text('31.4 kWh'), findsOneWidget);
    expect(find.byIcon(Icons.place), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
}
