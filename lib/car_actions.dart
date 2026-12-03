import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'commander.dart';

/// Every S3XY function the Commander can press for a Model 3 or Y, in the S3XY
/// app's groups and order and by its names (its Model S/X-only ones left out).
/// Wire ids are niklaswa's TeslaAction; each option sends its own state with
/// switch type 1, as [S3xyAction]s do. [confirm]: asked first (a gear, the
/// motors, drift, the park brake). [icon]: its picture on a button. The screens' copy (wattline-embedded
/// app/build/car_actions_gen.h) is generated from this file: keep each entry
/// on its own line, in this shape.
class CarAction {
  const CarAction(this.group, this.name, this.id, this.options, {this.confirm = false, required this.icon});

  final String group, name;

  /// Its icon, its own (no two actions share one): a key of glyphs.dart's
  /// kActionSvgs ("svg_..." and the redrawn symbols, lib/action_svgs.dart) or
  /// [kActionIcons], or "key+badge" where the symbol is shared (the badge
  /// tells them apart: glyphs.dart [ActionIcon]); the screens' `ic_a_<name>`.
  final String icon;
  final int id;

  /// (label, state): one with no label is pressed at once; more offer a
  /// choice.
  final List<(String?, int)> options;
  final bool confirm;

  /// Its press for [option]'s state.
  CarPress press(int option) {
    final (label, state) = options[option];
    return CarPress(id, state, '$group: $name${label == null ? '' : ': $label'}');
  }
}

/// A [CarAction] option as a press.
class CarPress with Press {
  const CarPress(this.id, this.state, this.label);

  @override
  final int id, state;
  @override
  final String label;
}

/// The dash's twelve buttons (_Actions: each side's six, the left first): ''
/// its own, else the car panel action put in its place ([carKey]), kept in
/// the settings.
final homeSlots = ValueNotifier<List<String>>(List.filled(12, ''));

/// The dash's own buttons, as the slot picker names them.
const kHomeButtons = ['Trunk', 'Mirror tilt', 'Front left door', 'Rear left door', 'Charge port',
    'Left Seat Massage', 'Frunk', 'Recirculation', 'Front right door', 'Rear right door',
    'Interior lights', 'Right Seat Massage'];

/// Each seat's massage reading set aside when the car ended it (a door
/// opened, P): -2 none. A press of that seat's massage clears it.
final massageStale = <int?>[-2, -2];

// ponytail: module state, one dash per app.
var _massageInP = false, _massageDoor = false;

/// The car ends a massage when a door opens or it shifts into P: each such
/// edge sets the seats' readings aside ([massageStale]), so a 0 the
/// Commander might leave out of its push leaves nothing lit.
void massageEdges(bool p, bool door, int? left, int? right) {
  if ((p && !_massageInP) || (door && !_massageDoor)) massageStale.setAll(0, [left, right]);
  _massageInP = p;
  _massageDoor = door;
}

/// Seat [k]'s reading [v] as it counts: a new reading counts again; none
/// (the link dropped) is not one; one set aside is null.
int? massageNow(int k, int? v) {
  if (v != null && massageStale[k] != v) massageStale[k] = -2;
  return massageStale[k] == v ? null : v;
}

String carKey(CarAction a) => '${a.group}|${a.name}';

/// The action [key] names, or null ('' or one no longer in the list).
CarAction? carActionAt(String key) =>
    key.isEmpty ? null : kCarActions.where((a) => carKey(a) == key).firstOrNull;

Future<void> loadHomeSlots() async {
  final l = (await SharedPreferences.getInstance()).getStringList('homeSlots');
  if (l != null && l.length == 12) homeSlots.value = l;
}

/// Slot [i] to [key] ('' its own button again), or all of them back with
/// [i] null.
Future<void> setHomeSlot(int? i, String key) async {
  final l = List.of(i == null ? List.filled(12, '') : homeSlots.value);
  if (i != null) l[i] = key;
  homeSlots.value = l;
  await (await SharedPreferences.getInstance()).setStringList('homeSlots', l);
}

