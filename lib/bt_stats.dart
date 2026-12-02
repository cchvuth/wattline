import 'dart:convert';

import 'panda.dart';

/// Every figure the Commander's Bluetooth carries on its own, one row each,
/// for the Bluetooth grid's widgets (lib/grid.dart). The screens' catalogue
/// (wattline-embedded app/core/bt_stats.c) row for row: the keys are saved in
/// a layout, so a layout reads the same on the phone and on the screens.
/// Fields per the public protocol notes (github.com/niklaswa/S3XYCommander,
/// MIT); scales as Panda.fromBt's where it decodes the same field.

/// The unit a value is in, and so how it shows: speeds and distances in the
/// display unit, temperatures in °C and pressures in bar (shown as °F and
/// psi when picked).
enum BtUnit { none, pct, kw, kwh, v, a, mv, c, speed, dist, min, bar, level, onOff, open, word, sec, units }

/// The groups, in the add list's order.
const kBtGroups = ['Battery', 'Energy', 'Drive', 'Climate', 'Driver assist', 'Body', 'Tyres and brakes', 'Route',
    'Media', 'Car'];
const bgBattery = 0, bgEnergy = 1, bgDrive = 2, bgClimate = 3, bgAssist = 4, bgBody = 5, bgWheels = 6, bgRoute = 7,
    bgMedia = 8, bgCar = 9;

class BtStat {
  const BtStat(this.key, this.name, this.label, this.group, this.unit, this.dec, this.lo, this.hi, this.fields);

  /// Saved in the grid's layout: never renamed.
  final String key;

  /// The add list's and a 2x1's label; a 1x1's (short).
  final String name, label;
  final int group, dec; // dec: decimals shown
  final BtUnit unit;

  /// A bar's and a gauge's range, in the value's unit (°C, bar, the display unit).
  final double lo, hi;

  /// The Commander fields it is made from: what the grid subscribes to for it.
  final List<int> fields;

  /// A figure on a scale (a bar, a gauge), not a word or a state.
  bool get numeric => lo < hi && unit != BtUnit.onOff && unit != BtUnit.open;

  /// On / off or open / shut.
  bool get binary => unit == BtUnit.onOff || unit == BtUnit.open;

  /// A gauge's or a bar's range: the stat's; on / off and open / shut 0..1
  /// (full when on or open); none for a word.
  (double, double)? get range => binary ? (0, 1) : numeric ? (lo, hi) : null;

  /// Power or current: a flow from 0, regen green.
  bool get flow => unit == BtUnit.kw || unit == BtUnit.a;
}

