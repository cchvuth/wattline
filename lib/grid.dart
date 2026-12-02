import 'dart:math';

import 'bt_stats.dart';
import 'car_actions.dart';

/// The Bluetooth grid's model, as the screens' ui/grid.c (wattline-embedded
/// docs/GRID.md): the widget types and their sizes, the layout's text (saved
/// as `grid`, the same text on the phone and the screens), the default set,
/// exactly 4 rows packed first fit page after page, the trips, the warnings
/// and the buttons' states. The phone has no projection widget: a layout
/// from a screen with one reads without it. The view is lib/grid_view.dart.

enum GwType {
  stat('stat', 'Figure', [(1, 1), (1, 2), (2, 1), (2, 2), (4, 2), (4, 4)]),
  act('act', 'Button', [(1, 1), (2, 1), (2, 2)]),
  combo('combo', '3 in 1', [(2, 1), (2, 2)]),
  trip('trip', 'Trip', [(2, 1), (2, 2), (4, 2)]),
  nav('nav', 'Navigation', [(2, 1), (4, 1), (4, 2)]),
  media('media', 'Media', [(2, 1), (4, 1), (4, 2)]),
  speed('speed', 'Speedometer', [(2, 2), (4, 2), (4, 4), (1, 2)]),
  power('power', 'Power', [(2, 2), (4, 2), (4, 4), (1, 2)]),
  battery('battery', 'Battery', [(1, 1), (2, 2), (4, 2), (4, 4), (1, 2)]),
  tyres('tyres', 'Tyres', [(1, 1), (2, 2)]),
  warn('warn', 'Warnings', [(2, 1), (4, 2)]),
  clock('clock', 'Clock', [(1, 1), (2, 1)]),
  links('links', 'Connections', [(1, 1), (2, 1)]);

  const GwType(this.key, this.name, this.sizes);
  final String key, name;
  final List<(int, int)> sizes; // (w, h) in cells

  /// Its args are stats (by key in the text).
  bool get statArgs => this == stat || this == combo;
}

const kGridMax = 48, kGridPages = 8, kGridRows = 4;

/// The screens' settings line for the layout: a longer text is not kept.
const kGridTextMax = 1600;

/// One widget: its type, its size (an index into [GwType.sizes]), what it
/// shows (a stat, a car action ([kCarActions]), three stats, a trip period;
/// -1 none) and its place: its page and its cell (col, row; -1 none yet). Its
/// own: a removal or a smaller size elsewhere moves nothing into it.
class GridItem {
  GridItem(this.type, [this.size = 0, List<int>? arg, this.page = 0, this.col = -1, this.row = -1])
      : arg = arg ?? [-1, -1, -1];
  final GwType type;
  int size, page, col, row;
  final List<int> arg;
  (int, int) get wh => type.sizes[size];
  GridItem copy() => GridItem(type, size, List.of(arg), page, col, row);
}

int _actByKey(String key) {
  if (!key.contains('|')) return -1;
  for (var k = 0; k < kCarActions.length; k++) {
    if (carKey(kCarActions[k]) == key) return k;
  }
  return -1;
}

int actFind(String group, String name) => _actByKey('$group|$name');

/// A button's group as the grid shows it (its caption, the catalogue): a
/// plainer word for three of the S3XY app's; the key (and the car panel, the
/// home slots) keep the S3XY name.
String actGroup(String group) => switch (group) {
      'Open' => 'Body',
      'Lock / Unlock' => 'Locks',
      'Others' => 'More',
      'Climate Control' => 'Climate',
      'Traction Control' => 'Traction',
      'Ride And Handling' => 'Handling',
      'Seat Adjustment' => 'Seat position',
      'Regen Braking' => 'Regen',
      'Stopping Mode' => 'Stopping',
      'Gear Shift' => 'Gear',
      _ => group,
    };

// C's atoi: the leading digits (a sign first), 0 none.
int _atoi(String s) {
  final m = RegExp(r'^\s*([+-]?\d+)').firstMatch(s);
  return m == null ? 0 : int.tryParse(m[1]!) ?? 0; // (a corrupt saved layout must not throw)
}

