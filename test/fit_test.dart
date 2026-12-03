// The phone sits in landscape (S23 Ultra: 823 x 384 dp) and its keyboard
// takes half of that or more. Dialogs and pages must fit, or scroll, and
// never spill over their own buttons (an overflow fails the test); the
// field being typed in must stay in view above the keyboard.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tesla_dash/car.dart';
import 'package:tesla_dash/changelog.dart';
import 'package:tesla_dash/commander.dart';
import 'package:tesla_dash/diag.dart';
import 'package:tesla_dash/gauge.dart';
import 'package:tesla_dash/glyphs.dart';
import 'package:tesla_dash/grid_view.dart';
import 'package:tesla_dash/main.dart';
import 'package:tesla_dash/panda.dart';


/// A WiFi link that counts the restarts the dialog's switch asks for.
class _CountingPanda extends Panda {
  int relooks = 0;

  @override
  void relook() {
    relooks++;
    super.relook();
  }
}

const _screen = Size(823, 384);
const _keyboards = [160.0, 200.0, 240.0]; // dp, as tall as phone keyboards get

Future<void> _frames(WidgetTester t, [int n = 30]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// Opens a settings page from the list (back to the list first, if on one).
Future<void> _page(WidgetTester t, String name) async {
  await _back(t);
  await t.ensureVisible(find.text(name).first);
  await t.tap(find.text(name).first);
  await _frames(t);
}

/// Back to the settings' list from a page, if on one.
Future<void> _back(WidgetTester t) async {
  if (find.byIcon(Icons.arrow_back).evaluate().isEmpty) return;
  await t.ensureVisible(find.byIcon(Icons.arrow_back));
  await t.tap(find.byIcon(Icons.arrow_back));
  await _frames(t);
}

/// Raises the keyboard as Android 11+ does: its inset eases in over 285 ms,
/// a frame at a time, and the focused field scrolls into view as it rises.
Future<void> _raise(WidgetTester t, double kb) async {
  const ime = Cubic(0.2, 0, 0, 1);
  for (var ms = 16; ms <= 288; ms += 16) {
    t.view.viewInsets = FakeViewPadding(bottom: kb * ime.transform((ms / 285).clamp(0.0, 1.0)));
    await t.pump(const Duration(milliseconds: 16));
  }
  await _frames(t);
}

/// With the keyboard down every field shows, above [button]. Then each
/// field is tapped and the keyboard raised: the dialog shrinks and scrolls,
/// its buttons stay above the keyboard, and the field's line stays in view.
Future<void> _fits(WidgetTester t, String button) async {
  final fields = find.byType(TextField);
  final n = fields.evaluate().length;
  final buttons = t.getRect(find.text(button)).top;
  for (var i = 0; i < n; i++) {
    expect(t.getRect(fields.at(i)).bottom, lessThanOrEqualTo(buttons));
  }
  for (final kb in _keyboards) {
    for (var i = 0; i < n; i++) {
      t.view.resetViewInsets();
      await _frames(t);
      // As a user would: the dialog scrolls (the sliders make it taller than
      // the screen), so the field is scrolled into view before it is tapped.
      await t.ensureVisible(fields.at(i));
      await t.tap(fields.at(i));
      await _raise(t, kb);
      expect(t.getRect(find.text(button)).bottom, lessThanOrEqualTo(_screen.height - kb));
      final shown = t.getRect(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(SingleChildScrollView)));
      final line = t.getRect(find.descendant(of: fields.at(i), matching: find.byType(EditableText)));
      final where = 'field $i, keyboard $kb dp';
      expect(line.top, greaterThanOrEqualTo(shown.top - 0.5), reason: where);
      expect(line.bottom, lessThanOrEqualTo(shown.bottom + 0.5), reason: where);
    }
  }
  t.view.resetViewInsets();
  await _frames(t);
}