const kBtStats = <BtStat>[
  // battery
  BtStat('soc', 'Battery level', 'BATTERY', bgBattery, BtUnit.pct, 0, 0, 100, [35, 36, 37, 111]),
  BtStat('range', 'Range', 'RANGE', bgBattery, BtUnit.dist, 0, 0, 600, [112]),
  BtStat('pack_new', 'Capacity when new', 'NEW', bgBattery, BtUnit.kwh, 1, 0, 110, [34]),
  BtStat('pack_now', 'Usable capacity', 'USABLE', bgBattery, BtUnit.kwh, 1, 0, 110, [35]),
  BtStat('pack_left', 'Energy left', 'LEFT', bgBattery, BtUnit.kwh, 1, 0, 110, [36]),
  BtStat('buffer', 'Energy buffer', 'BUFFER', bgBattery, BtUnit.kwh, 1, 0, 6, [37]),
  BtStat('ideal_left', 'Ideal energy left', 'IDEAL', bgBattery, BtUnit.kwh, 1, 0, 110, [31]),
  BtStat('degradation', 'Degradation', 'DEGRAD.', bgBattery, BtUnit.pct, 1, 0, 30, [34, 35]),
  BtStat('cell_max', 'Highest cell', 'CELL MAX', bgBattery, BtUnit.v, 3, 3.0, 4.2, [43]),
  BtStat('cell_min', 'Lowest cell', 'CELL MIN', bgBattery, BtUnit.v, 3, 3.0, 4.2, [44]),
  BtStat('cell_avg', 'Average cell', 'CELL AVG', bgBattery, BtUnit.v, 3, 3.0, 4.2, [43, 44]),
  BtStat('imbalance', 'Cell imbalance', 'IMBALANCE', bgBattery, BtUnit.mv, 0, 0, 50, [43, 44]),
  BtStat('cell_tmax', 'Warmest cells', 'CELLS MAX', bgBattery, BtUnit.c, 1, -10, 50, [41]),
  BtStat('cell_tmin', 'Coldest cells', 'CELLS MIN', bgBattery, BtUnit.c, 1, -10, 50, [42]),
  BtStat('heating', 'Battery heating', 'HEATING', bgBattery, BtUnit.onOff, 0, 0, 1, [49]),
  BtStat('inlet_pt', 'Powertrain inlet', 'PT INLET', bgBattery, BtUnit.c, 1, -10, 60, [38]),
  BtStat('inlet_batt', 'Battery inlet', 'BAT INLET', bgBattery, BtUnit.c, 1, -10, 60, [39]),
  BtStat('inlet_target', 'Battery inlet target', 'INLET TGT', bgBattery, BtUnit.c, 1, -10, 60, [40]),
  // energy
  BtStat('power', 'Battery power', 'POWER', bgEnergy, BtUnit.kw, 0, -100, 300, [28, 29]),
  BtStat('pack_v', 'Battery voltage', 'PACK V', bgEnergy, BtUnit.v, 1, 250, 420, [28]),
  BtStat('pack_a', 'Battery current', 'PACK A', bgEnergy, BtUnit.a, 0, -300, 900, [29]),
  BtStat('max_discharge', 'Most power now', 'MAX OUT', bgEnergy, BtUnit.kw, 0, 0, 400, [33]),
  BtStat('max_regen', 'Most regen now', 'MAX REGEN', bgEnergy, BtUnit.kw, 0, 0, 120, [32]),
  BtStat('lv_v', '12 V voltage', '12 V', bgEnergy, BtUnit.v, 1, 11, 16, [77]),
  BtStat('lv_a', '12 V current', '12 V A', bgEnergy, BtUnit.a, 1, 0, 60, [78]),
  BtStat('hv_v', 'High-voltage bus', 'HV BUS', bgEnergy, BtUnit.v, 1, 250, 420, [79]),
  BtStat('ac_total', 'Charged on AC, total', 'AC TOTAL', bgEnergy, BtUnit.kwh, 0, 0, 100000, [45]),
  BtStat('dc_total', 'Charged on DC, total', 'DC TOTAL', bgEnergy, BtUnit.kwh, 0, 0, 100000, [46]),
  BtStat('regen_total', 'Regenerated, total', 'REGEN TOT', bgEnergy, BtUnit.kwh, 0, 0, 100000, [47]),
  BtStat('used_total', 'Used, total', 'USED TOT', bgEnergy, BtUnit.kwh, 0, 0, 100000, [48]),
  // drive
  BtStat('speed', 'Speed', 'SPEED', bgDrive, BtUnit.speed, 0, 0, 200, [61]),
  BtStat('front_kw', 'Front motor', 'FRONT', bgDrive, BtUnit.kw, 0, -100, 200, [51]),
  BtStat('rear_kw', 'Rear motor', 'REAR', bgDrive, BtUnit.kw, 0, -100, 300, [53]),
  BtStat('pedal', 'Accelerator', 'PEDAL', bgDrive, BtUnit.pct, 0, 0, 100, [62]),
  BtStat('regen_level', 'Regen level', 'REGEN', bgDrive, BtUnit.pct, 0, 0, 100, [67]),
  BtStat('stator_f', 'Front motor temperature', 'FRONT TEMP', bgDrive, BtUnit.c, 0, 0, 150, [58]),
  BtStat('stator_r', 'Rear motor temperature', 'REAR TEMP', bgDrive, BtUnit.c, 0, 0, 150, [59]),
  BtStat('gear', 'Gear', 'GEAR', bgDrive, BtUnit.word, 0, 0, 0, [66]),
  BtStat('brake', 'Brake pedal', 'BRAKE', bgDrive, BtUnit.onOff, 0, 0, 1, [65]),
  // climate
  BtStat('outside', 'Outside', 'OUTSIDE', bgClimate, BtUnit.c, 0, -20, 40, [27]),
  BtStat('cabin', 'Cabin', 'CABIN', bgClimate, BtUnit.c, 1, -10, 50, [159]),
  BtStat('fan', 'Fan speed', 'FAN', bgClimate, BtUnit.level, 0, 0, 11, [88]),
  BtStat('hvac', 'Climate', 'CLIMATE', bgClimate, BtUnit.onOff, 0, 0, 1, [91]),
  BtStat('ac', 'A/C', 'A/C', bgClimate, BtUnit.onOff, 0, 0, 1, [102]),
  BtStat('recirc', 'Recirculation', 'RECIRC', bgClimate, BtUnit.onOff, 0, 0, 1, [101]),
  BtStat('defog', 'Defrost', 'DEFROST', bgClimate, BtUnit.word, 0, 0, 0, [98]),
  BtStat('seat_fl', 'Seat heater, driver', 'SEAT L', bgClimate, BtUnit.level, 0, 0, 3, [93]),
  BtStat('seat_fr', 'Seat heater, passenger', 'SEAT R', bgClimate, BtUnit.level, 0, 0, 3, [94]),
  BtStat('seat_rl', 'Seat heater, rear left', 'REAR L', bgClimate, BtUnit.level, 0, 0, 3, [95]),
  BtStat('seat_rc', 'Seat heater, rear middle', 'REAR MID', bgClimate, BtUnit.level, 0, 0, 3, [96]),
  BtStat('seat_rr', 'Seat heater, rear right', 'REAR R', bgClimate, BtUnit.level, 0, 0, 3, [97]),
  BtStat('cool_fl', 'Seat cooling, driver', 'COOL L', bgClimate, BtUnit.level, 0, 0, 3, [103]),
  BtStat('cool_fr', 'Seat cooling, passenger', 'COOL R', bgClimate, BtUnit.level, 0, 0, 3, [104]),
  BtStat('wheel_heat', 'Wheel heater', 'WHEEL', bgClimate, BtUnit.level, 0, 0, 3, [99]),
  BtStat('vent_windows', 'Windows vented', 'VENTED', bgClimate, BtUnit.onOff, 0, 0, 1, [92]),
  BtStat('rear_vent', 'Rear vents', 'REAR VENT', bgClimate, BtUnit.onOff, 0, 0, 1, [100]),
  BtStat('bioweapon', 'Bioweapon defence', 'BIOWEAPON', bgClimate, BtUnit.onOff, 0, 0, 1, [89]),
  // driver assist
  BtStat('autopilot', 'Autopilot', 'AUTOPILOT', bgAssist, BtUnit.word, 0, 0, 0, [105]),
  BtStat('speed_limit', 'Speed limit', 'LIMIT', bgAssist, BtUnit.speed, 0, 0, 200, [110]),
  BtStat('follow', 'Following distance', 'FOLLOW', bgAssist, BtUnit.level, 0, 1, 7, [109]),
  BtStat('hands_on', 'Hands on wheel', 'HANDS', bgAssist, BtUnit.level, 0, 0, 10, [108]),
  BtStat('blind_l', 'Blind spot, left', 'BLIND L', bgAssist, BtUnit.onOff, 0, 0, 1, [106]),
  BtStat('blind_r', 'Blind spot, right', 'BLIND R', bgAssist, BtUnit.onOff, 0, 0, 1, [107]),
  // body
  BtStat('door_fl', "Driver's door", 'DOOR FL', bgBody, BtUnit.open, 0, 0, 1, [113]),
  BtStat('door_fr', "Passenger's door", 'DOOR FR', bgBody, BtUnit.open, 0, 0, 1, [114]),
  BtStat('door_rl', 'Rear left door', 'DOOR RL', bgBody, BtUnit.open, 0, 0, 1, [115]),
  BtStat('door_rr', 'Rear right door', 'DOOR RR', bgBody, BtUnit.open, 0, 0, 1, [116]),
  BtStat('frunk', 'Frunk', 'FRUNK', bgBody, BtUnit.open, 0, 0, 1, [117]),
  BtStat('trunk', 'Trunk', 'TRUNK', bgBody, BtUnit.open, 0, 0, 1, [118]),
  BtStat('locked', 'Locked', 'LOCKED', bgBody, BtUnit.onOff, 0, 0, 1, [119]),
  BtStat('low_beam', 'Low beam', 'LOW', bgBody, BtUnit.onOff, 0, 0, 1, [81]),
  BtStat('high_beam', 'High beam', 'HIGH', bgBody, BtUnit.onOff, 0, 0, 1, [82]),
  BtStat('drl', 'Daytime lights', 'DRL', bgBody, BtUnit.onOff, 0, 0, 1, [80, 85]),
  BtStat('fog_f', 'Front fog lights', 'FOG F', bgBody, BtUnit.onOff, 0, 0, 1, [83]),
  BtStat('fog_r', 'Rear fog light', 'FOG R', bgBody, BtUnit.onOff, 0, 0, 1, [84]),
  BtStat('park_lights', 'Parking lights', 'PARK', bgBody, BtUnit.onOff, 0, 0, 1, [85]),
  BtStat('wiper', 'Wipers', 'WIPER', bgBody, BtUnit.level, 0, 0, 5, [74]),
  // tyres and brakes
  BtStat('tyre_fl', 'Tyre, front left', 'TYRE FL', bgWheels, BtUnit.bar, 1, 1.5, 3.5, [132]),
  BtStat('tyre_fr', 'Tyre, front right', 'TYRE FR', bgWheels, BtUnit.bar, 1, 1.5, 3.5, [133]),
  BtStat('tyre_rl', 'Tyre, rear left', 'TYRE RL', bgWheels, BtUnit.bar, 1, 1.5, 3.5, [134]),
  BtStat('tyre_rr', 'Tyre, rear right', 'TYRE RR', bgWheels, BtUnit.bar, 1, 1.5, 3.5, [135]),
  BtStat('brake_fl', 'Brake, front left', 'BRAKE FL', bgWheels, BtUnit.c, 0, 0, 400, [125]),
  BtStat('brake_fr', 'Brake, front right', 'BRAKE FR', bgWheels, BtUnit.c, 0, 0, 400, [126]),
  BtStat('brake_rl', 'Brake, rear left', 'BRAKE RL', bgWheels, BtUnit.c, 0, 0, 400, [127]),
  BtStat('brake_rr', 'Brake, rear right', 'BRAKE RR', bgWheels, BtUnit.c, 0, 0, 400, [128]),
  // route
  BtStat('nav_dist', 'Distance to go', 'TO GO', bgRoute, BtUnit.dist, 0, 0, 500, [7]),
  BtStat('nav_min', 'Time to go', 'TIME', bgRoute, BtUnit.min, 0, 0, 300, [8]),
  BtStat('nav_pct', 'Battery at arrival', 'ARRIVAL', bgRoute, BtUnit.pct, 0, 0, 100, [9]),
  BtStat('nav_delay', 'Traffic delay', 'DELAY', bgRoute, BtUnit.min, 0, 0, 60, [10]),
  // media
  BtStat('volume', 'Volume', 'VOLUME', bgMedia, BtUnit.level, 0, 0, 11, [21]),
  BtStat('track_len', 'Track length', 'LENGTH', bgMedia, BtUnit.sec, 0, 0, 600, [19]),
  BtStat('track_at', 'Track position', 'PLAYED', bgMedia, BtUnit.sec, 0, 0, 600, [20]),
  // car
  BtStat('brightness', 'Car screen brightness', 'SCREEN', bgCar, BtUnit.pct, 0, 0, 100, [24]),
];