// strtok's split: empty tokens skipped.
List<String> _tok(String s, String by) => s.split(by).where((t) => t.isNotEmpty).toList();

/// The layout's text: "type:WxH@col,row:arg,arg,arg" widgets, ';' between; a
/// stat by its key, an action by its "Group|Name", a size as WxH, its place
/// after "@" (none: placed where it fits); a "|" between widgets the next page
/// (a layout without: all on the first, packed over as they fit). What does
/// not read is left out; an unknown size is the type's first.
List<GridItem> gridParse(String text) {
  final out = <GridItem>[];
  var pg = 0;
  for (final w in _tok(text, ';')) {
    if (out.length >= kGridMax) break;
    if (w == '|') {
      if (pg + 1 < kGridPages) pg++;
      continue;
    }
    final f = _tok(w, ':').take(3).toList();
    if (f.length < 2) continue;
    final t = GwType.values.where((t) => t.key == f[0]).firstOrNull;
    if (t == null) continue;
    final g = GridItem(t, 0, null, pg);
    final m = RegExp(r'^\s*([+-]?\d+)x([+-]?\d+)').firstMatch(f[1]);
    if (m != null) {
      final sw = int.tryParse(m[1]!) ?? 0, sh = int.tryParse(m[2]!) ?? 0;
      for (var i = 0; i < t.sizes.length; i++) {
        if (t.sizes[i] == (sw, sh)) g.size = i;
      }
    }
    final at = RegExp(r'@\s*([+-]?\d+),\s*([+-]?\d+)').firstMatch(f[1]); // its place, if written
    if (at != null) {
      final pc = int.tryParse(at[1]!) ?? -1, pr = int.tryParse(at[2]!) ?? -1;
      if (pc >= 0 && pc < 32 && pr >= 0 && pr < kGridRows) {
        g
          ..col = pc
          ..row = pr;
      }
    }
    var na = 0, ok = true;
    if (f.length == 3) {
      for (final a in _tok(f[2], ',').take(3)) {
        final v = t.statArgs ? btStatFind(a) : t == GwType.act ? _actByKey(a) : _atoi(a);
        if (v < 0 && t != GwType.trip) ok = false;
        g.arg[na++] = v;
      }
    }
    if ((t == GwType.stat || t == GwType.act) && g.arg[0] < 0) ok = false;
    if (t == GwType.combo && na < 3) ok = false;
    if (t == GwType.trip && g.arg[0] < 0) g.arg[0] = 0;
    if (ok) out.add(g);
  }
  return out;
}

/// The list as text, by page, then place row by row (those with none in
/// their order), a "|" as the page steps; '' when it would not fit the
/// settings' line (the default set rather than a cut one).
String gridText(List<GridItem> list) {
  int key(GridItem g) => g.page * 1024 + (g.row < 0 ? 4 : g.row) * 64 + (g.col < 0 ? 63 : g.col);
  final items = [for (var i = 0; i < list.length; i++) (i, list[i])]
    ..sort((a, b) => key(a.$2) != key(b.$2) ? key(a.$2) - key(b.$2) : a.$1 - b.$1);
  final b = StringBuffer();
  for (var i = 0; i < items.length; i++) {
    final g = items[i].$2;
    final (w, h) = g.wh;
    for (var pg = i > 0 ? items[i - 1].$2.page : 0; pg < g.page; pg++) {
      b.write('${i > 0 || pg > 0 ? ';' : ''}|');
    }
    b.write('${i > 0 || g.page > 0 ? ';' : ''}${g.type.key}:${w}x$h${g.col >= 0 ? '@${g.col},${g.row}' : ''}');
    for (var a = 0; a < 3 && g.arg[a] >= 0; a++) {
      final s = g.type.statArgs
          ? kBtStats[g.arg[a]].key
          : g.type == GwType.act
              ? carKey(kCarActions[g.arg[a]])
              : '${g.arg[a]}';
      b.write('${a > 0 ? ',' : ':'}$s');
    }
  }
  final s = '$b';
  return s.length >= kGridTextMax ? '' : s;
}

