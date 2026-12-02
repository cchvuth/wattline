import 'package:flutter_test/flutter_test.dart';
import 'package:tesla_dash/bt_stats.dart';
import 'package:tesla_dash/car_actions.dart';
import 'package:tesla_dash/commander.dart';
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
      expect(gridText(gridDefault()), screens.replaceFirst('proj:2x1;', ''));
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
      expect(gridLoad(''), hasLength(gridDefault().length));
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

    test('the default set: first fit, row by row, page after page', () {
      final (p, pages) = gridPack(gridDefault(), 8);
      expect(pages, 2);
      expect([for (final x in p.take(3)) (x.page, x.col, x.row)], [(0, 0, 0), (0, 2, 0), (0, 4, 0)]);
      expect((p[3].page, p[3].col, p[3].row), (0, 0, 2)); // the nav: no room for 4 beside the gauges
      expect((p[5].page, p[5].col, p[5].row), (0, 6, 0)); // the 3 in 1 back up beside the battery
      expect((p[8].page, p[8].col, p[8].row), (1, 0, 0)); // the tyres: no 2 rows left, page 2
      expect((p[9].page, p[9].col, p[9].row), (1, 2, 0)); // and the rest after it, never back
      expect(p.every((x) => x.page >= 0 && x.row + x.h <= 4 && x.col + x.w <= 8), isTrue);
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
}