/// A stat by its key (a saved layout's), -1 none.
int btStatFind(String key) => _byKey[key] ?? -1;
final _byKey = {for (var i = 0; i < kBtStats.length; i++) kBtStats[i].key: i};

// The indices the grid's widgets and the evaluation use by name.
final bsSoc = btStatFind('soc'), bsRange = btStatFind('range'), bsPackLeft = btStatFind('pack_left'),
    bsImbalance = btStatFind('imbalance'), bsCellTmin = btStatFind('cell_tmin'), bsHeating = btStatFind('heating'),
    bsPower = btStatFind('power'), bsMaxDischarge = btStatFind('max_discharge'), bsMaxRegen = btStatFind('max_regen'),
    bsLvV = btStatFind('lv_v'), bsSpeed = btStatFind('speed'), bsFrontKw = btStatFind('front_kw'),
    bsRearKw = btStatFind('rear_kw'), bsPedal = btStatFind('pedal'), bsGear = btStatFind('gear'),
    bsOutside = btStatFind('outside'), bsCabin = btStatFind('cabin'), bsAutopilot = btStatFind('autopilot'),
    bsSpeedLimit = btStatFind('speed_limit'), bsTyreFl = btStatFind('tyre_fl'), bsDoorFl = btStatFind('door_fl'),
    bsFrunk = btStatFind('frunk'), bsTrunk = btStatFind('trunk'), bsBlindL = btStatFind('blind_l'),
    bsBlindR = btStatFind('blind_r'), bsNavDelay = btStatFind('nav_delay'), bsVolume = btStatFind('volume'),
    bsTrackLen = btStatFind('track_len'), bsTrackAt = btStatFind('track_at');