/// The sets a fresh grid starts with, by width, every cell of each page
/// filled: the screens' (theirs with a projection button, which the phone
/// leaves out). The phone's 8 columns take [kGridNarrow].
const kGridWide = // 14 columns
    'speed:2x2;power:2x2;battery:2x2;nav:4x1;media:4x1;combo:2x1:outside,cabin,lv_v;trip:2x1:0;clock:1x1;links:1x1;'
    'proj:2x1;tyres:2x2;stat:2x1:range;stat:2x1:pack_left;warn:2x1;act:1x1:Lock / Unlock|Lock;act:1x1:Open|Trunk;'
    'act:1x1:Open|Frunk;act:1x1:Open|Glovebox;act:1x1:Climate Control|Recirculation Toggle;'
    'act:1x1:Climate Control|Defog/Defrost;stat:2x1:cell_tmin;stat:2x1:degradation;act:1x1:Heated Seats|Toggle FL;'
    'act:1x1:Heated Seats|Toggle FR;act:1x1:Climate Control|Steering Wheel Heater;act:1x1:Climate Control|AC Toggle;'
    'act:1x1:Mirrors|Fold mirrors;act:1x1:Charging|Charge Port;stat:2x1:regen_level;|;'
    'battery:4x2;power:4x2;speed:4x2;act:2x2:Autopilot|Follow Distance;trip:4x2:1;nav:4x2;media:4x2;'
    'act:2x2:Seat Massage|Left Seat Massage';
const kGridMid = // 10 columns
    'speed:2x2;power:2x2;battery:2x2;nav:4x1;media:4x1;tyres:2x2;trip:2x2:0;combo:2x2:outside,cabin,lv_v;clock:1x1;'
    'links:1x1;proj:2x1;warn:2x1;act:1x1:Lock / Unlock|Lock;act:1x1:Open|Trunk;|;'
    'battery:4x2;power:4x2;stat:2x1:range;stat:2x1:pack_left;act:2x2:Autopilot|Follow Distance;act:1x1:Open|Frunk;'
    'act:1x1:Open|Glovebox;act:1x1:Heated Seats|Toggle FL;act:1x1:Heated Seats|Toggle FR;'
    'act:1x1:Climate Control|Steering Wheel Heater;act:1x1:Climate Control|Defog/Defrost;'
    'act:1x1:Climate Control|Recirculation Toggle;act:1x1:Climate Control|AC Toggle;act:1x1:Mirrors|Fold mirrors;'
    'act:1x1:Charging|Charge Port;act:1x1:Accessibility|Hazard Lights;act:1x1:Seat Cooling|Toggle FL;'
    'act:1x1:Seat Cooling|Toggle FR;act:1x1:Climate Control|Fan speed +;act:1x1:Climate Control|Fan speed -;'
    'act:1x1:Climate Control|Vent Windows';
const kGridNarrow = // 8 columns (the phone's)
    'speed:2x2;power:2x2;battery:2x2;clock:1x1;links:1x1;combo:2x1:outside,cabin,lv_v;nav:4x1;media:4x1;trip:2x1:0;'
    'warn:2x1;act:1x1:Lock / Unlock|Lock;act:1x1:Open|Trunk;act:1x1:Open|Frunk;act:1x1:Open|Glovebox;|;'
    'tyres:2x2;battery:4x2;stat:2x1:range;stat:2x1:pack_left;act:2x2:Autopilot|Follow Distance;'
    'act:1x1:Heated Seats|Toggle FL;act:1x1:Heated Seats|Toggle FR;act:1x1:Climate Control|Steering Wheel Heater;'
    'act:1x1:Climate Control|Defog/Defrost;act:1x1:Climate Control|Recirculation Toggle;'
    'act:1x1:Climate Control|AC Toggle;act:1x1:Mirrors|Fold mirrors;act:1x1:Charging|Charge Port;'
    'act:1x1:Accessibility|Hazard Lights;act:1x1:Seat Cooling|Toggle FL;act:1x1:Seat Cooling|Toggle FR;'
    'act:1x1:Climate Control|Vent Windows';