const kCarActions = <CarAction>[
  CarAction('Open', 'Trunk', 3, [(null, 0)], icon: 'trunk'),
  CarAction('Open', 'Frunk', 2, [(null, 0)], icon: 'frunk'),
  CarAction('Open', 'Front Left Door', 40, [(null, 1)], icon: 'door_fl'),
  CarAction('Open', 'Front Right Door', 40, [(null, 2)], icon: 'door_fr'),
  CarAction('Open', 'Rear Left Door', 40, [(null, 3)], icon: 'door_rl'),
  CarAction('Open', 'Rear Right Door', 40, [(null, 4)], icon: 'door_rr'),
  CarAction('Open', 'Glovebox', 1, [(null, 0)], icon: 'svg_open_glovebox'),
  CarAction('Acceleration', 'Toggle', 4, [(null, 0)], icon: 'svg_accel_toggle'),
  CarAction('Acceleration', 'Chill', 4, [(null, 1)], icon: 'svg_accel_chill'),
  CarAction('Acceleration', 'Standard', 4, [(null, 2)], icon: 'svg_accel_standard'),
  CarAction('Acceleration', 'Plaid', 4, [(null, 3)], icon: 'svg_accel_plaid'),
  CarAction('Acceleration', 'Toggle Plaid', 4, [(null, 4)], icon: 'svg_accel_toggle_plaid'),
  CarAction('Regen Braking', 'Toggle 0%', 5, [(null, 1)], icon: 'regen+vt:0'),
  CarAction('Regen Braking', 'Toggle 25%', 5, [(null, 2)], icon: 'regen+vt:1'),
  CarAction('Regen Braking', 'Toggle 50% (low)', 5, [(null, 3)], icon: 'regen+vt:2'),
  CarAction('Regen Braking', 'Toggle 75%', 5, [(null, 4)], icon: 'regen+vt:3'),
  CarAction('Regen Braking', 'Toggle 100% (standard)', 5, [(null, 5)], icon: 'regen+vt:4'),
  CarAction('Regen Braking', 'UP (+25%)', 5, [(null, 6)], icon: 'regen+s:+'),
  CarAction('Regen Braking', 'DOWN (-25%)', 5, [(null, 7)], icon: 'regen+s:-'),
  CarAction('Regen Braking', 'LOOP UP (+25%)', 5, [(null, 9)], icon: 'regen+l:+'),
  CarAction('Regen Braking', 'LOOP DOWN (-25%)', 5, [(null, 8)], icon: 'regen+l:-'),
  CarAction('Regen Braking', 'Set to 0%', 5, [(null, 10)], icon: 'regen+v:0'),
  CarAction('Regen Braking', 'Set to 25%', 5, [(null, 11)], icon: 'regen+v:1'),
  CarAction('Regen Braking', 'Set to 50% (low)', 5, [(null, 12)], icon: 'regen+v:2'),
  CarAction('Regen Braking', 'Set to 75%', 5, [(null, 13)], icon: 'regen+v:3'),
  CarAction('Regen Braking', 'Set to 100% (standard)', 5, [(null, 14)], icon: 'regen+v:4'),
  CarAction('Autopilot', 'Cruising Speed -1', 56, [(null, 2)], icon: 'svg_ap_cruising_speed_down_1'),
  CarAction('Autopilot', 'Cruising Speed +1', 56, [(null, 1)], icon: 'svg_ap_cruising_speed_up_1'),
  CarAction('Autopilot', 'Cruising Speed -5', 56, [(null, 4)], icon: 'svg_ap_cruising_speed_down_5'),
  CarAction('Autopilot', 'Cruising Speed +5', 56, [(null, 3)], icon: 'svg_ap_cruising_speed_up_5'),
  CarAction('Autopilot', 'Cruise Control', 30, [(null, 0)], icon: 'svg_ap_cruise_control'),
  CarAction('Autopilot', 'Autopilot', 29, [(null, 0)], icon: 'autopilot'),
  CarAction('Autopilot', 'Autopilot hands-on', 34, [(null, 0)], icon: 'svg_ap_hands_on'),
  CarAction('Autopilot', 'Autopilot ON', 29, [(null, 1)], icon: 'svg_ap_autopilot_on'),
  CarAction('Autopilot', 'Autopilot Max', 61, [(null, 1)], icon: 'svg_ap_autopilot_max'),
  CarAction('Autopilot', 'Follow Distance', 88, [('2', 2), ('3', 3), ('4', 4), ('5', 5), ('6', 6), ('7', 7)], icon: 'svg_ap_follow_distance'),
  CarAction('Media', 'Volume Down', 9, [(null, 4)], icon: 'svg_media_volume_down'),
  CarAction('Media', 'Volume Up', 9, [(null, 3)], icon: 'svg_media_volume_up'),
  CarAction('Media', 'Next song', 9, [(null, 1)], icon: 'next'),
  CarAction('Media', 'Previous Song', 9, [(null, 2)], icon: 'prev'),
  CarAction('Media', 'Play/Pause/Mute', 9, [(null, 5)], icon: 'svg_media_play_pause_mute'),
  CarAction('Charging', 'Battery Precondition (beta)', 42, [('30°C', 30), ('31°C', 31), ('32°C', 32), ('33°C', 33), ('34°C', 34), ('35°C', 35), ('36°C', 36), ('37°C', 37), ('38°C', 38), ('39°C', 39), ('40°C', 40), ('41°C', 41), ('42°C', 42), ('43°C', 43), ('44°C', 44), ('45°C', 45), ('46°C', 46), ('47°C', 47), ('48°C', 48), ('49°C', 49), ('MAX', 50)], icon: 'svg_chg_battery_precondition_beta'),
  CarAction('Charging', 'Charge Port', 8, [(null, 0)], icon: 'svg_chg_charge_port'),
  CarAction('Mirrors', 'Tilt mirrors', 17, [(null, 0)], icon: 'svg_mirror_tilt_mirrors'),
  CarAction('Mirrors', 'Dim mirrors', 22, [(null, 0)], icon: 'svg_mirror_dim_mirrors'),
  CarAction('Mirrors', 'Fold mirrors', 7, [(null, 0)], icon: 'svg_mirror_fold_mirrors'),
  CarAction('Heated Seats', 'Toggle FL', 25, [(null, 0)], icon: 'seat_heat+mt:FL'),
  CarAction('Heated Seats', 'Toggle FR', 26, [(null, 0)], icon: 'seat_heat+mt:FR'),
  CarAction('Heated Seats', 'On/Off FL', 25, [(null, 4)], icon: 'seat_heat+m:FL'),
  CarAction('Heated Seats', 'On/Off FR', 26, [(null, 4)], icon: 'seat_heat+m:FR'),
  CarAction('Heated Seats', 'On/Off RL', 18, [(null, 4)], icon: 'seat_heat+m:RL'),
  CarAction('Heated Seats', 'On/Off RR', 19, [(null, 4)], icon: 'seat_heat+m:RR'),
  CarAction('Heated Seats', 'On/Off RC', 20, [(null, 4)], icon: 'seat_heat+m:RC'),
  CarAction('Heated Seats', 'Toggle RL', 18, [(null, 0)], icon: 'seat_heat+mt:RL'),
  CarAction('Heated Seats', 'Toggle RR', 19, [(null, 0)], icon: 'seat_heat+mt:RR'),
  CarAction('Heated Seats', 'Toggle RC', 20, [(null, 0)], icon: 'seat_heat+mt:RC'),
  CarAction('Heated Seats', 'Toggle All Rear', 21, [(null, 0)], icon: 'seat_heat+mt:R'),
  CarAction('Heated Seats', 'All Rear OFF', 21, [(null, 1)], icon: 'seat_heat+mo:R'),
  CarAction('Heated Seats', 'All Heaters OFF', 74, [(null, 2)], icon: 'seat_heat+mo:A'),
  CarAction('Seat Cooling', 'Toggle FL', 44, [(null, 0)], icon: 'seat_cool+mt:FL'),
  CarAction('Seat Cooling', 'Toggle FR', 45, [(null, 0)], icon: 'seat_cool+mt:FR'),
  CarAction('Seat Cooling', 'On/Off FL', 44, [(null, 4)], icon: 'seat_cool+m:FL'),
  CarAction('Seat Cooling', 'On/Off FR', 45, [(null, 4)], icon: 'seat_cool+m:FR'),
  CarAction('Seat Adjustment', 'Left Seat Forward', 63, [(null, 4)], icon: 'seat_fwd+m:FL'),
  CarAction('Seat Adjustment', 'Left Seat Backward', 63, [(null, 5)], icon: 'seat_back+m:FL'),
  CarAction('Seat Adjustment', 'Left Backrest Forward', 63, [(null, 6)], icon: 'rest_fwd+m:FL'),
  CarAction('Seat Adjustment', 'Left Backrest Backward', 63, [(null, 7)], icon: 'rest_back+m:FL'),
  CarAction('Seat Adjustment', 'Right Seat Forward', 64, [(null, 4)], icon: 'seat_fwd+m:FR'),
  CarAction('Seat Adjustment', 'Right Seat Backward', 64, [(null, 5)], icon: 'seat_back+m:FR'),
  CarAction('Seat Adjustment', 'Right Backrest Forward', 64, [(null, 6)], icon: 'rest_fwd+m:FR'),
  CarAction('Seat Adjustment', 'Right Backrest Backward', 64, [(null, 7)], icon: 'rest_back+m:FR'),
  CarAction('Seat Adjustment', 'Left Position Forward', 63, [(null, 2)], icon: 'pos_fwd+m:FL'),
  CarAction('Seat Adjustment', 'Left Position Backward', 63, [(null, 3)], icon: 'pos_back+m:FL'),
  CarAction('Seat Adjustment', 'Right Position Forward', 64, [(null, 2)], icon: 'pos_fwd+m:FR'),
  CarAction('Seat Adjustment', 'Right Position Backward', 64, [(null, 3)], icon: 'pos_back+m:FR'),
  CarAction('Seat Adjustment', 'Left Seat Profile', 79, [('Profile 1', 1), ('Profile 2', 2), ('Profile 3', 3), ('Profile 4', 4)], icon: 'seat_profile+m:FL'),
  CarAction('Seat Adjustment', 'Store Left Seat Profile', 78, [('Profile 1', 1), ('Profile 2', 2), ('Profile 3', 3), ('Profile 4', 4)], icon: 'save+m:FL'),
  CarAction('Seat Adjustment', 'Right Seat Profile', 81, [('Profile 1', 1), ('Profile 2', 2), ('Profile 3', 3), ('Profile 4', 4)], icon: 'seat_profile+m:FR'),
  CarAction('Seat Adjustment', 'Store Right Seat Profile', 80, [('Profile 1', 1), ('Profile 2', 2), ('Profile 3', 3), ('Profile 4', 4)], icon: 'save+m:FR'),
  CarAction('Seat Massage', 'Left Seat Massage', 98, [('Soft', 3), ('Hard', 4), ('Pulse', 2)], icon: 'massage_l'),
  CarAction('Seat Massage', 'Right Seat Massage', 99, [('Soft', 3), ('Hard', 4), ('Pulse', 2)], icon: 'massage_r'),
  CarAction('Climate Control', 'Steering Wheel Heater', 23, [(null, 0)], icon: 'wheel_heat'),
  CarAction('Climate Control', 'Fan speed +', 27, [(null, 12)], icon: 'fan+s:+'),
  CarAction('Climate Control', 'Fan speed -', 27, [(null, 13)], icon: 'fan+s:-'),
  CarAction('Climate Control', 'Fan speed +3', 27, [(null, 15)], icon: 'fan+s:+3'),
  CarAction('Climate Control', 'Fan speed -3', 27, [(null, 16)], icon: 'fan+s:-3'),
  CarAction('Climate Control', 'Fan speed MIN', 27, [(null, 1)], icon: 'fan+v:1'),
  CarAction('Climate Control', 'Fan speed MAX', 27, [(null, 10)], icon: 'fan+v:4'),
  CarAction('Climate Control', 'Rear Fan', 41, [(null, 6)], icon: 'svg_clim_rear_fan'),
  CarAction('Climate Control', 'Defog/Defrost', 28, [(null, 0)], icon: 'svg_clim_defog_defrost'),
  CarAction('Climate Control', 'Recirculation Toggle', 48, [(null, 4)], icon: 'svg_clim_recirculation_toggle'),
  CarAction('Climate Control', 'Recirculation On', 48, [(null, 2)], icon: 'svg_clim_recirculation_on'),
  CarAction('Climate Control', 'Recirculation Fresh', 48, [(null, 3)], icon: 'svg_clim_recirculation_fresh'),
  CarAction('Climate Control', 'AC Toggle', 49, [(null, 4)], icon: 'svg_clim_ac_toggle'),
  CarAction('Climate Control', 'AC On', 49, [(null, 3)], icon: 'svg_clim_ac_on'),
  CarAction('Climate Control', 'AC Off', 49, [(null, 2)], icon: 'svg_clim_ac_off'),
  CarAction('Climate Control', 'Bioweapon Defence', 66, [(null, 0)], icon: 'svg_clim_bioweapon_defence'),
  CarAction('Climate Control', 'Keep Climate On', 67, [(null, 0)], icon: 'svg_clim_keep_climate_on'),
  CarAction('Climate Control', 'Dog Mode', 68, [(null, 0)], icon: 'svg_clim_dog_mode'),
  CarAction('Climate Control', 'Camp Mode', 69, [(null, 0)], icon: 'svg_clim_camp_mode'),
  CarAction('Climate Control', 'Climate System ON/OFF', 70, [(null, 0)], icon: 'svg_clim_climate_system_on_off'),
  CarAction('Climate Control', 'Vent Windows', 71, [(null, 0)], icon: 'svg_clim_vent_windows'),
  CarAction('Climate Control', 'Left Air Vent Toggle', 72, [(null, 0)], icon: 'air+mt:FL'),
  CarAction('Climate Control', 'Left Air Vent OFF', 72, [(null, 2)], icon: 'air+mo:FL'),
  CarAction('Climate Control', 'Right Air Vent Toggle', 73, [(null, 0)], icon: 'air+mt:FR'),
  CarAction('Climate Control', 'Right Air Vent OFF', 73, [(null, 2)], icon: 'air+mo:FR'),
  CarAction('Headlights', 'High Beam', 33, [(null, 5)], icon: 'svg_light_high_beam'),
  CarAction('Headlights', 'Low Beam', 39, [(null, 0)], icon: 'svg_light_low_beam'),
  CarAction('Headlights', 'High Beam Flash', 33, [(null, 6)], icon: 'svg_light_high_beam_flash'),
  CarAction('Headlights', 'High Beam Strobe', 84, [('2', 2), ('3', 3), ('4', 4), ('5', 5), ('6', 6), ('7', 7), ('8', 8), ('9', 9), ('10', 10)], icon: 'svg_light_high_beam_strobe'),
  CarAction('Headlights', 'Fog Lights (beta)', 50, [(null, 0)], icon: 'fog'),
  CarAction('Headlights', 'Fog Lights Rear (beta)', 51, [(null, 0)], icon: 'fog_rear'),
  CarAction('Headlights', 'Fog Lights all (beta)', 52, [(null, 0)], icon: 'svg_light_fog_lights_all_beta'),
  CarAction('Headlights', 'Dynamic brake lights', 87, [('1', 1), ('2', 2), ('3', 3), ('4', 4), ('5', 5), ('6', 6), ('7', 7), ('8', 8), ('9', 9), ('10', 10)], icon: 'svg_light_dynamic_brake_lights'),
  CarAction('Wipers', 'Standard Increase +1', 32, [(null, 1)], icon: 'wiper+s:+'),
  CarAction('Wipers', 'Standard Decrease -1', 32, [(null, 2)], icon: 'wiper+s:-'),
  CarAction('Wipers', 'Standard Loop +1', 32, [(null, 3)], icon: 'wiper+l:+'),
  CarAction('Wipers', 'Standard Loop -1', 32, [(null, 22)], icon: 'wiper+l:-'),
  CarAction('Wipers', 'Toggle OFF', 32, [(null, 15)], icon: 'wiper+vt:0'),
  CarAction('Wipers', 'Toggle 1', 32, [(null, 17)], icon: 'wiper+vt:1'),
  CarAction('Wipers', 'Toggle 2', 32, [(null, 19)], icon: 'wiper+vt:2'),
  CarAction('Wipers', 'Toggle 3', 32, [(null, 20)], icon: 'wiper+vt:3'),
  CarAction('Wipers', 'Toggle 4', 32, [(null, 21)], icon: 'wiper+vt:4'),
  CarAction('Wipers', 'Set to OFF', 32, [(null, 8)], icon: 'wiper+v:0'),
  CarAction('Wipers', 'Set to 1', 32, [(null, 10)], icon: 'wiper+v:1'),
  CarAction('Wipers', 'Set to 2', 32, [(null, 12)], icon: 'wiper+v:2'),
  CarAction('Wipers', 'Set to 3', 32, [(null, 13)], icon: 'wiper+v:3'),
  CarAction('Wipers', 'Set to 4', 32, [(null, 14)], icon: 'wiper+v:4'),
  CarAction('Wipers', 'Return to AUTO', 32, [(null, 7)], icon: 'wiper+s:A'),
  CarAction('Wipers', 'Single Wipe', 54, [(null, 1)], icon: 'wiper+s:1X'),
  CarAction('Wipers', 'Washers', 54, [(null, 2)], icon: 'svg_wiper_washers'),
  CarAction('Stopping Mode', 'Creep', 46, [(null, 2)], icon: 'svg_stop_creep'),
  CarAction('Stopping Mode', 'Hold', 46, [(null, 1)], icon: 'svg_stop_hold'),
  CarAction('Stopping Mode', 'Roll', 46, [(null, 3)], icon: 'svg_stop_roll'),
  CarAction('Traction Control', 'Drift Mode', 55, [(null, 5)], confirm: true, icon: 'grip+s:D'),
  CarAction('Traction Control', 'Drift Mode PRO', 55, [(null, 6)], confirm: true, icon: 'grip+s:PRO'),
  CarAction('Traction Control', 'Slip Start', 55, [(null, 2)], icon: 'grip+spin'),
  CarAction('Traction Control', 'Off-Road (Snow)', 55, [(null, 8)], icon: 'grip+mi:mtn'),
  CarAction('Traction Control', 'Toggle', 55, [(null, 9)], icon: 'grip'),
  CarAction('Traction Control', 'Disable Front Motor', 65, [(null, 1)], confirm: true, icon: 'grip+xo:F'),
  CarAction('Traction Control', 'Disable Rear Motor', 65, [(null, 2)], confirm: true, icon: 'grip+xo:R'),
  CarAction('Accessibility', 'Left Turn', 33, [(null, 1)], icon: 'turn_l'),
  CarAction('Accessibility', 'Right Turn', 33, [(null, 3)], icon: 'turn_r'),
  CarAction('Accessibility', 'Short Left Turn', 33, [(null, 2)], icon: 'turn_l+chev:L'),
  CarAction('Accessibility', 'Short Right Turn', 33, [(null, 4)], icon: 'turn_r+chev:R'),
  CarAction('Accessibility', 'Short Honk', 15, [(null, 1)], icon: 'honk+p:-'),
  CarAction('Accessibility', 'Long Honk', 15, [(null, 2)], icon: 'honk+p:_'),
  CarAction('Accessibility', 'Very Short Honk', 15, [(null, 3)], icon: 'honk+p:.'),
  CarAction('Accessibility', 'Double Honk', 15, [(null, 4)], icon: 'honk+p:..'),
  CarAction('Accessibility', 'Hazard Lights', 10, [(null, 0)], icon: 'hazard'),
  CarAction('Accessibility', 'Voice Command', 16, [(null, 0)], icon: 'svg_acc_voice_command'),
  CarAction('Accessibility', 'Camera View', 82, [(null, 0)], icon: 'svg_acc_camera_view'),
  CarAction('Gear Shift', 'Set to P', 57, [(null, 1)], confirm: true, icon: 'gear_p'),
  CarAction('Gear Shift', 'Set to R', 57, [(null, 2)], confirm: true, icon: 'gear_r'),
  CarAction('Gear Shift', 'Set to N', 57, [(null, 3)], confirm: true, icon: 'gear_n'),
  CarAction('Gear Shift', 'Set to D', 57, [(null, 4)], confirm: true, icon: 'gear_d'),
  CarAction('Gear Shift', 'Toggle D-P', 57, [(null, 5)], confirm: true, icon: 'gear_dp'),
  CarAction('Gear Shift', 'Toggle R-P', 57, [(null, 6)], confirm: true, icon: 'gear_rp'),
  CarAction('Gear Shift', 'Toggle D-R', 57, [(null, 7)], confirm: true, icon: 'gear_dr'),
  CarAction('Lock / Unlock', 'Toggle', 53, [(null, 3)], icon: 'svg_lock_toggle'),
  CarAction('Lock / Unlock', 'Unlock', 53, [(null, 1)], icon: 'svg_lock_unlock'),
  CarAction('Lock / Unlock', 'Lock', 53, [(null, 2)], icon: 'lock'),
  CarAction('Lock / Unlock', 'Silent Lock/Unlock', 53, [(null, 8)], icon: 'svg_lock_silent_lock_unlock'),
  CarAction('Lock / Unlock', 'Child Unlock both', 35, [(null, 3)], icon: 'child_lock+m:B'),
  CarAction('Lock / Unlock', 'Child Unlock Left', 35, [(null, 1)], icon: 'child_lock+m:RL'),
  CarAction('Lock / Unlock', 'Child Unlock Right', 35, [(null, 2)], icon: 'child_lock+m:RR'),
  CarAction('Ride And Handling', 'Comfort (S/X) / Standard (3/Y)', 96, [(null, 1)], icon: 'tune+s:C'),
  CarAction('Ride And Handling', 'Sport', 96, [(null, 2)], icon: 'tune+s:SP'),
  CarAction('Ride And Handling', 'Advanced (S/X) / Track (3/Y)', 96, [(null, 3)], icon: 'tune+s:T'),
  CarAction('Track Mode', 'Track Mode On', 14, [(null, 0)], icon: 'svg_track_track_mode_on'),
  CarAction('Track Mode', 'Stability', 59, [('-10', 1), ('-9', 2), ('-8', 3), ('-7', 4), ('-6', 5), ('-5', 6), ('-4', 7), ('-3', 8), ('-2', 9), ('-1', 10), ('0', 11), ('1', 12), ('2', 13), ('3', 14), ('4', 15), ('5', 16), ('6', 17), ('7', 18), ('8', 19), ('9', 20), ('10', 21)], icon: 'svg_track_stability'),
  CarAction('Track Mode', 'Handling', 60, [('100/0', 3), ('95/5', 4), ('90/10', 5), ('85/15', 6), ('80/20', 7), ('75/25', 8), ('70/30', 9), ('65/35', 10), ('60/40', 11), ('55/45', 12), ('50/50', 13), ('45/55', 14), ('40/60', 15), ('35/65', 16), ('30/70', 17), ('25/75', 18), ('20/80', 19), ('15/85', 20), ('10/90', 21), ('5/95', 22), ('0/100', 23)], icon: 'svg_track_handling'),
  CarAction('Others', 'Interior Lights', 12, [(null, 0)], icon: 'svg_misc_interior_lights'),
  CarAction('Others', 'Light Strip Brightness', 83, [('0 %', 101), ('25 %', 25), ('50 %', 50), ('75 %', 75), ('100 %', 100)], icon: 'svg_misc_light_strip_brightness'),
  CarAction('Others', 'Park Brake', 11, [(null, 0)], confirm: true, icon: 'park_brake'),
  CarAction('Others', 'Thank you! (1)', 37, [(null, 1)], icon: 'thanks+p:o'),
  CarAction('Others', 'Thank you! (2)', 37, [(null, 2)], icon: 'thanks+p:oo'),
  CarAction('Others', 'Thank you! (3)', 37, [(null, 0)], icon: 'thanks+p:ooo'),
  CarAction('Others', 'Truck Thank You', 37, [(null, 3)], icon: 'svg_misc_truck_thank_you'),
  CarAction('Others', 'Hand Wash', 89, [(null, 0)], icon: 'svg_misc_hand_wash'),
  CarAction('Others', 'Grok', 94, [(null, 0)], icon: 'svg_misc_grok'),
  CarAction('Others', 'Pedestrian Chime', 97, [(null, 2)], icon: 'svg_misc_pedestrian_chime'),
];