/// A [BtUnit.word] stat's word for its value ('D', 'AUTOPILOT'), '' none.
String btStatWord(int stat, double v) {
  if (v.isNaN) return '';
  return switch (kBtStats[stat].key) {
    'gear' => String.fromCharCode(v.toInt()),
    'autopilot' => v == 1 ? 'TACC' : v == 2 || v == 3 ? 'AUTOPILOT' : 'OFF',
    'defog' => v == 2 ? 'DEFROST' : v == 1 ? 'DEFOG' : 'OFF',
    _ => '',
  };
}

/// The grid's car state for [o]: a [Panda] only the Commander's pushes write,
/// beside the dash's own (which takes the WiFi stream first), as the screens'
/// bridge.c keeps one: no WiFi value in any grid figure. The car and the
/// units are [o]'s; Bluetooth gone, its values go too.
Panda btCar(Panda o) {
  final m = o.btData;
  var c = _btCars[o];
  // Bluetooth gone: a fresh state (its last session's values are not current)
  if (m == null && c?.btData != null) c = null;
  c ??= _btCars[o] = Panda();
  c
    ..car = o.car
    ..kmPick = o.kmPick
    ..carKph = o.carKph
    ..fahrenheitPick = o.fahrenheitPick
    ..psiPick = o.psiPick
    ..kph = o.kph;
  if (m != null) c.fromBt(m);
  return c;
}