/// The default set for a grid [cols] wide.
List<GridItem> gridDefault(int cols) => gridParse(cols >= 14 ? kGridWide : cols >= 10 ? kGridMid : kGridNarrow);

/// The saved text's widgets, or the default set (none saved, none read).
List<GridItem> gridLoad(String text, int cols) {
  final l = text.isEmpty ? <GridItem>[] : gridParse(text);
  return l.isEmpty ? gridDefault(cols) : l;
}

/// The grid's geometry in a [width] x [height] area: exactly 4 rows, as many
/// about square columns as the width takes (4 at least); [editing], the rows
/// shorter for the toolbar's strip under them, the columns as they are.
class GridGeom {
  GridGeom(this.width, this.height, {this.editing = false}) {
    final ch0 = (height - m - mb - 3 * gap) / 4, wid = width - 2 * m;
    cols = max(4, ((wid + gap) / (ch0 + gap)).floor());
    cw = (wid - (cols - 1) * gap) / cols;
    bar = max(ch0 * 0.4, min(53.0, ch0 * 0.5));
    ch = editing ? ch0 - (bar + m) / 4 : ch0;
  }

  final double width, height;
  final bool editing;
  // The margin round the grid, between cells; at the foot a little more on
  // the phone, so the page dots sit clear of the cards and the screen's edge.
  static const m = 8.0, gap = 6.0, mb = 12.0;
  late final int cols;
  late final double cw, ch, bar; // a cell's width and height; the edit toolbar's height

  double get x0 => m;
  double get y0 => m;
  double get yb => mb; // the foot's margin
}

/// Where a widget went: its page (-1: past the last), column, row and size
/// in cells (a widget wider than the grid cut to it).
typedef GridPlace = ({int page, int col, int row, int w, int h});

/// Packs the list, each widget at its own place (its page, col, row; the
/// empty pages closed up): nothing moves into a place another left (a
/// removal, a smaller size). The one an edit just placed or resized first
/// ([fix], kept inside the grid); then each whose place is still free; the
/// rest (no place yet, or pushed by it), in their order, at the first free
/// place from their own on, row by row, then on later pages (8 at most); none,
/// off the grid. Each item's page and place become where it landed. A widget
/// wider than the grid is cut to it.
(List<GridPlace>, int) gridPack(List<GridItem> items, int cols, {int fix = -1}) {
  final used = List.generate(kGridPages, (_) => List.generate(kGridRows, (_) => List.filled(cols, false)));
  int own(GridItem g) => g.page.clamp(0, kGridPages - 1);
  final has = List.filled(kGridPages, false), comp = List.filled(kGridPages, 0);
  for (final g in items) {
    has[own(g)] = true;
  }
  for (var p = 0, n = 0; p < kGridPages; p++) {
    comp[p] = n;
    if (has[p]) n++;
  }
  bool free(int pg, int c, int r, int w, int h) {
    for (var y = r; y < r + h; y++) {
      for (var x = c; x < c + w; x++) {
        if (used[pg][y][x]) return false;
      }
    }
    return true;
  }

  final out = List<GridPlace?>.filled(items.length, null);
  var pages = 1;
  for (var pass = 0; pass < 3; pass++) {
    for (var i = 0; i < items.length; i++) {
      if (out[i] != null || (pass == 0 && i != fix) || (pass == 1 && i == fix)) continue;
      final g = items[i];
      final (zw, h) = g.wh;
      final w = min(zw, cols);
      var pg = comp[own(g)], c = g.col, r = g.row;
      int? atC, atR;
      if (pass < 2) { // at its own place
        if (c < 0 || r < 0) continue;
        if (pass == 0) { // (the edited one: kept inside)
          if (c + w > cols) c = cols - w;
          if (r + h > kGridRows) r = kGridRows - h;
        }
        if (c + w > cols || r + h > kGridRows || !free(pg, c, r, w, h)) continue;
        (atC, atR) = (c, r);
      } else { // the first free place from its own on, then the later pages
        int from = c >= 0 && r >= 0 ? r * cols + min(c, cols - 1) : 0;
        for (; pg < kGridPages && atC == null; pg++, from = 0) {
          for (var k = from; k < kGridRows * cols && atC == null; k++) {
            final int y = k ~/ cols, x = k % cols;
            if (x + w <= cols && y + h <= kGridRows && free(pg, x, y, w, h)) (atC, atR) = (x, y);
          }
        }
        if (atC == null) {
          out[i] = (page: -1, col: 0, row: 0, w: w, h: h);
          continue;
        }
        pg--; // (the loop's step past the page it fitted on)
      }
      out[i] = (page: pg, col: atC, row: atR!, w: w, h: h);
      pages = max(pages, pg + 1);
      for (var y = atR; y < atR + h; y++) {
        for (var x = atC; x < atC + w; x++) {
          used[pg][y][x] = true;
        }
      }
    }
  }
  final places = [for (final p in out) p!];
  for (var i = 0; i < items.length; i++) { // (where each is now: its place from here on)
    if (places[i].page >= 0) {
      items[i]
        ..page = places[i].page
        ..col = places[i].col
        ..row = places[i].row;
    }
  }
  return (places, pages);
}

