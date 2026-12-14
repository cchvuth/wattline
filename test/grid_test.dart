import 'package:flutter_test/flutter_test.dart';
import 'package:tesla_dash/bt_stats.dart';
import 'package:tesla_dash/car_actions.dart';
import 'package:tesla_dash/commander.dart';
import 'package:tesla_dash/glyphs.dart';
import 'package:tesla_dash/grid.dart';
import 'package:tesla_dash/panda.dart';

/// sint32 as the Commander sends it, zigzagged.
int zz(int v) => v < 0 ? -v * 2 - 1 : v * 2;

void main() {
  // The screens' default set as their grid_text writes it (with its
  // projection button, which the phone has not).
  const screens = 'speed:2x2;power:2x2;battery:2x2;nav:4x1;media:4x1;combo:2x1:outside,cabin,lv_v;clock:1x1;links:1x1;'
      'proj:2x1;tyres:2x2;stat:2x1:range;stat:2x1:pack_left;stat:1x1:imbalance;stat:1x1:degradation;'
      'act:1x1:Open|Trunk;act:1x1:Open|Frunk;act:1x1:Open|Glovebox;act:1x1:Lock / Unlock|Lock';

  group('layout text', () {
    test("reads the screens' text, the projection left out, and writes it back", () {
      final l = gridParse(screens);
      expect(l, hasLength(17));
      expect(gridText(l), screens.replaceFirst('proj:2x1;', ''));
      // the default sets: every widget read (the projection left out), and their text stable once written
      for (final (n, text) in [(8, kGridNarrow), (10, kGridMid), (14, kGridWide)]) {
        final want = text.split(';').where((t) => t != '|' && !t.startsWith('proj:')).length;
        expect(gridDefault(n), hasLength(want));
        expect(gridText(gridParse(gridText(gridDefault(n)))), gridText(gridDefault(n)));
      }
    });

    test('every type and size, and args, round trip', () {
      final b = <String>[];
      for (final t in GwType.values) {
        for (final (w, h) in t.sizes) {
          b.add(switch (t) {
            GwType.stat => 'stat:${w}x$h:cell_avg',
            GwType.act => 'act:${w}x$h:Autopilot|Follow Distance',
            GwType.combo => 'combo:${w}x$h:soc,tyre_fl,cabin',
            GwType.trip => 'trip:${w}x$h:2',
            _ => '${t.key}:${w}x$h',
          });
        }
      }
      final text = b.join(';');
      expect(gridText(gridParse(text)), text);
    });

    test('each widget its own page: "|" between pages, read and written', () {
      const text = 'stat:2x2:soc;stat:2x2:power;|;stat:2x1:range';
      final l = gridParse(text);
      expect([for (final g in l) g.page], [0, 0, 1]);
      expect(gridText(l), text);
      final (p, pages) = gridPack(l, 8);
      expect(pages, 2);
      expect(p[2].page, 1); // the range on page 2, room on page 1 or not
      // A removal leaves the others where they are: nothing floods across.
      expect(gridText(l.sublist(1)), 'stat:2x2@2,0:power;|;stat:2x1@0,0:range'); // (with their places now)
      // Written by page, each page's own order kept; empty pages closed up.
      final m = gridParse('|;|;stat:1x1:soc;|;stat:1x1:range');
      expect([for (final g in m) g.page], [2, 3]);
      final (q, _) = gridPack(m, 8);
      expect([for (final x in q) x.page], [0, 1]);
      expect([for (final g in m) g.page], [0, 1]); // (where they landed, from now on)
      final n = [GridItem(GwType.clock, 0, null, 1), GridItem(GwType.links, 0, null, 0), GridItem(GwType.clock, 1, null, 1)];
      expect(gridText(n), 'links:1x1;|;clock:1x1;clock:2x1');
      // One that no longer fits goes on to the next page, and stays there.
      final o = gridParse(List.filled(5, 'speed:4x2').join(';'));
      final (r, _) = gridPack(o, 8);
      expect([for (final x in r) x.page], [0, 0, 0, 0, 1]);
      expect(gridText(o), 'speed:4x2@0,0;speed:4x2@4,0;speed:4x2@0,2;speed:4x2@4,2;|;speed:4x2@0,0');
    });

    test('a corrupt layout reads what it can, never throws', () {
      expect(() => gridParse('stat:99999999999999999999x1:soc;trip:2x2:99999999999999999999;;;:::'), returnsNormally);
    });

    test('what does not read is left out; sizes and trips as grid.c', () {
      final l = gridParse('stat:2x1:nope;combo:2x1:outside,cabin;stat:9x9:soc;trip:2x2;trip:4x2:-3;;wat:1x1;'
          'act:1x1:Open|Nothing;clock:1x1:5;stat:2x2:soc,extra');
      expect(gridText(l), 'stat:1x1:soc;trip:2x2:0;trip:4x2:0;clock:1x1:5');
    });

    test('a text too long for the settings line is none', () {
      final many = List.generate(kGridMax, (_) => GridItem(GwType.act, 0, [actFind('Seat Adjustment', 'Store Right Seat Profile'), -1, -1]));
      expect(gridText(many).length < kGridTextMax || gridText(many).isEmpty, isTrue);
      expect(gridText(many), isEmpty); // 48 x 47 characters
      expect(gridLoad('', 8), hasLength(gridDefault(8).length));
    });
  });

  group('packing', () {
    test('the phone: 8 columns of about square cells, 4 rows', () {
      final g = GridGeom(823, 384);
      expect(g.cols, 8);
      expect(g.ch, closeTo(86.5, 0.01)); // (384 - 8 - 12 - 18) / 4
      expect(g.cw, closeTo((807 - 7 * 6) / 8, 0.01));
      final e = GridGeom(823, 384, editing: true);
      expect(e.cols, 8);
      expect(e.bar, closeTo(43.25, 0.01));
      expect(e.ch, closeTo(86.5 - (43.25 + 8) / 4, 0.01));
      expect(GridGeom(411, 384).cols, 4); // half a screen: at least 4
      expect(GridGeom(1920 - 16, 720).cols, 10);
    });

    test("the phone's default set fills its four pages (driving, parked, charging, comfort), no hole", () {
      final (p, pages) = gridPack(gridDefault(8), 8);
      expect(pages, 4);
      expect(p.every((x) => x.page >= 0 && x.row + x.h <= 4 && x.col + x.w <= 8), isTrue);
      for (var pg = 0; pg < 4; pg++) {
        expect(p.where((x) => x.page == pg).fold(0, (a, x) => a + x.w * x.h), 32);
      }
      expect([for (final x in p.take(3)) (x.page, x.col, x.row)], [(0, 0, 0), (0, 0, 1), (0, 0, 2)]); // (down its left)
    });

    test('first fit, row by row, page after page', () {
      final l = gridParse('speed:2x2;power:2x2;battery:2x2;nav:4x1;media:4x1;combo:2x1:outside,cabin,lv_v;clock:1x1;'
          'links:1x1;tyres:2x2;stat:2x1:range;stat:2x1:pack_left');
      final (p, pages) = gridPack(l, 8);
      expect(pages, 2);
      expect((p[3].page, p[3].col, p[3].row), (0, 0, 2)); // the nav: no room for 4 beside the gauges
      expect((p[5].page, p[5].col, p[5].row), (0, 6, 0)); // the 3 in 1 back up beside the battery
      expect((p[8].page, p[8].col, p[8].row), (1, 0, 0)); // the tyres: no 2 rows left, page 2
      expect((p[9].page, p[9].col, p[9].row), (0, 0, 3)); // the next, smaller, in the first free place from the top
    });

    test('each widget at its place: an edit\'s keeps it, the others make room, nothing rushes in', () {
      final l = gridParse('speed:2x2@0,0;power:2x2@2,0;battery:2x2@4,0');
      l[0].size = GwType.speed.sizes.indexOf((4, 2)); // the speedometer wider: power pushed on
      final (p, _) = gridPack(l, 8, fix: 0);
      expect([(p[0].col, p[0].row), (p[2].col, p[2].row)], [(0, 0), (4, 0)]);
      expect((p[1].col, p[1].row), isNot((2, 0)));
      expect(gridText(l), 'speed:4x2@0,0;battery:2x2@4,0;power:2x2@6,0');
      l[0].size = 0; // back to 2x2: the room it leaves stays empty
      final (q, _) = gridPack(l, 8, fix: 0);
      expect([(q[0].col, q[0].row), (q[1].col, q[1].row), (q[2].col, q[2].row)], [(0, 0), (6, 0), (4, 0)]);
      expect(gridText(gridParse('speed:2x2@0,0;power:2x2')), 'speed:2x2@0,0;power:2x2');
      expect(gridParse('clock:1x1@3,2')[0].col, 3);
      expect(gridParse('clock:1x1@40,9')[0].col, -1); // (outside the grid: none)
    });

    test('wider than the grid is cut to it; 8 pages at most', () {
      final (p, _) = gridPack([GridItem(GwType.nav, 1)], 3);
      expect(p.single.w, 3);
      final l = List.generate(33, (_) => GridItem(GwType.speed));
      final (q, pages) = gridPack(l, 4);
      expect(pages, 8);
      expect(q.take(32).every((x) => x.page >= 0), isTrue);
      expect(q.last.page, -1);
      expect(gridRoom(l, 4), isFalse);
      expect(gridRoom(l.take(32).toList(), 4), isTrue);
    });

    test('fields: the page shown, a trip anywhere, the gear, a button state', () {
      final l = gridParse('power:2x2;stat:1x1:cell_tmax;act:1x1:Open|Trunk;act:1x1:Seat Massage|Left Seat Massage;'
          'speed:4x2;speed:4x2;speed:4x2;trip:2x1');
      final (p, _) = gridPack(l, 8);
      expect(gridFields(l, p, 0), [28, 29, 35, 36, 37, 41, 61, 62, 63, 64, 65, 66, 105, 106, 107, 110, 111, 118, 130]);
      expect(gridFields(l, p, 1), [28, 29, 35, 36, 37, 61, 62, 63, 64, 65, 66, 105, 106, 107, 110, 111]);
    });
  });

  test('the grid narrows the Commander to its fields, the glows and the trips kept', () {
    final c = Commander();
    expect(c.fullFields, contains(159)); // no grid: all of it
    c.gridFields = [66, 132];
    expect(c.fullFields, containsAll([6, 7, 8, 9, 101, 130, 131, 28, 29, 35, 36, 37, 61, 63, 64, 65, 106, 107, 111, 132]));
    expect(c.fullFields, isNot(contains(159)));
    c.gridFields = const [];
    expect(c.fullFields, contains(159));
  });

  // The grid's re-subscribe path, with a stand-in for the wire: a second
  // after the fields change, at the level the session has, after a press;
  // the session's time untouched; nothing while WiFi is live.
  testWidgets('the grid re-subscribes on its own path', (t) async {
    final c = _Wire()..show(BtLink.full, 'ready');
    final at = c.subscribedAtNow;
    c.gridFields = [66, 132];
    await t.pump(const Duration(milliseconds: 500));
    expect(c.sent, isEmpty); // (a second's wait: a page turned twice is one)
    c.gridFields = [66, 133];
    await t.pump(const Duration(milliseconds: 900));
    expect(c.sent, isEmpty);
    await t.pump(const Duration(milliseconds: 200));
    expect(c.sent, hasLength(1));
    expect(c.sent.single, containsAll([133, 63, 106, 61]));
    expect(c.sent.single, isNot(contains(132)));
    c.gridFields = [66, 133]; // the same: nothing
    await t.pump(const Duration(seconds: 2));
    expect(c.sent, hasLength(1));
    // A press in flight: it waits, then goes.
    c.busy = true;
    c.gridFields = [66, 134];
    await t.pump(const Duration(milliseconds: 1100));
    expect(c.sent, hasLength(1));
    c.busy = false;
    await t.pump(const Duration(milliseconds: 1100));
    expect(c.sent, hasLength(2));
    expect(c.subscribedAtNow, at); // (the level's clock is the refit's)
    expect(c.link, BtLink.full); // the level as it was: no redial
    // WiFi live on a full session: nothing (its lean redial, the refit's 3 s
    // on, brings the grid's).
    c.wifiLive = true;
    c.gridFields = [66, 135];
    await t.pump(const Duration(milliseconds: 1500));
    expect(c.sent, hasLength(2));
    c.dispose(); // (before the refit's redial: no Bluetooth in a test)
    // WiFi live, a lean session: the grid's fields from Bluetooth all the
    // same, with what WiFi lacks; the grid gone, the lean list again.
    final l = _Wire()..show(BtLink.lean, 'ready');
    l.wifiLive = true;
    l.gridFields = [66, 132];
    await t.pump(const Duration(milliseconds: 1100));
    expect(l.sent.single, containsAll([6, 7, 8, 9, 101, 130, 131, 66, 132]));
    expect(l.leanFields, l.sent.single);
    l.gridFields = const [];
    await t.pump(const Duration(milliseconds: 1100));
    expect(l.sent.last, [6, 7, 8, 9, 101, 130, 131]);
    expect(l.link, BtLink.lean);
    l.dispose();
  });

  group('stats', () {
    test('from the Commander: zigzag, scales, floats, NaN when missing', () {
      final o = Panda()..kph = true;
      o.fromBt({
        28: 38000, // 380.00 V
        29: zz(-553), // 55.3 A drawn
        41: zz(50), // 25 °C
        77: zz(1560), // 15.6 V
        7: 11.2, // miles, a float
        8: 38.0,
        38: zz(131), // 25.5 °C
        66: 4,
        101: 0x81, // recirculating, an S3XY press
        81: 0x10, // low beam on the right
        24: 250, // out of range: none
      });
      final gs = btStatsEval(o);
      double v(String k) => gs[btStatFind(k)];
      expect(v('pack_v'), closeTo(380, 1e-9));
      expect(v('pack_a'), closeTo(55.3, 1e-9));
      expect(v('power'), closeTo(21.014, 1e-3));
      expect(v('cell_tmax'), 25);
      expect(v('lv_v'), closeTo(15.6, 1e-9));
      expect(v('nav_dist'), closeTo(18.02, 0.01));
      expect(v('nav_min'), 38);
      expect(v('inlet_pt'), 25.5);
      expect(v('gear'), 'D'.codeUnitAt(0));
      expect(btStatWord(bsGear, v('gear')), 'D');
      expect(v('recirc'), 1);
      expect(v('low_beam'), 1);
      expect(v('fan').isNaN, isTrue);
      expect(v('brightness').isNaN, isTrue);
      expect(v('speed').isNaN, isTrue); // not pushed
      expect(v('door_fl').isNaN, isTrue);
      o.fromBt({61: 0, 113: 2});
      expect(btStatsEval(o)[bsSpeed], 0);
      expect(btStatsEval(o)[bsDoorFl], 0);
    });

    test('Bluetooth alone: no WiFi value in a grid figure', () {
      final o = Panda()
        ..status = 'live' // the WiFi stream's values in the dash's car state
        ..speed = 50
        ..packKw = 30
        ..doorFL = true
        ..socPct = 70;
      o.fromBt({112: 175, 61: 0}); // (kept while WiFi is live, not applied to the dash's)
      final gs = btStatsEval(o);
      expect(gs[bsSpeed], 0); // Bluetooth's 0, not WiFi's 50
      expect(gs[bsPower].isNaN, isTrue); // no 28/29 pushed: none, not the stream's
      expect(gs[bsDoorFl].isNaN, isTrue);
      expect(gs[bsSoc].isNaN, isTrue); // (Bluetooth's 111 not pushed)
      expect(gs[bsRange], closeTo(175 * 1.609344, 1e-6));
      expect(o.speed, 50); // the dash's own as it was
    });

    test("Bluetooth gone: the grid's figures with it, none of the last session's", () {
      final o = Panda()..fromBt({112: 175, 111: 60, 132: 116});
      expect(btStatsEval(o)[bsRange], isNot(isNaN));
      o.fromBt(null);
      final gs = btStatsEval(o);
      expect(gs[bsRange].isNaN && gs[bsSoc].isNaN && gs[bsTyreFl].isNaN, isTrue);
    });

    test('every key unique, every stat its fields', () {
      expect({for (final s in kBtStats) s.key}, hasLength(kBtStats.length));
      expect(kBtStats.every((s) => s.fields.isNotEmpty), isTrue);
      expect(kBtStats, hasLength(btStatsEval(Panda()).length));
      // The rear rows' seat heaters stay in.
      expect(btStatFind('seat_rl') >= 0 && btStatFind('seat_rc') >= 0 && btStatFind('seat_rr') >= 0, isTrue);
    });

    test('buttons lit as the car is', () {
      final o = Panda();
      o.fromBt({109: 3, 118: 1, 66: 4});
      final gs = btStatsEval(o);
      final follow = kCarActions[actFind('Autopilot', 'Follow Distance')];
      expect([for (var j = 0; j < 4; j++) actLit(follow, j, gs, live: true)], [false, true, false, false]);
      expect(actLit(kCarActions[actFind('Open', 'Trunk')], -1, gs, live: true), isTrue);
      expect(actLit(kCarActions[actFind('Open', 'Trunk')], -1, gs, live: false), isFalse);
      expect(actLit(kCarActions[actFind('Gear Shift', 'Set to D')], -1, gs, live: true), isTrue);
      expect(actAt(follow, gs, live: true), 1);
      o.fromBt({105: 2});
      expect(actLit(kCarActions[actFind('Autopilot', 'Autopilot ON')], -1, btStatsEval(o), live: true), isTrue);
      o.fromBt({105: 4}); // not steering (2, 3 only)
      expect(actLit(kCarActions[actFind('Autopilot', 'Autopilot ON')], -1, btStatsEval(o), live: true), isFalse);
      expect(actLit(kCarActions[actFind('Open', 'Frunk')], -1, gs, live: true), isFalse); // no data
      final m = kCarActions[actFind('Seat Massage', 'Left Seat Massage')];
      expect(actLit(m, -1, gs, live: true, massage: (3, 0)), isTrue);
      expect(actLit(m, 0, gs, live: true, massage: (3, 0)), isTrue); // Soft
      expect(actLit(m, 1, gs, live: true, massage: (3, 0)), isFalse);
      expect(kActRules.every((r) => actFind(r.group, r.name) >= 0), isTrue);
    });

    test('warnings: a low tyre first, critical', () {
      final gs = List<double>.filled(kBtStats.length, double.nan);
      gs[bsTyreFl + 2] = 2.1;
      gs[bsTrunk] = 1;
      final (w, crit) = gridWarnings(gs);
      expect(w, ['Rear left tyre low', 'Trunk open']);
      expect(crit, 1);
    });
  });

  group('trips', () {
    test('a charge is not energy used; regen on the move is', () {
      final t = Trips();
      var now = DateTime(2026, 12, 2, 10);
      for (var i = 0; i <= 60; i++) {   // parked on a charger: the pack's power below 0
        t.tick(now, soc: 60, speed: 0, kw: -11, live: true, kph: true);
        now = now.add(const Duration(seconds: 1));
      }
      expect(t.trips[tripA].kwh, closeTo(0, 1e-9));
      for (var i = 0; i < 36; i++) {   // downhill, 36 s at -10 kW: regen counts against what was drawn
        t.tick(now, soc: 60, speed: 50, kw: -10, live: true, kph: true);
        now = now.add(const Duration(seconds: 1));
      }
      expect(t.trips[tripA].kwh, closeTo(-0.1, 1e-9));
    });
    test('distance and energy over time, kept as text', () {
      final t = Trips();
      var now = DateTime(2026, 12, 2, 10);
      for (var i = 0; i <= 60; i++) {
        t.tick(now, soc: 60, speed: 60, kw: 15, live: true, kph: true);
        now = now.add(const Duration(seconds: 1));
      }
      expect(t.trips[tripA].dist, closeTo(1, 1e-9));
      expect(t.trips[tripA].kwh, closeTo(0.25, 1e-9));
      expect(t.trips[tripA].moving, closeTo(60, 1e-9));
      // A gap is not counted.
      t.tick(now.add(const Duration(seconds: 30)), soc: 60, speed: 60, kw: 15, live: true, kph: true);
      expect(t.trips[tripA].dist, closeTo(1, 1e-9));
      final u = Trips()..load(t.text());
      expect(u.text(), t.text());
      expect(u.day, t.day);
      expect(u.trips[tripToday].dist, closeTo(1, 0.01));
      expect(u.socLow.isNaN, isTrue); // seen only parked
      // In miles: the speed taken as mph.
      final m = Trips();
      m.tick(now, soc: double.nan, speed: 36, kw: double.nan, live: true, kph: false);
      m.tick(now.add(const Duration(seconds: 1)), soc: double.nan, speed: 36, kw: double.nan, live: true, kph: false);
      expect(m.trips[0].dist, closeTo(36 * 1.609344 / 3600, 1e-9));
    });

    test('today from midnight, since charge from a charge, A and B by hand', () {
      final t = Trips();
      final day = DateTime(2026, 12, 2, 23, 59, 58);
      t.tick(day, soc: 50, speed: 50, kw: 10, live: true, kph: true);
      t.tick(day.add(const Duration(seconds: 1)), soc: 50, speed: 50, kw: 10, live: true, kph: true);
      expect(t.trips[tripToday].secs, 1);
      t.tick(day.add(const Duration(seconds: 3)), soc: 50, speed: 0, kw: 0, live: true, kph: true); // past midnight
      expect(t.trips[tripToday].secs, 2); // reset, then counted
      expect(t.trips[tripA].secs, 3);
      // Charged parked: 2 points over the lowest seen.
      t.tick(day.add(const Duration(seconds: 4)), soc: 52, speed: 0, kw: -5, live: true, kph: true);
      expect(t.trips[tripCharge].secs, 1);
      expect(t.trips[tripA].secs, 4);
      t.reset(tripA);
      expect(t.trips[tripA].secs, 0);
      expect(t.trips[tripB].secs, 4);
      expect(t.tick(day.add(const Duration(seconds: 5)), soc: 52, speed: 0, kw: 0, live: true, kph: true), isTrue);
      expect(Trips()..load('garbage'), isA<Trips>().having((x) => x.day, 'day', -1));
    });
  });
  test('no two car actions share an icon; each symbol exists, each C name differs', () {
    final icons = [for (final a in kCarActions) a.icon];
    expect(icons.toSet(), hasLength(icons.length));
    for (final k in icons) {
      final base = k.split('+').first;
      expect(kActionIcons.containsKey(base) || kActionSvgs.containsKey(base), isTrue, reason: k);
      if (k.contains('+')) expect(badgeOk(k.substring(k.indexOf('+') + 1)), isTrue, reason: k);
    }
    expect({for (final k in icons) actionIconName(k)}, hasLength(icons.length));
  });

  test('the page automation: a situation once it has held (2 s; charging 10 s), said once', () {
    final gs = List<double>.filled(bsGear + bsPower + 10, double.nan);
    final t = GridSituation();
    expect(t.feed(gs, true, 0), isNull); // no gear: nothing
    gs[bsGear] = 'P'.codeUnitAt(0).toDouble();
    gs[bsPower] = 0.3;
    expect(t.feed(gs, true, 1000), isNull);
    expect(t.feed(gs, true, 2999), isNull);
    expect(t.feed(gs, true, 3000), kSitPark);
    expect(t.feed(gs, true, 9000), isNull); // said once
    gs[bsGear] = 'D'.codeUnitAt(0).toDouble();
    expect(t.feed(gs, true, 10000), isNull);
    gs[bsGear] = 'P'.codeUnitAt(0).toDouble(); // back within 2 s: no drive said
    expect(t.feed(gs, true, 11000), isNull);
    expect(t.feed(gs, true, 14000), isNull);
    gs[bsGear] = 'R'.codeUnitAt(0).toDouble();
    t.feed(gs, true, 15000);
    expect(t.feed(gs, true, 17000), kSitDrive); // R counts as driving
    gs[bsGear] = 'P'.codeUnitAt(0).toDouble();
    gs[bsPower] = -7.2; // plugged in
    t.feed(gs, true, 20000);
    expect(t.feed(gs, true, 25000), isNull); // (not yet: 10 s)
    expect(t.feed(gs, true, 30000), kSitCharge);
    expect(t.feed(gs, false, 40000), isNull); // the data gone: nothing
    gs[bsPower] = 0;
    t.feed(gs, true, 50000);
    expect(t.feed(gs, true, 52000), kSitPark);
  });

}

/// A Commander whose subscriptions go nowhere, counted.
class _Wire extends Commander {
  final sent = <List<int>>[];
  @override
  bool get hasSession => true;
  @override
  Future<void> sendGridSubscription(int level, List<int> fields) async {
    sent.add(fields);
    markSubscribed(fields); // (as the real path: its own repeat check sees it)
  }
}