final _btCars = Expando<Panda>('btCar');

/// Every stat's value now (NaN: not pushed), as bt_stats_eval.c makes them,
/// from Bluetooth alone ([btCar]): Panda's figures where it decodes the
/// field (bounds checked, units turned), the rest straight from the
/// Commander's fields.
List<double> btStatsEval(Panda o) {
  final c = btCar(o);
  final out = List<double>.filled(kBtStats.length, double.nan);
  final bt = c.btData ?? const <int, Object>{};
  bool has(int f) => bt.containsKey(f);
  int? raw(int f) => switch (bt[f]) { final int v => v, _ => null };
  int? zig(int f) => switch (raw(f)) { final v? => (v >> 1) ^ -(v & 1), _ => null }; // sint32 comes zigzagged
  double u(int f, double scale) => switch (raw(f)) { final v? => v * scale, _ => double.nan };
  double z(int f, double scale) => switch (zig(f)) { final v? => v * scale, _ => double.nan };
  // zigzag; 0.5 °C, -40 (unverified: 131 / 127 / 120 parked read 25.5 / 23.5 / 20)
  double coolant(int f) => switch (zig(f)) { final v? when v > 0 && v < 255 => v * 0.5 - 40, _ => double.nan };
  double on(int f) => switch (raw(f)) { final v? => v != 0 ? 1 : 0, _ => double.nan };
  // two LightStatus nibbles, 1 is ON
  double lamp(int f) => switch (raw(f)) { final v? => v & 15 == 1 || v >> 4 & 15 == 1 ? 1 : 0, _ => double.nan };
  // a float (wire type 5) field as is, a varint taken as is (doubles are skipped: nothing kept to read)
  double real(int f) => switch (bt[f]) { final double v => v, final int v => v.toDouble(), _ => double.nan };
  double d(double? v) => v ?? double.nan;
  double flag(bool b) => b ? 1 : 0;
  void set(String key, double v) => out[_byKey[key]!] = v;

  final mi = c.kph ? 1.609344 : 1.0; // miles to the display unit
  set('soc', d(c.socPct));
  set('range', d(c.range));
  set('pack_new', d(c.packNewKwh));
  set('pack_now', d(c.packKwh));
  set('pack_left', d(c.packLeftKwh));
  set('buffer', d(c.packBufferKwh));
  set('ideal_left', u(31, 0.02));
  if (c.packNewKwh case final n? when n > 0 && c.packKwh != null) {
    set('degradation', ((1 - c.packKwh! / n) * 100).clamp(0, double.infinity).toDouble());
  }
  set('cell_max', d(c.cellVMax));
  set('cell_min', d(c.cellVMin));
  if (c.cellVMax != null && c.cellVMin != null) {
    set('cell_avg', (c.cellVMax! + c.cellVMin!) / 2);
    set('imbalance', (c.cellVMax! - c.cellVMin!) * 1000);
  }
  set('cell_tmax', z(41, 0.5));
  set('cell_tmin', z(42, 0.5));
  if (raw(49) case final x?) set('heating', flag(x == 1)); // as Panda's packHeating
  set('inlet_pt', coolant(38));
  set('inlet_batt', coolant(39));
  set('inlet_target', coolant(40));

  final v = u(28, 0.01), a = z(29, -0.1); // the current's sign flipped: a draw positive
  set('pack_v', v);
  set('pack_a', a);
  if (!v.isNaN && !a.isNaN) set('power', v * a / 1000);
  set('max_discharge', u(33, 0.01));
  set('max_regen', d(c.regenMaxKw));
  set('lv_v', z(77, 0.01)); // the charging group's three are zigzagged
  set('lv_a', z(78, 0.1));
  set('hv_v', z(79, 0.1));
  set('ac_total', u(45, 0.001)); // Wh
  set('dc_total', u(46, 0.001));
  set('regen_total', u(47, 0.001));
  set('used_total', u(48, 0.001));

  if (has(61)) set('speed', c.speed);
  set('front_kw', c.car.rwd ? double.nan : d(c.frontKw));
  set('rear_kw', d(c.rearKw));
  set('pedal', d(c.pedalPct));
  set('regen_level', u(67, 1));
  set('stator_f', c.car.rwd ? double.nan : z(58, 1));
  set('stator_r', z(59, 1));
  if (const {'P', 'R', 'N', 'D'}.contains(c.gear)) set('gear', c.gear.codeUnitAt(0).toDouble());
  if (has(65)) set('brake', flag(c.braking));

  set('outside', d(c.outsideC));
  set('cabin', d(c.cabinC1));
  set('fan', u(88, 1));
  set('hvac', on(91));
  set('ac', on(102));
  set('recirc', switch (raw(101)) {
    final x? => flag(x & 0x7f == 1),
    _ => double.nan,
  });
  if (has(98)) set('defog', c.defog == null ? 0 : c.defog == 'DEFROST' ? 2 : 1);
  for (var i = 0; i < 5; i++) {
    out[_byKey['seat_fl']! + i] = u(93 + i, 1);
  }
  set('cool_fl', u(103, 1));
  set('cool_fr', u(104, 1));
  set('wheel_heat', u(99, 1));
  set('vent_windows', on(92));
  set('rear_vent', on(100));
  set('bioweapon', on(89));

  if (raw(105) case final x?) set('autopilot', x.toDouble());
  set('speed_limit', d(c.speedLimit));
  set('follow', u(109, 1));
  if (c.handsOn case final h? when has(108)) set('hands_on', h.toDouble());
  set('blind_l', has(106) ? flag(c.blindL) : double.nan);
  set('blind_r', has(107) ? flag(c.blindR) : double.nan);

  final door = [c.doorFL, c.doorFR, c.doorRL, c.doorRR, c.frunk, c.trunk];
  for (var i = 0; i < 6; i++) {
    out[bsDoorFl + i] = has(113 + i) ? flag(door[i]) : double.nan;
  }
  set('locked', on(119));
  set('low_beam', lamp(81));
  set('high_beam', lamp(82));
  set('drl', lamp(80));
  set('fog_f', lamp(83));
  set('fog_r', lamp(84));
  set('park_lights', lamp(85));
  set('wiper', u(74, 1));

  final tp = [c.tpFL, c.tpFR, c.tpRL, c.tpRR];
  for (var i = 0; i < 4; i++) {
    out[bsTyreFl + i] = d(tp[i]);
    out[_byKey['brake_fl']! + i] = d(c.brakeTempC[i]);
  }

  set('nav_dist', real(7) * mi); // the route's fields come as floats (the car's API)
  set('nav_min', real(8));
  set('nav_pct', real(9));
  set('nav_delay', real(10));
  set('volume', u(21, 1));
  set('track_len', u(19, 1));
  set('track_at', u(20, 1));
  // uint32, unit unverified: taken as % when it fits. Bluetooth's alone: the
  // phone's WiFi decode has no screen brightness to fall back on (the
  // screens' derive.c does: theirs falls back to it).
  if (raw(24) case final x? when x >= 0 && x <= 100) set('brightness', x.toDouble());
  return out;
}

/// A text field the Commander pushes (the media's, the place), '' none.
String btText(Panda c, int f) => switch (c.btData?[f]) {
      final List<int> b => utf8.decode(b, allowMalformed: true),
      _ => '',
    };