/// The layout still fits: its text the settings' line, every widget a page.
bool gridRoom(List<GridItem> items, int cols, {int fix = -1}) =>
    gridPack(items, cols, fix: fix).$1.every((p) => p.page >= 0) && (items.isEmpty || gridText(items).isNotEmpty);

/// Always asked for while the grid shows: the gear (a door opens in P only),
/// the glows over the grid (indicators, brake, blind spots) and the trips,
/// counted whatever shows (speed, power; the charge, for since-charge).
const kGridAlwaysFields = [66, 63, 64, 65, 106, 107, 61, 28, 29, 35, 36, 37, 111];

/// What the grid asks the Commander for: [kGridAlwaysFields] and the fields
/// of the widgets on the [page] shown. Sorted.
List<int> gridFields(List<GridItem> items, List<GridPlace> places, int page) {
  final has = {...kGridAlwaysFields};
  for (var i = 0; i < items.length; i++) {
    final g = items[i];
    if (places[i].page != page) continue;
    final big = places[i].w >= 4;
    switch (g.type) {
      case GwType.stat:
        has.addAll(kBtStats[g.arg[0]].fields);
      case GwType.combo:
        for (var k = 0; k < 3; k++) {
          has.addAll(kBtStats[g.arg[k]].fields);
        }
      case GwType.nav:
        has.addAll(const [6, 7, 8, 9, 10]);
      case GwType.media:
        has.addAll(const [11, 12, 13, 14, 15, 17, 18, 19, 20, 21]);
      case GwType.speed:
        has.add(61);
        if (big) has.addAll(const [110, 62, 105]);
      case GwType.power:
        has.addAll(const [28, 29]);
        if (big) has.addAll(const [51, 53, 33, 32]);
      case GwType.battery:
        has.addAll(const [35, 36, 37, 111, 112]);
        if (big) has.addAll(const [42, 43, 44, 49]);
      case GwType.tyres:
        has.addAll(const [132, 133, 134, 135]);
      case GwType.act: // its state's fields
        final r = actRuleOf(kCarActions[g.arg[0]]);
        if (r?.how == ActHow.massageL) {
          has.add(130);
        } else if (r?.how == ActHow.massageR) {
          has.add(131);
        } else if (r != null) {
          has.addAll(kBtStats[btStatFind(r.stat)].fields);
        }
      case GwType.warn:
        has.addAll(const [113, 114, 115, 116, 117, 118, 106, 107, 132, 133, 134, 135]);
      default:
        break;
    }
  }
  return has.toList()..sort();
}

// ---- a button's state, as the car reports it over Bluetooth: lit while it is
// on (a door open, the heater on, the gear it sets); a button with choices
// lights the one the car is at. The functions with no state the Commander
// carries stay plain.