void main() {
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!;
    view
      ..physicalSize = _screen
      ..devicePixelRatio = 1;
  });
  tearDown(() => TestWidgetsFlutterBinding.instance.platformDispatcher.implicitView!.reset());

  // What's new, every release in it with its screenshots: it scrolls with a
  // bar to show it, and its button stays in view.
  testWidgets("what's new after an update", (t) async {
    await t.pumpWidget(MaterialApp(
        theme: kTheme,
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => showWhatsNew(context, changesSince('1.0.0', kChangelog.first.version)),
                child: const Text('open')))));
    await t.tap(find.text('open'));
    await _frames(t);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.text('${kChangelog.first.version} · ${kChangelog.first.title}'), findsOneWidget);
    expect(t.getRect(find.text('OK')).bottom, lessThanOrEqualTo(_screen.height));
    expect(find.byType(Scrollbar), findsOneWidget); // the bar shows throughout
    // Long: the oldest entry only in view once scrolled to.
    final oldest = find.text('${kChangelog.last.version} · ${kChangelog.last.title}');
    final dialog = t.getRect(find.byType(AlertDialog));
    expect(t.getRect(oldest).top, greaterThan(dialog.bottom));
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -4000));
    await _frames(t);
    expect(t.getRect(oldest).bottom, lessThan(dialog.bottom));
    await t.tap(find.text('OK'));
    await _frames(t);
    expect(find.text("What's new"), findsNothing);
  });

  // The settings open the changelog any time.
  testWidgets("what's new from the settings", (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    await t.ensureVisible(find.text("What's new"));
    await t.tap(find.text("What's new"));
    await _frames(t);
    expect(find.text('${kChangelog.first.version} · ${kChangelog.first.title}'), findsOneWidget);
    await t.tap(find.text('OK'));
    await _frames(t);
    await t.pump(const Duration(seconds: 1)); // the settings' fields' delayed disposal
    await t.pumpWidget(const SizedBox());
  });

  // The settings pick the car: a Model 3 gets its picture and steering,
  // RWD its ring; and back to the Y.
  testWidgets('car from the settings', (t) async {
    SharedPreferences.setMockInitialValues({});
    final o = Panda();
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    // The car's row, on the Car page, opens the pictures: a body, then its
    // drive if it has two.
    await _page(t, 'Car');
    Future<void> open() async {
      await t.ensureVisible(find.byIcon(Icons.chevron_right));
      await t.tap(find.byIcon(Icons.chevron_right));
      await _frames(t);
    }
    await open();
    expect(find.text('Which car do you have?'), findsOneWidget);
    await t.tap(find.text('Model 3'));
    await _frames(t);
    await t.tap(find.text('Rear-wheel drive (one motor)'));
    await _frames(t);
    expect(o.car, Car.model3Rwd);
    expect(find.text('Model 3 RWD'), findsOneWidget); // the row says so
    // Left without a pick: the car stays.
    await open();
    await t.tapAt(const Offset(4, 4));
    await _frames(t);
    expect(o.car, Car.model3Rwd);
    await open();
    await t.tap(find.text('7 seats'));
    await _frames(t);
    expect(o.car, Car.modelY7);
    expect((await SharedPreferences.getInstance()).getString('car'), 'modelY7');
    await t.pump(const Duration(seconds: 1)); // the settings' fields' delayed disposal
    await t.pumpWidget(const SizedBox());
  });

  // Done on the list, Car and Advanced; a connection field changed and left
  // there is kept by it all the same.
  testWidgets('settings: Done keeps a changed connection field', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Reconnect'), findsNothing);
    await _page(t, 'Connection');
    expect(find.text('Reconnect'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Host'), '10.0.0.9');
    await _back(t);
    await t.tap(find.text('Done'));
    await _frames(t);
    expect((await SharedPreferences.getInstance()).getString('host'), '10.0.0.9');
    await t.pump(const Duration(seconds: 1)); // the fields' delayed disposal
    await t.pumpWidget(const SizedBox());
  });

  // Android's back on a page: to the list, the settings still open; on the
  // list, out, a changed field kept as Done keeps it.
  testWidgets('settings: back goes to the list, then out', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    await _page(t, 'Connection');
    await t.enterText(find.widgetWithText(TextField, 'Port'), '1400');
    await t.binding.handlePopRoute();
    await _frames(t);
    expect(find.text('Advanced'), findsOneWidget); // the list
    await t.binding.handlePopRoute();
    await _frames(t);
    expect(find.text('Advanced'), findsNothing); // closed
    expect((await SharedPreferences.getInstance()).getInt('port'), 1400);
    await t.pump(const Duration(seconds: 1)); // the fields' delayed disposal
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Commander link dialog', (t) async {
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    await _page(t, 'Connection');
    await _fits(t, 'Reconnect');
    await t.pumpWidget(const SizedBox()); // dispose, cancel timers
  });

  // Each link's state as a word under its icon; while a timer runs, the
  // seconds left beside it, ticking down on their own.
  testWidgets('link states and countdowns in the bottom bar', (t) async {
    final o = Panda(), bt = Commander();
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: bt)));
    o.show(WifiLink.retrying, 'link lost — retrying in 5s', DateTime.now().add(const Duration(milliseconds: 4500)));
    bt.show(BtLink.paused, 'stepped aside for the WiFi stream');
    await t.pump();
    Finder on(String tip, String text) => find.descendant(of: find.byTooltip(tip), matching: find.text(text));
    expect(on('WiFi: link lost — retrying in 5s', 'RETRY'), findsOneWidget);
    expect(on('WiFi: link lost — retrying in 5s', '5'), findsOneWidget);
    expect(on('Commander: stepped aside for the WiFi stream', 'WAIT'), findsOneWidget);
    // A real second (the test's own clock does not move DateTime.now), and
    // the button's tick redraws it with the link saying nothing.
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await t.pump(const Duration(milliseconds: 300));
    expect(on('WiFi: link lost — retrying in 5s', '4'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    // Everything connected: both shrink to their icons, no words.
    final ready = Commander()..show(BtLink.lean, 'ready');
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda()..status = 'live', bt: ready)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.wifi), findsOneWidget);
    expect(find.byIcon(Icons.bluetooth_connected), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);
    expect(find.text('READY'), findsNothing);
    const tip = 'WiFi: live, 0 speed frames/s (the car sends about 50), 0 frames/s in all';
    expect(t.getSize(find.byTooltip(tip)).width, 36);
    // The speed frames a second under the icon: the lag gauge. None counted
    // yet, as a stream starts, shows nothing rather than a false alarm.
    expect(find.descendant(of: find.byTooltip(tip), matching: find.text('0')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda()..status = 'live'..speedHz = 12..speedKnown = true, bt: ready)));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.widget<Text>(find.text('12')).style!.color, kAlert);
    await t.pumpWidget(const SizedBox());
  });

  // Counting down from two digits to one leaves the icon where it was.
  testWidgets('icon stays put: 10 s to 9 s, and with no timer', (t) async {
    final o = Panda();
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    o.show(WifiLink.retrying, 'retrying', DateTime.now().add(const Duration(milliseconds: 10400)));
    await t.pump();
    expect(find.text('11'), findsOneWidget);
    final at = t.getCenter(find.byIcon(Icons.wifi_find));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1700)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('9'), findsOneWidget);
    expect(t.getCenter(find.byIcon(Icons.wifi_find)), at);
    // No timer (SCAN shows the same icon): still the same spot.
    o.show(WifiLink.scanning, 'looking');
    await t.pump();
    expect(find.text('SCAN'), findsOneWidget);
    expect(t.getCenter(find.byIcon(Icons.wifi_find)), at);
    await t.pumpWidget(const SizedBox());
  });

  // The WiFi look and the gaps around a WiFi stream's start: on sliders, kept
  // on release. Each is found by what it says, so a slider added above one
  // does not renumber the rest.
  testWidgets('WiFi and Bluetooth timings on the WiFi dialog', (t) async {
    SharedPreferences.setMockInitialValues({});
    final wifi = _CountingPanda();
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: wifi, bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    final prefs = await SharedPreferences.getInstance();
    // A slider or a switch is in the row of its label.
    Finder slider(String label) => find.descendant(
        of: find.ancestor(of: find.textContaining(label), matching: find.byType(Row)),
        matching: find.byType(Slider));
    Finder toggle(String label) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Row)), matching: find.byType(Switch));
    // The timings and the polling are on the Advanced page.
    await _page(t, 'Advanced');
    // The defaults, the owner's from the car: Bluetooth waits for the stream,
    // so no scan time and no buttons' wait, and the fallback has nothing to time.
    final waits = toggle('Bluetooth waits for the WiFi stream, no time limit');
    expect(find.text('Bluetooth waits for the WiFi stream, no time limit'), findsOneWidget);
    expect(t.widget<Switch>(waits).value, isTrue);
    expect(find.textContaining('WiFi scan time'), findsNothing);
    expect(find.text('Bluetooth off before WiFi starts: 3.0 s'), findsOneWidget);
    expect(find.text('Bluetooth after WiFi is live: 2.0 s'), findsOneWidget);
    expect(t.widget<Slider>(slider('Bluetooth back if no WiFi stream')).onChanged, isNull);
    // Off: the scan time and both waits, as kept.
    await t.ensureVisible(waits);
    await t.tap(waits);
    await _frames(t);
    expect(prefs.getBool('btWifiFirst'), isFalse);
    expect(find.text('WiFi scan time: 3.0 s'), findsOneWidget);
    expect(wifi.lookMs, 3000);
    expect(wifi.relooks, 1);
    expect(find.text('Bluetooth buttons after WiFi is live: 0.5 s'), findsOneWidget);
    expect(find.text('Bluetooth data after WiFi is live: 2.0 s'), findsOneWidget);
    expect(find.text('Bluetooth back if no WiFi stream: 15.0 s'), findsOneWidget);
    // Each to an end; the lower ones sit below the short dialog's fold.
    Future<void> slide(String label, double dx) async {
      await t.ensureVisible(slider(label));
      await t.drag(slider(label), Offset(dx, 0));
      await _frames(t);
    }
    await slide('WiFi scan time', -400); // all the way down: 1 s, never 0
    expect(find.text('WiFi scan time: 1.0 s'), findsOneWidget);
    expect(prefs.getInt('wifiLookMs'), 1000);
    await slide('WiFi scan time', 60); // partway up (a drag starts at the middle of the track)
    final look = prefs.getInt('wifiLookMs')!;
    expect(look, allOf(greaterThan(0), lessThan(10000)));
    expect(find.text('WiFi scan time: ${(look / 1000).toStringAsFixed(1)} s'), findsOneWidget);
    expect(wifi.lookMs, look); // what the Android look waits, at its next run
    await slide('Bluetooth buttons after WiFi is live', 400); // all the way up
    expect(find.text('Bluetooth buttons after WiFi is live: 10.0 s'), findsOneWidget);
    // The layout: full unless picked, kept; basic, the grid, back to full
    // for the full layout's switch below (basic shows those figures whatever
    // it says).
    await _page(t, 'Layout'); // the layout's choice and switches
    final layout = find.descendant(
        of: find.ancestor(of: find.text('Layout').last, matching: find.byType(Row)).first, // (not the page's title)
        matching: find.byType(DropdownButton<int>));
    Future<void> pick(String word) async {
      await t.ensureVisible(layout);
      await t.tap(layout);
      await _frames(t);
      await t.tap(find.text(word).last);
      await _frames(t);
    }
    expect(t.widget<DropdownButton<int>>(layout).value, 0);
    await pick('Basic');
    expect(prefs.getBool('basic'), isTrue);
    expect(prefs.getInt('gridMode'), 0);
    expect(find.byType(PageView), findsNWidgets(3)); // the two card stacks and the ring
    await pick('Grid');
    expect(prefs.getInt('gridMode'), 2);
    expect(prefs.getBool('basic'), isFalse);
    expect(find.byType(BtGrid), findsOneWidget);
    await pick('Full');
    expect(prefs.getInt('gridMode'), 0);
    expect(find.byType(PageView), findsNothing);
    // The power ring's glide: off unless switched on, and kept.
    expect(find.text('Smooth power ring (more battery)'), findsOneWidget);
    final smooth = toggle('Smooth power ring (more battery)');
    expect(t.widget<Switch>(smooth).value, isFalse);
    await t.ensureVisible(smooth);
    await t.tap(smooth);
    await _frames(t);
    expect(t.widget<Switch>(smooth).value, isTrue);
    expect(prefs.getBool('smoothRing'), isTrue);
    // The full layout's 12 V, other power and cell imbalance: hidden unless
    // switched on, kept, and on the dash at once.
    final minor = toggle('Show 12 V, other power and cell imbalance');
    expect(t.widget<Switch>(minor).value, isFalse);
    expect(find.text('IMBALANCE'), findsNothing);
    expect(find.text('DEGRADATION'), findsOneWidget);
    await t.ensureVisible(minor);
    await t.tap(minor);
    await _frames(t);
    expect(prefs.getBool('minorFigures'), isTrue);
    expect(find.text('IMBALANCE'), findsOneWidget);
    // Sparse polling: on unless switched off, kept, and told to the link.
    await _page(t, 'Advanced');
    final sparse = toggle('Sparse polling (steadier speed, slower doors and belts)');
    expect(t.widget<Switch>(sparse).value, isTrue);
    await t.ensureVisible(sparse);
    await t.tap(sparse);
    await _frames(t);
    expect(t.widget<Switch>(sparse).value, isFalse);
    expect(prefs.getBool('sparsePolling'), isFalse);
    expect(wifi.sparse, isFalse);
    expect(prefs.getInt('btButtonsMs'), 10000);
    await slide('Bluetooth data after WiFi is live', -400); // all the way down
    expect(find.text('Bluetooth data after WiFi is live: 0.0 s'), findsOneWidget);
    expect(prefs.getInt('btRejoinMs'), 0);
    await slide('Bluetooth back if no WiFi stream', -400);
    expect(find.text('Bluetooth back if no WiFi stream: 0.0 s'), findsOneWidget);
    expect(prefs.getInt('btBackMs'), 0);
    // On again, kept when flipped.
    expect(t.widget<Switch>(waits).value, isFalse);
    await t.ensureVisible(waits);
    await t.tap(waits);
    await _frames(t);
    expect(t.widget<Switch>(waits).value, isTrue);
    expect(prefs.getBool('btWifiFirst'), isTrue);
    // The fallback slider has nothing to time once Bluetooth waits for the
    // stream; the others stay live.
    expect(t.widget<Slider>(slider('Bluetooth back if no WiFi stream')).onChanged, isNull);
    // WiFi then looks for the network with no limit, as Bluetooth waits with
    // none: no scan time slider, and the look is told 0.
    expect(find.textContaining('WiFi scan time'), findsNothing);
    expect(wifi.lookMs, 0);
    expect(wifi.relooks, 2); // a look in progress takes the new limit now
    // And Bluetooth then starts only after the stream, buttons and data in
    // one go: their two waits are one slider, the data's.
    expect(find.byType(Slider), findsNWidgets(3)); // off before, after live, back
    expect(find.textContaining('Bluetooth buttons after WiFi is live'), findsNothing);
    expect(find.text('Bluetooth after WiFi is live: 0.0 s'), findsOneWidget);
    // That slider is the data's value: moving it writes btRejoinMs and leaves
    // the buttons' alone.
    await slide('Bluetooth after WiFi is live', 60);
    final merged = prefs.getInt('btRejoinMs')!;
    expect(merged, allOf(greaterThan(0), lessThan(10000)));
    expect(prefs.getInt('btButtonsMs'), 10000);
    await t.ensureVisible(waits);
    await t.tap(waits); // off again: the buttons' wait is back as it was left
    await _frames(t);
    expect(find.byType(Slider), findsNWidgets(5));
    expect(find.text('WiFi scan time: ${(look / 1000).toStringAsFixed(1)} s'), findsOneWidget);
    expect(wifi.lookMs, look); // the slider's time again
    expect(wifi.relooks, 3);
    expect(find.text('Bluetooth buttons after WiFi is live: 10.0 s'), findsOneWidget);
    expect(find.text('Bluetooth data after WiFi is live: ${(merged / 1000).toStringAsFixed(1)} s'), findsOneWidget);
    expect(prefs.getBool('btWifiFirst'), isFalse);
    await t.pumpWidget(const SizedBox());
  });

  // A Commander whose WiFi name or password was changed in the S3XY app: the
  // setup page takes them before the first connection, and keeps them.
  testWidgets('the setup page takes a changed WiFi name and password', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    await t.ensureVisible(find.text('Setup steps'));
    await t.tap(find.text('Setup steps'));
    await _frames(t);
    expect(find.textContaining('the dash joins the S3XY_OBD WiFi by itself'), findsOneWidget);
    await t.tap(find.text('Changed the WiFi name or password?'));
    await _frames(t);
    final fields = find.descendant(
        of: find.widgetWithText(AlertDialog, 'The Commander\'s WiFi'), matching: find.byType(TextField));
    await t.enterText(fields.at(0), 'MyCommander');
    await t.enterText(fields.at(1), 'hunter22');
    await t.tap(find.text('Save'));
    await _frames(t);
    // The page now names it, and it is kept for the first connection.
    expect(find.textContaining('the dash joins the MyCommander WiFi by itself'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect((prefs.getString('ssid'), prefs.getString('password')), ('MyCommander', 'hunter22'));
    // Back in the settings, their fields have the new login: saving keeps it.
    Future<void> closeSetup() async {
      for (var i = 0; i < 2; i++) {
        await t.tap(find.text('Done').last); // the setup page's, over the settings' own
        await _frames(t);
      }
    }

    await closeSetup();
    await _page(t, 'Connection');
    String field(String label) => t.widget<TextField>(find.widgetWithText(TextField, label)).controller!.text;
    expect((field('WiFi name'), field('WiFi password')), ('MyCommander', 'hunter22'));
    // Typed there, the setup steps only looked at: what is typed stays.
    await t.enterText(find.widgetWithText(TextField, 'WiFi password'), 'typed');
    await _back(t);
    await t.ensureVisible(find.text('Setup steps'));
    await t.tap(find.text('Setup steps'));
    await _frames(t);
    await closeSetup();
    await _page(t, 'Connection');
    expect(field('WiFi password'), 'typed');
    await t.pump(const Duration(seconds: 1)); // the fields' delayed disposal
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  // iPhone joins the network in Settings: there is no look to time.
  testWidgets('no WiFi scan time slider on iPhone', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await t.tap(find.byIcon(Icons.wifi_off));
    await _frames(t);
    await _page(t, 'Advanced');
    expect(find.textContaining('WiFi scan time'), findsNothing);
    expect(find.text('Bluetooth off before WiFi starts: 3.0 s'), findsOneWidget);
    // Not with the switch off either.
    final waits = find.descendant(
        of: find.ancestor(of: find.text('Bluetooth waits for the WiFi stream, no time limit'), matching: find.byType(Row)),
        matching: find.byType(Switch));
    await t.ensureVisible(waits);
    await t.tap(waits);
    await _frames(t);
    expect(find.textContaining('WiFi scan time'), findsNothing);
    await t.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  // The dash caps text at 1.15; the nav bar's longest values and a full
  // battery must still fit instead of running off, and a destination's
  // second line must not grow the bar and shrink the ring.
  testWidgets('Nav bar at the text cap', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2; // capped to 1.15
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final o = Panda()
      ..status = 'live'
      ..kph = true
      ..gear = 'D'
      ..navRoute = true
      ..navMinutes = 610 // 10h 10m
      ..socPct = 100
      ..rangeMi = 320 // a full battery: 515 km now
      ..packKwh = 81.76
      ..packLeftKwh = 81
      ..packBufferKwh = 3.68
      ..navEnergyKwh = 80;
    o.frames[0x238] = Frame(0);
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await _frames(t);
    expect(find.textContaining('508 km'), findsOneWidget); // left at arrival, 7 used
    expect(find.text('1.0 kWh'), findsOneWidget); // the route's energy
    expect(find.text('98% −2', findRichText: true), findsOneWidget); // at arrival, 2 used
    expect(find.text('100%'), findsOneWidget); // the battery dial
    final ring = t.getSize(find.byType(RingGauge));
    await t.pumpWidget(const SizedBox());
    final bt = Commander()..navDest = 'Eiffel Tower, Champ de Mars, 5 Av. Anatole France, Paris';
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: bt)));
    await _frames(t);
    expect(t.getSize(find.byType(RingGauge)), ring);
    await t.pumpWidget(const SizedBox());
  });

  // Beside Google Maps the dash gets about half the screen, a third or two
  // thirds if the divider is dragged, less the status bar: the compact
  // layout must fit every split, and the full one keeps the map button.
  for (final size in const [
    Size(270, 340), Size(405, 340), Size(405, 384), Size(545, 384), Size(823, 384),
  ]) {
    testWidgets('Dash at ${size.width.round()} x ${size.height.round()}', (t) async {
      t.view.physicalSize = size;
      final o = Panda()
        ..status = 'live'
        ..kph = true
        ..speed = 74
        ..gear = 'D'
        ..frontKw = 48
        ..rearKw = 96
        ..socPct = 59
        ..rangeMi = 192
        ..speedLimit = 70
        ..autopilot = 'AUTOPILOT'
        ..beltDriver = true
        ..navRoute = true
        ..navMinutes = 610
        ..packKwh = 81.76
        ..packLeftKwh = 50.62
        ..packBufferKwh = 3.68
        ..navEnergyKwh = 49.44;
      o.frames[0x238] = Frame(0);
      await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
      await _frames(t);
      expect(find.text('74'), findsOneWidget); // the speed
      expect(find.byIcon(Icons.map_outlined), size.width < 700 ? findsNothing : findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });
  }

  // "Car as an outline": the picture's outline in its place, the same frame.
  testWidgets('the car as an outline', (t) async {
    t.view.physicalSize = const Size(823, 384);
    final o = Panda()
      ..fromBt({61: 74, 66: 4, 111: 59, 132: 2900})
      ..carOutline = true;
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await _frames(t);
    expect(find.image(const AssetImage('assets/car/car_outline.png')), findsOneWidget);
    expect(find.image(const AssetImage('assets/car/car.png')), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  // A tap on the gear under the speed swaps the full and the basic layout,
  // and the choice is kept.
  testWidgets('the gear swaps the layouts', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(823, 384);
    final o = Panda()
      ..status = 'live'
      ..gear = 'D';
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await _frames(t);
    final prefs = await SharedPreferences.getInstance();
    expect(find.byType(PageView), findsNothing);
    await t.tap(find.text('D'));
    await _frames(t);
    expect(find.byType(PageView), findsNWidgets(3)); // the two card stacks and the ring
    expect(prefs.getBool('basic'), isTrue);
    await t.tap(find.text('D'));
    await _frames(t);
    expect(find.byType(PageView), findsNothing);
    expect(prefs.getBool('basic'), isFalse);
    await t.pumpWidget(const SizedBox());
  });

  // ScanMyTesla off: the Commander's Bluetooth data alone. The car stays,
  // with what Bluetooth carries (its lights, the tyres, the front row's air),
  // and none of what only WiFi has (seats, fans).
  testWidgets('Dash on Bluetooth only', (t) async {
    t.view.physicalSize = const Size(823, 384);
    final o = Panda()
      ..fromBt({61: 74, 66: 4, 51: 96, 53: 192, 111: 59, 112: 192, 105: 3, 81: 0x11,
          35: 4088, 36: 2531, 37: 368, 34: 800, 43: 1950, 44: 1948, 132: 2900, 159: 431});
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await _frames(t);
    expect(find.text('74'), findsOneWidget);
    // Autosteer on: the wheel on blue; its words on a long press.
    expect(find.byTooltip('AUTOPILOT'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.autopilot), findsOneWidget);
    expect(find.image(const AssetImage('assets/car/car.png')), findsWidgets);
    expect(find.text('42'), findsOneWidget); // 2.9 bar, front left
    expect(find.textContaining('-22'), findsOneWidget); // the cabin, -21.6 °C
    expect(find.byWidgetPredicate((w) => w is GlyphIcon && w.glyph == Glyph.fan), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  // Before the first frame, or with the link down, there is nothing to show:
  // the compact dash must still lay out (an empty battery gauge once could
  // not).
  testWidgets('Compact dash without data', (t) async {
    t.view.physicalSize = const Size(405, 384);
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: Panda(), bt: Commander())));
    await _frames(t);
    expect(find.text('—'), findsWidgets);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Diagnostics scrolls to every frame', (t) async {
    final o = Panda();
    for (var id = 0x100; id < 0x140; id++) {
      o.frames[id] = Frame(0);
    }
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DiagPage(obd: o, bt: Commander())));
    await _frames(t);
    await t.scrollUntilVisible(find.text('0x13F'), 200);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('the ring\'s figures pass where its arcs stop', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: RingGauge(glideAll: false, frontKw: -92, rearKw: 300, child: SizedBox())));
    await t.pumpAndSettle();
    final p = t.widget<CustomPaint>(find.descendant(of: find.byType(RingGauge), matching: find.byType(CustomPaint)).first);
    final dynamic v = (p.painter as dynamic).v;
    expect((v.front, v.rear), (-92.0, 300.0));
  });

  // A rear-motor car: the right arc is the pedal, whatever a front reads.
  testWidgets('a rear-motor ring shows the pedal on the right', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: RingGauge(glideAll: false, frontKw: 40, rearKw: 23, rearOnly: true, pedalPct: 18, child: SizedBox())));
    await t.pumpAndSettle();
    final p = t.widget<CustomPaint>(find.descendant(of: find.byType(RingGauge), matching: find.byType(CustomPaint)).first);
    final dynamic v = (p.painter as dynamic).v;
    expect((v.front, v.rear), (18.0, 23.0));
    // The brake pressed: the arc's lower half, as a negative.
    await t.pumpWidget(const MaterialApp(
        home: RingGauge(glideAll: false, frontKw: 40, rearKw: -20, rearOnly: true, pedalPct: 0, brakePct: 35, child: SizedBox())));
    await t.pumpAndSettle();
    final q = t.widget<CustomPaint>(find.descendant(of: find.byType(RingGauge), matching: find.byType(CustomPaint)).first);
    expect((q.painter as dynamic).v.front, -35.0);
  });

  // Two motors: the brake in the ring's foot, the motors left as they are.
  testWidgets('a two-motor ring shows the brake in its foot', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: RingGauge(glideAll: false, frontKw: -9, rearKw: -41, brakePct: 30, child: SizedBox())));
    await t.pumpAndSettle();
    final p = t.widget<CustomPaint>(find.descendant(of: find.byType(RingGauge), matching: find.byType(CustomPaint)).first);
    final dynamic v = (p.painter as dynamic).v;
    expect((v.front, v.rear, v.brake), (-9.0, -41.0, 30.0));
  });

  testWidgets('glide off: small changes land at once, jumps still glide', (t) async {
    Widget ring(double rear) => MaterialApp(
        home: RingGauge(glideAll: false, frontKw: 0, rearKw: rear, child: const SizedBox()));
    await t.pumpWidget(ring(10));
    await t.pumpAndSettle();
    await t.pumpWidget(ring(11)); // under 2 kW: no animation, so no redraws
    expect(t.hasRunningAnimations, isFalse);
    await t.pumpWidget(ring(20)); // a jump glides
    expect(t.hasRunningAnimations, isTrue);
    await t.pumpAndSettle();
    await t.pumpWidget(MaterialApp(
        home: RingGauge(frontKw: 0, rearKw: 21, child: const SizedBox()))); // glide on: every change
    expect(t.hasRunningAnimations, isTrue);
  });

  testWidgets('what moves redraws on the fast tick, the rest with the page', (t) async {
    final o = Panda()
      ..status = 'live'
      ..kph = true
      ..gear = 'D'
      ..speed = 50
      ..outsideC = 4;
    await t.pumpWidget(MaterialApp(theme: kTheme, home: DashPage(demo: o, bt: Commander())));
    await _frames(t);
    expect(find.text('50'), findsOneWidget);
    o
      ..speed = 61
      ..outsideC = 7
      ..fastTick();
    await t.pump();
    expect(find.text('61'), findsOneWidget); // the speed: at once
    expect(find.text('4°'), findsOneWidget); // the air outside: not yet
    o.notifyListeners();
    await t.pump();
    expect(find.text('7°'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