enum ActHow { on, off, eq, pair, opt, massageL, massageR } // pair: v or v + 1

typedef ActRule = ({String group, String name, String stat, ActHow how, int v});

const kActRules = <ActRule>[
  (group: 'Open', name: 'Trunk', stat: 'trunk', how: ActHow.on, v: 0),
  (group: 'Open', name: 'Frunk', stat: 'frunk', how: ActHow.on, v: 0),
  (group: 'Open', name: 'Front Left Door', stat: 'door_fl', how: ActHow.on, v: 0),
  (group: 'Open', name: 'Front Right Door', stat: 'door_fr', how: ActHow.on, v: 0),
  (group: 'Open', name: 'Rear Left Door', stat: 'door_rl', how: ActHow.on, v: 0),
  (group: 'Open', name: 'Rear Right Door', stat: 'door_rr', how: ActHow.on, v: 0),
  (group: 'Autopilot', name: 'Cruise Control', stat: 'autopilot', how: ActHow.eq, v: 1),
  (group: 'Autopilot', name: 'Autopilot', stat: 'autopilot', how: ActHow.pair, v: 2),
  (group: 'Autopilot', name: 'Autopilot ON', stat: 'autopilot', how: ActHow.pair, v: 2),
  (group: 'Autopilot', name: 'Follow Distance', stat: 'follow', how: ActHow.opt, v: 0),
  (group: 'Heated Seats', name: 'Toggle FL', stat: 'seat_fl', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'On/Off FL', stat: 'seat_fl', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'Toggle FR', stat: 'seat_fr', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'On/Off FR', stat: 'seat_fr', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'Toggle RL', stat: 'seat_rl', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'On/Off RL', stat: 'seat_rl', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'Toggle RR', stat: 'seat_rr', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'On/Off RR', stat: 'seat_rr', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'Toggle RC', stat: 'seat_rc', how: ActHow.on, v: 0),
  (group: 'Heated Seats', name: 'On/Off RC', stat: 'seat_rc', how: ActHow.on, v: 0),
  (group: 'Seat Cooling', name: 'Toggle FL', stat: 'cool_fl', how: ActHow.on, v: 0),
  (group: 'Seat Cooling', name: 'On/Off FL', stat: 'cool_fl', how: ActHow.on, v: 0),
  (group: 'Seat Cooling', name: 'Toggle FR', stat: 'cool_fr', how: ActHow.on, v: 0),
  (group: 'Seat Cooling', name: 'On/Off FR', stat: 'cool_fr', how: ActHow.on, v: 0),
  (group: 'Seat Massage', name: 'Left Seat Massage', stat: '', how: ActHow.massageL, v: 0),
  (group: 'Seat Massage', name: 'Right Seat Massage', stat: '', how: ActHow.massageR, v: 0),
  (group: 'Climate Control', name: 'Steering Wheel Heater', stat: 'wheel_heat', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Defog/Defrost', stat: 'defog', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Recirculation Toggle', stat: 'recirc', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Recirculation On', stat: 'recirc', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Recirculation Fresh', stat: 'recirc', how: ActHow.off, v: 0),
  (group: 'Climate Control', name: 'AC Toggle', stat: 'ac', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'AC On', stat: 'ac', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Bioweapon Defence', stat: 'bioweapon', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Climate System ON/OFF', stat: 'hvac', how: ActHow.on, v: 0),
  (group: 'Climate Control', name: 'Vent Windows', stat: 'vent_windows', how: ActHow.on, v: 0),
  (group: 'Headlights', name: 'High Beam', stat: 'high_beam', how: ActHow.on, v: 0),
  (group: 'Headlights', name: 'Low Beam', stat: 'low_beam', how: ActHow.on, v: 0),
  (group: 'Headlights', name: 'Fog Lights (beta)', stat: 'fog_f', how: ActHow.on, v: 0),
  (group: 'Headlights', name: 'Fog Lights Rear (beta)', stat: 'fog_r', how: ActHow.on, v: 0),
  (group: 'Headlights', name: 'Fog Lights all (beta)', stat: 'fog_f', how: ActHow.on, v: 0),
  (group: 'Gear Shift', name: 'Set to P', stat: 'gear', how: ActHow.eq, v: 0x50),
  (group: 'Gear Shift', name: 'Set to R', stat: 'gear', how: ActHow.eq, v: 0x52),
  (group: 'Gear Shift', name: 'Set to N', stat: 'gear', how: ActHow.eq, v: 0x4E),
  (group: 'Gear Shift', name: 'Set to D', stat: 'gear', how: ActHow.eq, v: 0x44),
  (group: 'Lock / Unlock', name: 'Toggle', stat: 'locked', how: ActHow.on, v: 0),
  (group: 'Lock / Unlock', name: 'Lock', stat: 'locked', how: ActHow.on, v: 0),
];

ActRule? actRuleOf(CarAction a) => kActRules.where((r) => r.group == a.group && r.name == a.name).firstOrNull;

/// One of more states (shown as its word), not on / off (shown as a dash).
bool actMulti(ActRule? r) => r != null && (r.how == ActHow.opt || r.how == ActHow.massageL || r.how == ActHow.massageR);

/// The choice the car is at, -1 none known.
int actAt(CarAction a, List<double> gs, {required bool live, (int, int) massage = (0, 0)}) {
  for (var j = 0; j < a.options.length; j++) {
    if (actLit(a, j, gs, live: live, massage: massage)) return j;
  }
  return -1;
}

/// Whether [a]'s option [j] (-1: the button as a whole; one with choices
/// shown as its name is lit only for a massage running) is lit as the car
/// reports it now: no data, not lit. [massage]: the seats' modes now (0 none).
bool actLit(CarAction a, int j, List<double> gs, {required bool live, (int, int) massage = (0, 0)}) {
  final r = actRuleOf(a);
  if (r == null || !live) return false;
  if (j < 0 && a.options.length == 1) j = 0;
  final opt = j >= 0 ? a.options[j].$2 : -1;
  bool mode(int m) => m >= 2 && m <= 4;
  switch (r.how) {
    case ActHow.massageL:
      return j < 0 ? mode(massage.$1) : massage.$1 == opt;
    case ActHow.massageR:
      return j < 0 ? mode(massage.$2) : massage.$2 == opt;
    default:
  }
  if (j < 0) return false;
  final v = gs[btStatFind(r.stat)];
  if (v.isNaN) return false;
  return switch (r.how) {
    ActHow.on => v != 0,
    ActHow.off => v == 0,
    ActHow.eq => v.round() == r.v,
    ActHow.pair => v.round() == r.v || v.round() == r.v + 1, // (as the stat: steering is 2, 3)
    ActHow.opt => v.round() == opt,
    _ => false,
  };
}

// ---- the warnings

/// A tyre under it (bar) is low: its figure amber, a warning.
const kTyreLow = 2.4;

/// What needs attention, over Bluetooth: a low tyre first (critical, red),
/// then a door, the trunk or frunk open, a car in a blind spot (amber).
/// Returns the words and how many of the first are critical.
(List<String>, int) gridWarnings(List<double> gs) {
  const tyre = ['Front left tyre low', 'Front right tyre low', 'Rear left tyre low', 'Rear right tyre low'];
  final open = [
    (bsDoorFl, "Driver's door open"), (bsDoorFl + 1, "Passenger's door open"), (bsDoorFl + 2, 'Rear left door open'),
    (bsDoorFl + 3, 'Rear right door open'), (bsTrunk, 'Trunk open'), (bsFrunk, 'Frunk open'),
    (bsBlindL, 'Car in the left blind spot'), (bsBlindR, 'Car in the right blind spot'),
  ];
  final w = <String>[];
  for (var k = 0; k < 4; k++) {
    final v = gs[bsTyreFl + k];
    if (!v.isNaN && v < kTyreLow) w.add(tyre[k]);
  }
  final crit = w.length;
  for (final (st, word) in open) {
    if (gs[st] == 1) w.add(word);
  }
  return (w, crit);
}

// ---- the trips: distance and energy over time, from speed and the pack's
// power, per period: today (from midnight), since the last charge (the charge
// level rising), trip A and trip B (reset from the widget's menu).

const kTripNames = ['TODAY', 'SINCE CHARGE', 'TRIP A', 'TRIP B'];
const tripToday = 0, tripCharge = 1, tripA = 2, tripB = 3;

class Trip {
  double dist = 0, kwh = 0, secs = 0, moving = 0; // dist in km; kwh drawn
}

class Trips {
  final trips = List.generate(4, (_) => Trip());
  int day = -1; // the day of the year counted in
  double socLow = double.nan; // the lowest charge seen since the last charge
  DateTime? _at, _savedAt;
  bool dirty = false;

  /// Kept across restarts (settings `trip`): "day;dist,kwh,secs,moving;..."
  /// four periods, then the lowest charge.
  void load(String s) {
    final p = s.split(';');
    final d = s.isEmpty ? null : int.tryParse(p[0].trim());
    if (d == null) {
      day = -1;
      return;
    }
    day = d;
    for (var k = 0; k < 4; k++) {
      final t = trips[k], v = k + 1 < p.length ? [for (final x in p[k + 1].split(',')) double.tryParse(x)] : null;
      final ok = v != null && v.length >= 4 && !v.take(4).contains(null);
      t
        ..dist = ok ? v[0]! : 0
        ..kwh = ok ? v[1]! : 0
        ..secs = ok ? v[2]! : 0
        ..moving = ok ? v[3]! : 0;
    }
    final low = p.length > 5 ? double.tryParse(p[5]) : null;
    socLow = low == null || low < 0 ? double.nan : low;
  }

  String text() => [
        '$day',
        for (final t in trips)
          '${t.dist.toStringAsFixed(2)},${t.kwh.toStringAsFixed(3)},${t.secs.toStringAsFixed(0)},${t.moving.toStringAsFixed(0)}',
        (socLow.isNaN ? -1.0 : socLow).toStringAsFixed(0),
      ].join(';');

  void reset(int k) {
    trips[k] = Trip();
    dirty = true;
    _savedAt = null; // kept at once
  }

  static int _yday(DateTime t) => DateTime.utc(t.year, t.month, t.day).difference(DateTime.utc(t.year)).inDays;

  /// Counts the time since the last tick ([soc] %, [speed] in the display
  /// unit, [kw] the pack's, NaN unknown). Returns true when it is time to
  /// keep it: every 5 minutes while it counts, at once after a reset.
  bool tick(DateTime now, {required double soc, required double speed, required double kw, required bool live,
      required bool kph}) {
    final dt = _at == null ? 0.0 : now.difference(_at!).inMilliseconds / 1000;
    _at = now;
    final yd = _yday(now);
    if (yd != day) { // a new day
      if (day >= 0) trips[tripToday] = Trip();
      day = yd;
      dirty = true;
    }
    // charged: 2 points above the lowest seen since, parked (not regen downhill)
    if (!soc.isNaN && (speed.isNaN || speed < 1)) {
      if (socLow.isNaN || soc < socLow) socLow = soc;
      if (soc >= socLow + 2) {
        trips[tripCharge] = Trip();
        socLow = soc;
        dirty = true;
      }
    }
    final save = dirty && (_savedAt == null || now.difference(_savedAt!) > const Duration(minutes: 5));
    if (save) {
      dirty = false;
      _savedAt = now;
    }
    if (!live || dt <= 0 || dt > 5) return save; // (a gap: not counted)
    final kmh = kph ? speed : speed * 1.609344;
    for (final t in trips) {
      if (!speed.isNaN && speed > 0.5) {
        t.dist += kmh * dt / 3600;
        t.moving += dt;
      }
      if (!kw.isNaN) t.kwh += kw * dt / 3600;
      t.secs += dt;
    }
    dirty = true;
    return save;
  }
}
