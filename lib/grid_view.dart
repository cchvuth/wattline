import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'bt_stats.dart';
import 'car_actions.dart';
import 'car_panel.dart';
import 'commander.dart';
import 'gauge.dart';
import 'glyphs.dart';
import 'grid.dart';
import 'panda.dart';

/// The Bluetooth grid (lib/grid.dart's model): the widgets the owner
/// arranges, in place of the dash, laid out and looking as the screens'
/// ui/grid.c draws them, in dp. Pages swipe left and right; a long press
/// that stays put, parked, edits them: drag a card onto another to take its
/// place, tap one for its menu, the toolbar under the grid to add one, open
/// the car controls or the settings, or bring the default set back.
class BtGrid extends StatefulWidget {
  const BtGrid({
    super.key,
    required this.obd,
    required this.bt,
    required this.layout,
    required this.onLayout,
    required this.trips,
    required this.press,
    this.bg = 5,
    this.auto = const [1, 2, 3],
    this.onTripSave,
    this.onSettings,
    this.onFields,
    this.onEditing,
  });

  final Panda obd;
  final Commander bt;

  /// The saved layout's text ('' the default set); [onLayout] keeps an edit.
  final String layout;
  final void Function(String text) onLayout;
  final Trips trips;
  final VoidCallback? onTripSave; // a trip reset: kept at once

  /// Presses a car function (the dash's own path: its checks, its snackbar).
  final Future<void> Function(Press) press;

  /// The cards' white over the black, % (0-30).
  final int bg;

  /// The page (1-8, 0 none) it turns to as the car starts driving, parks,
  /// charges (grid.dart [GridSituation]).
  final List<int> auto;
  final VoidCallback? onSettings;

  /// The Commander fields the shown widgets need, on each change.
  final void Function(List<int> fields)? onFields;

  /// The edit mode on or off: the grid stays while it is on.
  final void Function(bool on)? onEditing;

  @override
  State<BtGrid> createState() => BtGridState();
}

// The screens' colours.
const _w70 = Color(0xB3FFFFFF), _w54 = Color(0x8AFFFFFF), _w38 = Color(0x61FFFFFF), _w12 = Color(0x1FFFFFFF);
const _track = Color(0x2EFFFFFF); // a gauge's and a bar's track: white at 18 %, over the card
const _optFill = Color(0xFF2A2A30); // an option button inside a card
const _m3Dialog = Color(0xFF2B2930), _m3OnSurface = Color(0xFFE6E0E9), _m3Primary = Color(0xFFD0BCFF);
const _pickRow = Color(0xFF38363E);
// No bright fills at night: colour on words, thin arcs and edges. The edit
// mode's Done: the accent at 40 % under light blue words.
const _litOpt = Color(0x664EA1FF);

// The phone's floors (the screens' are their px): no text under 11 dp.
const _minText = 11.0, _minCap = 12.0, _minUnit = 11.0;

class _Pick {
  const _Pick(this.word, {this.head = false, this.red = false, this.onTap, this.icon});
  final String word;
  final String? icon; // a button's (kActionIcons), before its word
  final bool head, red;
  final VoidCallback? onTap;
}

class BtGridState extends State<BtGrid> {
  final _pages = PageController();
  final _key = GlobalKey();
  int _page = 0;
  bool _edit = false;
  DateTime _editTouch = DateTime.now();
  Timer? _tick;

  // The drag: the card under the finger, where it was grabbed, the finger (in
  // the grid's own coordinates), and the card it would drop on.
  int? _dragI, _dropI;
  Offset _grab = Offset.zero, _finger = Offset.zero;
  bool _dragOn = false;
  Offset _from = Offset.zero;
  // The drag's finger (followed at the grid's root, so a page turned under
  // it loses nothing), the last one down; held at a screen edge, the page
  // turns (a timer); past the last page, a drop starts a new one.
  int? _dragPointer, _downPointer;
  int _fingers = 0; // (on the grid now: the page automation waits for none)
  Timer? _edgeTimer;
  int _edgeDir = 0;
  bool _dragNewPage = false;
  // The corner handle held: its card, the size nearest the finger, the top-left
  // one (the card's bottom-right then stays still: its rect at the press).
  int? _resizeI, _resizePick;
  bool _resizeTl = false;
  int _pagesNow = 1; // (the pages as last built)
  final _sit = GridSituation(); // what the car is doing: its page as it starts
  int _sitPage = 0, _sitAt = 0; // its page waiting to be shown (1-8; 0 none), since when
  Rect _resizeAnchor = Rect.zero;

  int? _pending; // the button whose press is out
  (String, List<_Pick>)? _picker; // the catalogue's panel: its title and rows

  // Each figure's lowest and highest this session (a 4x2's), kept while the
  // layout is the same (the edit mode, a page turned or a new width keep them).
  final _lo = <int, double>{}, _hi = <int, double>{};
  List<int>? _fieldsSaid;

  // The layout as parsed, cached on its text.
  String? _parsedText;
  List<GridItem> _items = const [];

  bool get editing => _edit;

  @override
  void initState() {
    super.initState();
    // The clock's minute, and the edit mode's end a minute after the last touch.
    _tick = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      if (_edit && DateTime.now().difference(_editTouch) > const Duration(minutes: 1)) _setEdit(false);
      setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _edgeTimer?.cancel();
    _pages.dispose();
    if (_edit) widget.onEditing?.call(false); // (gone while editing: the dash may come back)
    super.dispose();
  }

  void _setEdit(bool on) {
    if (on == _edit) return;
    setState(() {
      _edit = on;
      _undo = null; // (an edit's own changes only)
      _editTouch = DateTime.now();
      _picker = null;
      _dragI = _dropI = _resizeI = _resizePick = null;
      _dragOn = false;
    });
    _edgeTimer?.cancel(); // (no page turned for a drag that ended with it)
    _edgeTimer = null;
    widget.onEditing?.call(on);
  }

  /// The edit mode: a long press that stays put, not on the move.
  void _long() {
    if (_edit) return;
    final v = btStatsEval(widget.obd)[bsSpeed];
    if (!v.isNaN && v > 3) return;
    _setEdit(true);
  }

  /// The layout before the edit mode's last change (the toolbar's Undo, once).
  String? _undo;

  void _commit(List<GridItem> l) => _change(gridText(l));

  void _change(String text) {
    if (text == widget.layout) return; // (no change: Undo as it was)
    _undo = widget.layout;
    widget.onLayout(text);
  }

  /// Kept if the grid still has room (every widget on a page, the text the
  /// settings' line), else as it was and said.
  /// [fix]: the widget the edit just placed or resized (it keeps its place;
  /// the others make room, or keep theirs when it shrinks).
  void _commitChecked(List<GridItem> l, {int fix = -1}) => gridRoom(l, _cols, fix: fix) ? _commit(l) : _full();

  List<GridItem> _copy() => [for (final g in _items) g.copy()];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final geom = GridGeom(box.maxWidth, box.maxHeight, editing: _edit);
        final parse = '${geom.cols}|${widget.layout}'; // (the default set by width)
        if (parse != _parsedText) {
          _parsedText = parse;
          _items = gridLoad(widget.layout, geom.cols);
        }
        final (places, pages) = gridPack(_items, geom.cols);
        _pagesNow = pages;
        if (_page >= pages) _page = pages - 1;
        final fields = gridFields(_items, places, _page);
        if (_fieldsSaid == null || !_listEq(fields, _fieldsSaid!)) {
          _fieldsSaid = fields;
          widget.onFields?.call(fields);
        }
        final g = _G(context, geom, widget, btStatsEval(widget.obd));
        // The page for what the car is doing, as it starts doing it; left to
        // the driver in between, never under a finger or while editing.
        // It waits (10 s at most) for no finger; dropped as the driver turns a
        // page, or in the edit mode.
        final now = DateTime.now().millisecondsSinceEpoch;
        final sit = _sit.feed(g.gs, btCar(widget.obd).live, now);
        if (sit != null) {
          _sitPage = widget.auto[sit];
          _sitAt = now;
        }
        if (_sitPage > 0 && (_edit || now - _sitAt > 10000)) _sitPage = 0;
        if (_sitPage > 0 && _dragI == null && _resizeI == null && _fingers == 0) {
          final want = _sitPage;
          _sitPage = 0;
          if (want <= pages && want - 1 != _page) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _pages.hasClients && want - 1 < _pagesNow) _pages.jumpToPage(want - 1);
            });
          }
        }
        // The figures' session lows and highs, on every page (only the one
        // shown is built), by the figure (a trip's tap or a move keeps them).
        for (var i = 0; i < _items.length; i++) {
          if (_items[i].type != GwType.stat) continue;
          final k = _items[i].arg[0], v = g.gs[k];
          if (v.isNaN) continue;
          _lo[k] = min(_lo[k] ?? v, v);
          _hi[k] = max(_hi[k] ?? v, v);
        }
        return Listener(
          // (any touch while editing holds the edit mode a minute more)
          onPointerDown: (e) {
            _editTouch = DateTime.now();
            _downPointer = e.pointer;
            _fingers++;
            _sitPage = 0; // (a finger on the grid: the driver's page, the automation's waiting one dropped)
          },
          onPointerMove: (e) {
            if (_dragOn && e.pointer == _dragPointer) _dragMove(g, e.position, pages);
          },
          onPointerUp: (e) {
            _fingers = max(0, _fingers - 1);
            if (_dragOn && e.pointer == _dragPointer) _dragEnd(g);
          },
          onPointerCancel: (e) {
            _fingers = max(0, _fingers - 1);
            if (_dragOn && e.pointer == _dragPointer) _dragEnd(g, cut: true); // (the system took it: no drop)
            if (_resizeI != null) setState(() => _resizeI = _resizePick = null); // (nor a size)
          },
          child: Stack(key: _key, children: [
            PageView.builder(
              controller: _pages,
              physics: _edit ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
              onPageChanged: (p) => setState(() {
                _page = p;
                _sitPage = 0; // (the driver's page: the automation's waiting one dropped; its own jump has none left)
              }),
              itemCount: pages,
              itemBuilder: (context, p) => Stack(clipBehavior: Clip.none, children: [
                // Off the cards: a long press starts the edit mode; while
                // editing, a swipe turns the page (a finger on a card drags it).
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPress: _long,
                    onHorizontalDragEnd: _edit
                        ? (d) {
                            final v = d.primaryVelocity ?? 0;
                            if (v < -100 && _page + 1 < pages) _pages.jumpToPage(_page + 1);
                            if (v > 100 && _page > 0) _pages.jumpToPage(_page - 1);
                          }
                        : null,
                  ),
                ),
                // Keyed, and the one being dragged kept in its place unseen:
                // its gesture lives on to the drop.
                // (the one being resized over the others: keyed, it keeps its gesture)
                for (var i = 0; i < _items.length; i++)
                  if (places[i].page == p && i != _resizeI) _card(g, i, places[i]),
                if (_resizeI case final r? when r < _items.length && places[r].page == p) _card(g, r, places[r]),
              ]),
            ),
            // The card being dragged, over everything, under the finger.
            if (_dragOn && _dragI != null)
              IgnorePointer(child: Stack(children: [_card(g, _dragI!, places[_dragI!], at: _finger - _grab)])),
            // The page dots (none while editing: the toolbar's place).
            if (pages > 1 && !_edit) ..._dots(geom, pages),
            if (_edit) _toolbar(g),
            if (_picker case (final title, final rows)) _pickerPanel(g, title, rows),
          ]),
        );
      });

  static bool _listEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// 6 dp, the page shown a 16 dp pill, 12 apart, in the middle of the
  /// foot's margin (clear of the cards and the screen's edge).
  List<Widget> _dots(GridGeom geom, int pages) {
    const d = 6.0, pill = 16.0, gap = 12.0;
    var x = (geom.width - ((pages - 1) * (d + gap) + pill)) / 2;
    final left = <double>[];
    for (var k = 0; k < pages; k++) {
      left.add(x);
      x += (k == _page ? pill : d) + gap;
    }
    return [
      for (var k = 0; k < pages; k++)
        Positioned(
          left: left[k],
          top: geom.height - geom.yb / 2 - d / 2,
          width: k == _page ? pill : d,
          height: d,
          child: DecoratedBox(
              decoration: BoxDecoration(
                  color: k == _page ? Colors.white : _w38, borderRadius: BorderRadius.circular(d / 2))),
        ),
    ];
  }

  // ---- a card

  Offset _local(Offset global) =>
      (_key.currentContext?.findRenderObject() as RenderBox?)?.globalToLocal(global) ?? global;

  Rect _rect(GridGeom geom, GridPlace p) => Rect.fromLTWH(geom.x0 + p.col * (geom.cw + GridGeom.gap),
      geom.y0 + p.row * (geom.ch + GridGeom.gap), p.w * geom.cw + (p.w - 1) * GridGeom.gap,
      p.h * geom.ch + (p.h - 1) * GridGeom.gap);

  Widget _card(_G g, int i, GridPlace p, {Offset? at}) {
    final item = _items[i];
    final resizing = _resizeI == i && _resizePick != null;
    if (resizing) { // (the size nearest the finger, live; from the top-left: its bottom-right kept still)
      final (zw, zh) = item.type.sizes[_resizePick!];
      final w = min(zw, g.geom.cols);
      p = _resizeTl
          ? (page: p.page, col: max(0, p.col + p.w - w), row: max(0, p.row + p.h - zh), w: w, h: zh)
          : (page: p.page, col: p.col, row: p.row, w: w, h: zh);
    }
    final r = _rect(g.geom, p);
    final w = r.width, h = r.height;
    final act = item.type == GwType.act;
    final lifted = at != null;
    final base = act ? g.ctlFill : g.cardFill;
    // (being resized: opaque over the cards it grows over)
    final fill = lifted ? const Color(0x33FFFFFF) : resizing ? Color.alphaBlend(base, Colors.black) : base;
    // Its edge: the edit mode's outline (the accent on the card dragged and
    // the one it would drop on); a button's press out, the accent; a
    // button's hairline; none.
    final edge = _edit && (i == _dropI || lifted || resizing)
        ? Border.all(color: kAccent, width: 2)
        : _edit
            ? Border.all(color: _w38, width: 1.5)
            : act && _pending == i
                ? Border.all(color: kAccent, width: 2)
                : act
                    ? Border.all(color: _w12, width: 1)
                    : null;
    final radius = BorderRadius.circular(g.ch * 0.12);
    Widget body = SizedBox(width: w, height: h, child: Stack(clipBehavior: Clip.none, children: _content(g, i, p, w, h)));
    if (_edit) { // (its options: the menu too); a corner handle to resize it
      body = Stack(children: [
        IgnorePointer(child: body),
        if (item.type.sizes.length > 1 && !lifted) ...[_handle(g, i, r), _handle(g, i, r, tl: true)],
        if (_items.length > 1 && !lifted) _removeBtn(g, i), // (none left would be the default set again)
      ]);
    }
    Widget c = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: radius,
        border: edge,
        boxShadow: lifted ? [BoxShadow(color: const Color(0xB3000000), blurRadius: g.ch * 0.2)] : null,
      ),
      child: _edit
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _editTouch = DateTime.now();
                _menu(i);
              },
              // (the drag then followed at the grid's root: see build; grabbed where the finger went down)
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (d) => _dragStart(g, i, r, d.globalPosition),
              child: body,
            )
          : Material(
              type: MaterialType.transparency,
              child: Builder(
                builder: (ctx) => InkWell(
                  borderRadius: radius,
                  highlightColor: const Color(0x30FFFFFF),
                  splashColor: Colors.transparent,
                  onTap: () => _tap(i, ctx),
                  onLongPress: _long,
                  child: body,
                ),
              ),
            ),
    );
    // (always an Opacity: the card in its place keeps its widgets while lifted)
    c = Opacity(opacity: lifted ? 0.9 : _dragOn && i == _dragI ? 0 : 1, child: c);
    final o = at ?? r.topLeft;
    return Positioned(key: lifted ? null : ValueKey('card$i'), left: o.dx, top: o.dy, width: w, height: h, child: c);
  }

  // ---- drag and drop: a card follows the finger once it has moved a little,
  // over every page; dropped, it takes the cells under its corner (the nearest
  // cell, kept inside the grid) on the page shown, and whatever is there makes
  // room (onto a widget of its size at that place, the two swap places); held
  // at a screen edge, the page turns; past the last page, a new one.

  void _dragStart(_G g, int i, Rect r, Offset global) {
    final p = _local(global);
    _editTouch = DateTime.now();
    setState(() {
      _dragI = i;
      _dragOn = true;
      _dragPointer = _downPointer;
      _dragNewPage = false;
      _edgeDir = 0;
      _from = p;
      _finger = p;
      _grab = p - r.topLeft;
      _dropI = null;
    });
  }

  /// The cells a card [w] x [h] grabbed at [_grab] lands on, let go at [p]:
  /// its corner's nearest cell, kept inside the grid.
  (int, int) _landing(GridGeom geom, Offset p, int w, int h) => (
        ((p.dx - _grab.dx - geom.x0) / (geom.cw + GridGeom.gap)).round().clamp(0, geom.cols - w),
        ((p.dy - _grab.dy - geom.y0) / (geom.ch + GridGeom.gap)).round().clamp(0, kGridRows - h),
      );

  void _dragMove(_G g, Offset global, int pages) {
    final i = _dragI;
    if (i == null) return;
    final p = _local(global);
    final (places, _) = gridPack(_items, g.geom.cols);
    // The widget at the cells it would land on: outlined.
    final (dc, dr) = _landing(g.geom, p, places[i].w, places[i].h);
    int? drop;
    for (var j = 0; j < _items.length && !_dragNewPage; j++) {
      final q = places[j];
      if (j != i && q.page == _page && q.col < dc + places[i].w && dc < q.col + q.w && q.row < dr + places[i].h && dr < q.row + q.h) {
        drop = j;
      }
    }
    // Held at the screen's left or right edge (0.6 s): the page before or
    // after turns under it, again while held; past the last, a new page.
    final wid = g.geom.width, dir = p.dx < wid * 0.06 ? -1 : p.dx > wid * 0.94 ? 1 : 0;
    if (dir != _edgeDir) {
      _edgeDir = dir;
      _dragNewPage = false;
      _edgeTimer?.cancel();
      _edgeTimer = dir == 0
          ? null
          : Timer.periodic(const Duration(milliseconds: 600), (_) {
              if (!mounted || !_dragOn) return;
              final (_, n) = gridPack(_items, GridGeom(wid, g.geom.height).cols);
              setState(() {
                if (_edgeDir < 0 && _page > 0) {
                  _dragNewPage = false;
                  _pages.jumpToPage(_page - 1);
                } else if (_edgeDir > 0 && _page + 1 < n) {
                  _pages.jumpToPage(_page + 1);
                } else if (_edgeDir > 0 && n < kGridPages) {
                  _dragNewPage = true; // (dropped now: a page of its own)
                }
              });
            });
    }
    setState(() {
      _finger = p;
      _dropI = drop;
    });
  }

  /// Dropped: at the cells under the card as let go (its corner to the
  /// nearest cell, kept inside the grid), on the page shown or, held past the
  /// last, a new one; whatever is there makes room; onto a widget of its size
  /// at that place, the two swap places. [cut]: the system took the touch, no
  /// drop.
  void _dragEnd(_G g, {bool cut = false}) {
    final i = _dragI;
    _edgeTimer?.cancel();
    _edgeTimer = null;
    if (i == null) return;
    final p = _finger, moved = (p - _from).distance > g.ch * 0.15, newPage = _dragNewPage;
    setState(() {
      _dragI = _dropI = _dragPointer = null;
      _dragOn = _dragNewPage = false;
      _edgeDir = 0;
    });
    if (!moved || cut || !_edit) return; // (a drag cut short, or the edit mode gone: the card back in its place)
    final geom = g.geom;
    final (places, pages) = gridPack(_items, geom.cols);
    final w = places[i].w, h = places[i].h;
    // (a new page: from its top-left corner, and shown)
    final (c, r) = newPage ? (0, 0) : _landing(geom, p, w, h);
    final npg = newPage ? pages : _page;
    if (newPage) { // (shown once it is there)
      _page = npg;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pages.hasClients && npg < _pagesNow) _pages.jumpToPage(npg);
      });
    }
    final l = _copy();
    for (var j = 0; j < l.length; j++) { // onto a widget of its size, at its place: the two swap places
      final q = places[j];
      if (j != i && q.page == npg && q.col == c && q.row == r && q.w == w && q.h == h) {
        l[j]
          ..page = l[i].page
          ..col = l[i].col
          ..row = l[i].row;
        break;
      }
    }
    l[i]
      ..page = npg
      ..col = c
      ..row = r;
    _commitChecked(l, fix: i);
  }

  // ---- the corner handle: dragged, the card takes the size nearest the
  // finger (from its top-left), live; lifted, that size is kept (if the grid
  // has room). Its press is no tap and no drag of the card.

  /// [tl]: the top-left handle (the card's bottom-right stays still).
  /// The edit mode's remove button at a card's top-right corner: a dark disc
  /// with a cross (no bright fill at night); the widget gone at once, Undo
  /// brings it back.
  Widget _removeBtn(_G g, int i) {
    final d = max(g.ch * 0.22, 26.0), m = g.ch * 0.05;
    return Positioned(
      top: m,
      right: m,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _editTouch = DateTime.now();
          if (_items.length > 1) _commit(_copy()..removeAt(i));
        },
        child: Container(
          width: d,
          height: d,
          decoration: BoxDecoration(color: _pickRow, shape: BoxShape.circle, border: Border.all(color: _w38)),
          child: Icon(Icons.close, size: d * 0.62, color: Colors.white),
        ),
      ),
    );
  }

  Widget _handle(_G g, int i, Rect r, {bool tl = false}) {
    final hs = max(g.ch * 0.3, 36.0);
    void pick(Offset global) {
      final p = _local(global), geom = g.geom, item = _items[i], a = _resizeAnchor;
      final dw = ((tl ? a.right - p.dx : p.dx - r.left) + GridGeom.gap) / (geom.cw + GridGeom.gap);
      final dh = ((tl ? a.bottom - p.dy : p.dy - r.top) + GridGeom.gap) / (geom.ch + GridGeom.gap);
      var best = double.infinity, k = item.size;
      for (var j = 0; j < item.type.sizes.length; j++) { // (the smaller on a tie; never wider than the columns)
        final (zw, zh) = item.type.sizes[j];
        final d = (zw - dw).abs() + (zh - dh).abs() + zw * zh * 0.001;
        if (zw <= geom.cols && d < best) (best, k) = (d, j);
      }
      _editTouch = DateTime.now();
      if (k != _resizePick) setState(() => _resizePick = k);
    }

    void done(bool keep) {
      final k = _resizePick;
      if (!mounted) return;
      setState(() => _resizeI = _resizePick = null);
      if (!keep || k == null || !_edit) return; // (as it was; the edit mode gone meanwhile)
      if (k == _items[i].size) return _menu(i); // (no size change: a tap on the corner, the widget's menu)
      final l = _copy(), it = l[i], cols = g.geom.cols;
      if (tl) { // (its bottom-right where it was)
        final (ow, oh) = it.wh;
        final (nw, nh) = it.type.sizes[k];
        final int c = it.col + (ow < cols ? ow : cols) - (nw < cols ? nw : cols), r = it.row + oh - nh;
        it
          ..col = max(0, c)
          ..row = max(0, r);
      }
      it.size = k;
      _commitChecked(l, fix: i); // (it keeps its place: the others make room, or keep theirs)
    }

    return Positioned(
      right: tl ? null : 0,
      bottom: tl ? null : 0,
      left: tl ? 0 : null,
      top: tl ? 0 : null,
      width: hs,
      height: hs,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _menu(i), // (the handles cover much of a 1x1: a tap there is still the menu)
        onPanStart: (d) {
          setState(() {
            _resizeI = i;
            _resizePick = _items[i].size;
            _resizeTl = tl;
            _resizeAnchor = r;
          });
          pick(d.globalPosition);
        },
        onPanUpdate: (d) => pick(d.globalPosition),
        onPanEnd: (_) => done(true),
        onPanCancel: () => done(false),
        // the card's own corner drawn thick in the accent, over its edit edge
        child: CustomPaint(painter: _CornerPainter(g.ch * 0.12, max(g.ch * 0.035, 3.0), tl: tl)),
      ),
    );
  }

  // ---- taps

  Future<void> _pressFrom(int i, Press p) async {
    setState(() => _pending = i);
    try {
      await widget.press(p);
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  void _tap(int i, BuildContext ctx) {
    final g = _items[i];
    switch (g.type) {
      case GwType.act: // its choice in a menu over the card, a risky one asked
        runCarAction(ctx, kCarActions[g.arg[0]], (p) => _pressFrom(i, p));
      case GwType.links:
        widget.onSettings?.call();
      case GwType.trip: // the next period (kept)
        final l = _copy();
        l[i].arg[0] = (l[i].arg[0] + 1) % 4;
        widget.onLayout(gridText(l)); // (no edit's change: nothing to undo)
      default:
    }
  }

  /// An option button inside a card: a 2x2 button's choice, the media's controls.
  Future<void> _option(int i, int j) async {
    final g = _items[i];
    if (g.type == GwType.act) {
      final a = kCarActions[g.arg[0]], p = a.press(j);
      if (a.confirm) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(p.label),
            content: const Text('Press it on the car now?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Press')),
            ],
          ),
        );
        if (ok != true) return;
      }
      await _pressFrom(i, p);
    } else if (g.type == GwType.media) {
      final k = actFind('Media', _mediaCtl[j].$1);
      if (k >= 0) await _pressFrom(i, kCarActions[k].press(0));
    }
  }

  static const _mediaCtl = [('Previous Song', 'Previous'), ('Play/Pause/Mute', 'Play / Pause'), ('Next song', 'Next')];

  // ---- the edit mode's menus and the catalogue

  void _menu(int i) {
    final g = _items[i];
    final rows = <_Pick>[
      for (var z = 0; z < g.type.sizes.length; z++)
        _Pick('${z == g.size ? '• ' : '   '}${g.type.sizes[z].$1}x${g.type.sizes[z].$2}', onTap: () {
          final l = _copy();
          l[i].size = z;
          _commitChecked(l, fix: i);
        }),
      if (g.type == GwType.stat || g.type == GwType.act)
        _Pick('Show another', onTap: () => _pickGroup(g.type, change: i, slot: 0)),
      if (g.type == GwType.combo)
        for (var k = 0; k < 3; k++)
          _Pick('Figure ${k + 1}: ${kBtStats[g.arg[k]].name}', onTap: () => _pickGroup(GwType.combo, change: i, slot: k)),
      if (g.type == GwType.trip && (g.arg[0] == tripA || g.arg[0] == tripB))
        _Pick('Reset', onTap: () {
          widget.trips.reset(g.arg[0]);
          widget.onTripSave?.call();
        }),
      if (i > 0)
        _Pick('Move earlier', onTap: () => _swapPlaces(i, i - 1)),
      if (i + 1 < _items.length) _Pick('Move later', onTap: () => _swapPlaces(i, i + 1)),
      // (none left would be the default set again)
      if (_items.length > 1) _Pick('Remove', red: true, onTap: () => _commit(_copy()..removeAt(i))),
    ];
    _show(
        g.type == GwType.stat
            ? kBtStats[g.arg[0]].name
            : g.type == GwType.act
                ? kCarActions[g.arg[0]].name
                : g.type.name,
        rows);
  }

  /// Its place and its list neighbour's swapped; it keeps the new one.
  void _swapPlaces(int i, int j) {
    final l = _copy(), a = l[i], b = l[j];
    final (pg, c, r) = (a.page, a.col, a.row);
    a
      ..page = b.page
      ..col = b.col
      ..row = b.row;
    b
      ..page = pg
      ..col = c
      ..row = r;
    _commitChecked(l, fix: i);
  }

  void _show(String title, List<_Pick> rows) => setState(() => _picker = (title, rows));

  int get _cols => GridGeom(context.size?.width ?? 823, context.size?.height ?? 384).cols;

  /// Adds [g] or changes widget [change] to it, if the grid still has room.
  void _put(GridItem g, {int? change}) {
    final l = _copy();
    if (change != null) {
      l[change] = g;
    } else {
      if (l.length >= kGridMax) return _full();
      l.add(g // (on the page shown, where it first fits)
        ..page = _page
        ..col = -1
        ..row = -1);
    }
    _commitChecked(l);
  }

  void _full() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          content: const Text('The grid is full: remove a widget first'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );

  /// For a figure or a button: its group first.
  void _pickGroup(GwType t, {int? change, int slot = 0}) {
    if (t.statArgs) {
      _show('Figures', [
        for (var gr = 0; gr < kBtGroups.length; gr++)
          _Pick(kBtGroups[gr], onTap: () => _pickInGroup(t, gr, change: change, slot: slot)),
      ]);
    } else {
      final groups = {for (final a in kCarActions) a.group}.toList();
      _show('Buttons', [
        for (final gr in groups) _Pick(actGroup(gr), onTap: () => _pickActs(gr, change: change)),
      ]);
    }
  }

  void _pickInGroup(GwType t, int group, {int? change, int slot = 0}) => _show(kBtGroups[group], [
        for (var s = 0; s < kBtStats.length; s++)
          if (kBtStats[s].group == group)
            _Pick(kBtStats[s].name, onTap: () {
              if (change != null) {
                final g = _items[change].copy();
                g.arg[g.type == GwType.combo ? slot : 0] = s;
                _put(g, change: change);
              } else {
                // a figure: 2x1 at first (by its size, not its place in the list)
                _put(GridItem(GwType.stat, GwType.stat.sizes.indexOf((2, 1)), [s, -1, -1]));
              }
            }),
      ]);

  void _pickActs(String group, {int? change}) => _show(actGroup(group), [
        for (var k = 0; k < kCarActions.length; k++)
          if (kCarActions[k].group == group)
            _Pick(kCarActions[k].name, icon: kCarActions[k].icon, onTap: () {
              if (change != null) {
                final g = _items[change].copy();
                g.arg[0] = k;
                _put(g, change: change);
              } else {
                _put(GridItem(GwType.act, 0, [k, -1, -1]));
              }
            }),
      ]);

  /// The catalogue by group: each figure group's heading, its special
  /// widgets, then its figures; the car's buttons last.
  void _add() {
    const groups = [
      (bgBattery, [GwType.battery]), (bgEnergy, [GwType.power]), (bgDrive, [GwType.speed, GwType.trip]),
      (bgRoute, [GwType.nav]), (bgMedia, [GwType.media]), (bgClimate, <GwType>[]), (bgAssist, <GwType>[]),
      (bgBody, [GwType.warn]), (bgWheels, [GwType.tyres]), (bgCar, [GwType.clock, GwType.links, GwType.combo]),
    ];
    _show('Add a widget', [
      for (final (gr, types) in groups) ...[
        _Pick(kBtGroups[gr], head: true),
        for (final t in types)
          _Pick(t.name, onTap: () {
            final g = GridItem(t);
            if (t == GwType.combo) g.arg.setAll(0, [bsOutside, bsCabin, bsLvV]);
            if (t == GwType.trip) g.arg[0] = tripToday;
            _put(g);
          }),
        _Pick('Figures…', onTap: () => _pickInGroup(GwType.stat, gr)),
      ],
      const _Pick('Car controls', head: true),
      _Pick('Buttons…', onTap: () => _pickGroup(GwType.act)),
    ]);
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Restore the default widgets?'), children: [
        SimpleDialogOption(onPressed: () => Navigator.pop(c, true), child: const Text('Restore the default widgets')),
        SimpleDialogOption(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
      ]),
    );
    if (ok == true) _change('');
  }

  /// The edit mode's buttons, in the strip under the grid, each about 1.6
  /// cells wide.
  Widget _toolbar(_G g) {
    final geom = g.geom, bh = geom.bar;
    final bw = min(geom.cw * 1.6, (geom.width - 2 * geom.x0) / 6.4), w = 6 * bw + 5 * GridGeom.gap;
    final buttons = [
      ('Add widget', _add),
      ('Undo', () {
        final u = _undo;
        if (u == null) return;
        setState(() => _undo = null);
        widget.onLayout(u);
      }),
      ('Car controls', () {
        _setEdit(false);
        Navigator.push(context, MaterialPageRoute(builder: (_) => CarPanel(bt: widget.bt, obd: widget.obd)));
      }),
      ('Default set', _reset),
      ('Settings', () {
        _setEdit(false);
        widget.onSettings?.call();
      }),
      ('Done', () => _setEdit(false)),
    ];
    return Positioned(
      left: (geom.width - w) / 2,
      top: geom.height - bh - geom.yb,
      width: w,
      height: bh,
      child: Row(spacing: GridGeom.gap, children: [
        for (var k = 0; k < 6; k++)
          SizedBox(
            width: bw,
            height: bh,
            child: Material(
              color: k == 5 ? _litOpt : _m3Dialog,
              borderRadius: BorderRadius.circular(bh / 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(bh / 2),
                onTap: () {
                  _editTouch = DateTime.now();
                  buttons[k].$2();
                },
                child: Center(
                    child: Text(buttons[k].$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        // (Undo dim while there is nothing to undo)
                        style: g.style(g.fs(0.13, _minCap), FontWeight.w500,
                            k == 5 ? kLit : k == 1 && _undo == null ? _w38 : _m3OnSurface))),
              ),
            ),
          ),
      ]),
    );
  }

  /// The catalogue's picker: a panel over the grid, in the grid's units. Each
  /// heading starts a group, a column of its own; a list with no headings
  /// flows in cells. A tap off the rows closes it.
  Widget _pickerPanel(_G g, String title, List<_Pick> rows) {
    final geom = g.geom, pad = g.ch * 0.16;
    final row = max(g.ch * 0.3, min(48.0, g.ch * 0.45)); // a finger's size
    final gap = GridGeom.gap * 2, inner = geom.width - 2 * geom.x0 - 2 * pad;
    final heads = rows.isNotEmpty && rows.first.head;
    // The phone is short: the catalogue's groups six across where they fit
    // (the screens' 1.5 cells, 140 at least, else).
    final six = (inner - 5 * gap) / 6;
    final colw = heads && six >= 112 ? min(max(geom.cw * 1.5, 140.0), six) : max(geom.cw * 1.5, 140.0);
    Widget cell(_Pick r) => SizedBox(
          width: colw,
          height: r.head ? row * 0.8 : row,
          child: Material(
            color: r.head ? Colors.transparent : _pickRow,
            borderRadius: BorderRadius.circular(row * 0.25),
            child: InkWell(
              borderRadius: BorderRadius.circular(row * 0.25),
              onTap: r.head
                  ? null
                  : () {
                      setState(() => _picker = null);
                      _editTouch = DateTime.now();
                      r.onTap?.call();
                    },
              child: Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: EdgeInsets.only(left: row * 0.3, right: row * 0.2),
                  child: Row(children: [
                    if (r.icon != null) ...[
                      ActionIcon(r.icon!, size: row * 0.45, color: _m3OnSurface),
                      SizedBox(width: row * 0.25),
                    ],
                    Expanded(
                      child: Text(r.word,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: r.head
                              ? g.style(g.fs(0.13, _minCap), FontWeight.w500, _m3Primary)
                              : g.style(g.fs(0.17, 14), FontWeight.w400, r.red ? kAlert : _m3OnSurface)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
    final cells = <Widget>[];
    if (heads) {
      List<Widget>? col;
      for (final r in rows) {
        if (r.head) {
          col = [];
          cells.add(SizedBox(
              width: colw,
              child: Column(mainAxisSize: MainAxisSize.min, spacing: GridGeom.gap * 0.6, children: col)));
        }
        col!.add(cell(r));
      }
    } else {
      cells.addAll(rows.map(cell));
    }
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _picker = null),
        child: ColoredBox(
          color: const Color(0xB0000000),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: geom.x0, vertical: geom.y0),
            child: Center(
              child: GestureDetector(
                onTap: () {}, // a tap on it, off its rows, keeps it open
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(color: _m3Dialog, borderRadius: BorderRadius.circular(g.ch * 0.12)),
                  padding: EdgeInsets.fromLTRB(pad, pad * 0.8, pad, pad * 0.5),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: g.style(g.fs(0.2, 14), FontWeight.w400, _m3OnSurface)),
                    SizedBox(height: pad * 0.5),
                    Flexible(
                      child: Scrollbar(
                        thumbVisibility: true, // (more below: the bar says so)
                        child: NotificationListener<ScrollNotification>(
                          onNotification: (_) {
                            _editTouch = DateTime.now(); // (the edit mode in use)
                            return false;
                          },
                          child: SingleChildScrollView(
                            child: Wrap(spacing: gap, runSpacing: gap, children: cells),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- what each widget shows, by its size

  /// The seats' massage modes as they count now (0 none).
  (int, int) _massage() {
    final o = widget.obd, b = widget.bt; // (the gear and the doors the dash's, as the screens' bridge.c)
    massageEdges(o.gear == 'P', o.doorFL || o.doorFR || o.doorRL || o.doorRR, b.massageLeft, b.massageRight);
    return ((massageNow(0, b.massageLeft) ?? 0) & 0x7F, (massageNow(1, b.massageRight) ?? 0) & 0x7F);
  }

  List<Widget> _content(_G g, int i, GridPlace pl, double w, double h) {
    final item = _items[i], ch = g.ch, pad = g.pad, full = w - 2 * pad;
    final zw = pl.w, zh = pl.h;
    final o = widget.obd;
    final out = <Widget>[];
    void at(Alignment a, double dx, double dy, Widget c) => out.add(_at(a, dx, dy, c));
    final side = min(h, zw >= 2 ? min(w, h) : w) - 2 * pad;
    final beside = w - (2 * g.geom.cw + GridGeom.gap) - 2 * pad;
    switch (item.type) {
      case GwType.stat:
        final st = item.arg[0], s = kBtStats[st], v = g.gs[st];
        // (on / off, open / shut: full when on, green, or open, amber)
        final col = s.flow && v < 0 ? kRegen : s.binary ? (s.unit == BtUnit.open ? kWarn : kRegen) : kAccent;
        final (lo, hi) = s.range ?? (0.0, 0.0);
        if (zw == 1 && zh == 2) { // tall: the label, the figure, a bar up the rest
          at(Alignment.topCenter, 0, pad, g.cap(s.label, width: w - pad, centre: true));
          if (s.range == null) { // (a word: in the middle, big)
            at(Alignment.center, 0, ch * 0.1, g.fig(st, v, 0.48, 0.16, full));
          } else {
            at(Alignment.topCenter, 0, pad + ch * 0.22, g.fig(st, v, 0.48, 0.16, full));
          }
          if (s.range != null) {
            final top = pad + ch * 0.8;
            at(Alignment.bottomCenter, 0, -pad,
                _VBar(width: w * 0.22, height: max(0.0, h - top - pad), lo: lo, hi: hi, flow: s.flow, value: v, color: col));
          }
        } else if (zw == 1) { // the label over the figure
          at(Alignment.topCenter, 0, pad, g.cap(s.label, width: w - pad, centre: true));
          at(Alignment.center, 0, ch * 0.1, g.fig(st, v, 0.48, 0.16, full));
        } else if (zh == 1) { // its name, the figure, a bar
          at(Alignment.topLeft, pad, pad, g.cap(s.name.toUpperCase(), width: full));
          at(Alignment.centerLeft, pad, ch * 0.08, g.fig(st, v, 0.52, 0.17, full));
          if (s.range != null) {
            at(Alignment.bottomCenter, 0, -pad,
                _Bar(width: full, height: ch * 0.06, lo: lo, hi: hi, flow: s.flow, value: v, color: col));
          }
        } else if (zh == 4) { // the square, full height: the gauge alone, big, its figure and its name in it
          final gs4 = min(w, h) - 2 * pad;
          if (s.range != null) {
            out.add(Positioned(
                left: (w - gs4) / 2,
                top: (h - gs4) / 2,
                width: gs4,
                height: gs4,
                child: _Arc(lo: lo, hi: hi, flow: s.flow, value: v, color: col)));
          }
          at(Alignment.center, 0, -gs4 * 0.05, g.fig(st, v, 1.0, 0.3, gs4 * 0.56));
          at(Alignment.topCenter, 0, h / 2 + gs4 * 0.15,
              SizedBox(
                  width: gs4 * 0.6,
                  child: Text(s.name.toUpperCase(),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: g.style(g.fs(0.2, _minCap), FontWeight.w500, _w54))));
        } else { // a gauge; the 4x2 its name, the figure and the session's lowest and highest beside it
          final gx = zw >= 4 ? (2 * g.geom.cw + GridGeom.gap) / 2 : w / 2;
          if (s.range != null) {
            out.add(Positioned(
                left: gx - side / 2,
                top: (h - side) / 2,
                width: side,
                height: side,
                child: _Arc(lo: lo, hi: hi, flow: s.flow, value: v, color: col)));
          }
          if (zw >= 4) {
            final rx = 2 * g.geom.cw + GridGeom.gap + pad, hy = h / 2 - pad - ch * 0.25;
            at(Alignment.topLeft, rx, pad * 1.5,
                SizedBox(
                    width: max(0.0, w - rx - pad),
                    child: Text(s.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: g.style(g.fs(0.18), FontWeight.w400, _w70))));
            at(Alignment.centerLeft, rx, ch * 0.06, g.cap('LOW'));
            at(Alignment.centerLeft, rx, hy, g.cap('HIGH'));
            at(Alignment.centerRight, -pad, ch * 0.06, g.fig(st, _lo[st] ?? double.nan, 0.38, 0.14, beside * 0.62));
            at(Alignment.centerRight, -pad, hy, g.fig(st, _hi[st] ?? double.nan, 0.38, 0.14, beside * 0.62));
            at(Alignment.center, gx - w / 2, -ch * 0.04, g.fig(st, v, 0.5, 0.17, side * 0.56));
          } else { // the caption where the other gauges have theirs
            at(Alignment.center, 0, -ch * 0.06, g.fig(st, v, 0.5, 0.17, side * 0.56));
            at(Alignment.topCenter, 0, h / 2 + ch * 0.3, g.cap(s.name.toUpperCase(), width: side * 0.6, centre: true));
          }
        }
      case GwType.act:
        _act(g, out, i, w, h, zw, zh);
      case GwType.combo:
        final big = zh == 1 ? 0.4 : 0.42;
        final room = zh == 1 ? full / 3 - pad * 0.3 : full * 0.6;
        var f = 1.0; // the three at one size: the smallest any of them needs
        for (var k = 0; k < 3; k++) {
          f = min(f, g.figScale(item.arg[k], g.gs[item.arg[k]], big, big * 0.35, room));
        }
        for (var k = 1; k < 3 && zh == 1; k++) { // the thirds apart
          out.add(Positioned(left: pad + full * k / 3, top: h * 0.28, width: 1, height: h * 0.5, child: const ColoredBox(color: _w12)));
        }
        for (var k = 0; k < 3; k++) {
          final st = item.arg[k];
          final word = st == bsLvV ? 'LV BATT' : kBtStats[st].label; // ("12 V" by a figure in V)
          final fig = g.figAt(st, g.gs[st], big, big * 0.35, f);
          if (zh == 1) { // (the thirds are narrow: no letter spacing)
            final cx = pad + full * (k + 0.5) / 3 - w / 2;
            at(Alignment.topCenter, cx, pad, g.cap(word, width: full / 3 - pad * 0.2, centre: true, spaced: false));
            at(Alignment.center, cx, ch * 0.1, fig);
          } else {
            final y = pad + (h - 2 * pad) * (k + 0.5) / 3 - h / 2;
            at(Alignment.centerLeft, pad, y, g.cap(word, width: full * 0.4));
            at(Alignment.centerRight, -pad, y, fig);
          }
        }
      case GwType.nav:
        _nav(g, out, w, h, zw, zh);
      case GwType.media:
        _media(g, out, i, w, h, zw, zh);
      case GwType.speed:
      case GwType.power:
      case GwType.battery:
        _gauge(g, out, item.type, w, h, zw, zh);
      case GwType.tyres:
        if (zw == 1) {
          var low = double.nan, which = 0;
          for (var k = 0; k < 4; k++) {
            final v = g.gs[bsTyreFl + k];
            if (!v.isNaN && (low.isNaN || v < low)) (low, which) = (v, k);
          }
          const pos = ['TYRES · FL', 'TYRES · FR', 'TYRES · RL', 'TYRES · RR']; // (which one)
          at(Alignment.topCenter, 0, pad, g.cap(low.isNaN ? 'TYRES' : pos[which], width: w - pad, centre: true));
          at(Alignment.center, 0, ch * 0.08, g.fig(bsTyreFl + which, low, 0.46, 0.16, full));
        } else { // the car's outline, a pressure at each wheel
          final cw = w * 0.18, chh = h * 0.62;
          out.add(Positioned(
              left: (w - cw) / 2,
              top: (h - chh) / 2,
              width: cw,
              height: chh,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      border: Border.all(color: _w38, width: 1.5), borderRadius: BorderRadius.circular(cw * 0.3)))));
          final room = (w - w * 0.18) / 2 - pad * 1.2;
          for (var k = 0; k < 4; k++) {
            at(k.isOdd ? Alignment.centerRight : Alignment.centerLeft, k.isOdd ? -pad : pad, (k < 2 ? -1 : 1) * h * 0.22,
                g.fig(bsTyreFl + k, g.gs[bsTyreFl + k], 0.4, 0.14, room));
          }
        }
      case GwType.warn:
        final (words, crit) = gridWarnings(g.gs);
        final n = words.length, shown = zh == 2 ? min(n, 6) : min(n, 1);
        final a = <String>[], b = <String>[];
        for (var k = 0; k < shown; k++) {
          (k < crit ? a : b).add(words[k]);
        }
        // (how many: the 2x1 shows one, the 4x2 six)
        at(Alignment.topLeft, pad, pad, g.cap(n > 1 ? 'WARNINGS · $n' : 'WARNINGS', width: full));
        final size = g.fs(zh == 2 ? 0.22 : 0.2);
        Widget lines(List<String> l, Color c) => Text(l.join('\n'),
            maxLines: zh == 2 ? null : 1,
            overflow: zh == 2 ? null : TextOverflow.ellipsis,
            style: g.style(size, FontWeight.w500, c));
        at(
            Alignment.topLeft,
            pad,
            pad + ch * 0.18,
            SizedBox(
                width: full,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  if (a.isNotEmpty) lines(a, kAlert),
                  if (b.isNotEmpty) lines(b, kWarn),
                ])));
        if (n == 0) {
          out.add(Positioned.fill(
              child: Center(child: Text('No warnings', style: g.style(g.fs(0.2), FontWeight.w400, _w54)))));
        }
      case GwType.clock:
        final now = DateTime.now(), h12 = g.hour12;
        final hh = h12 ? (now.hour % 12 == 0 ? 12 : now.hour % 12) : now.hour;
        final t = '${h12 ? '$hh' : '$hh'.padLeft(2, '0')}:${'${now.minute}'.padLeft(2, '0')}';
        // (fitted to the card; AM / PM after it in 12 hours)
        at(Alignment.center, 0, zw == 1 ? 0 : -ch * 0.1,
            g.run(t, h12 ? (now.hour < 12 ? 'AM' : 'PM') : '', Colors.white, zw == 1 ? 0.36 : 0.5, 0.14, full));
        if (zw > 1) {
          const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
          const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
          at(Alignment.bottomCenter, 0, -pad,
              Text('${wd[now.weekday - 1]} ${now.day} ${mo[now.month - 1]}', style: g.style(g.fs(0.16), FontWeight.w400, _w70)));
        }
      case GwType.links:
        final (bWord, bCol) = _btWord(widget.bt.link);
        if (zw == 1) { // two icons, coloured by their state: no words
          final size = ch * 0.28;
          at(Alignment.center, -w * 0.2, 0, Icon(Icons.wifi, size: size, color: o.wifiLive ? kRegen : _w38));
          at(Alignment.center, w * 0.2, 0, Icon(Icons.bluetooth, size: size, color: bCol == _w54 ? _w38 : bCol));
        } else {
          at(Alignment.centerLeft, pad, -ch * 0.14,
              g.run(o.wifiLive ? 'Wi-Fi: live' : 'Wi-Fi: not connected', '', o.wifiLive ? kRegen : _w54, 0.17, 0.1, full));
          at(Alignment.centerLeft, pad, ch * 0.14, g.run('Bluetooth: ${bWord.toLowerCase()}', '', bCol, 0.17, 0.1, full));
        }
      case GwType.trip:
        _trip(g, out, item, w, h, zw, zh);
    }
    return out;
  }

  /// A button: its icon; under it its state as the car reports it: a dash, grey off and
  /// blue on, or the word of one of more states in blue. The 2x2 with
  /// choices lights the choice's word instead. No fill: nothing bright at
  /// night. Its press out: the card's accent edge.
  void _act(_G g, List<Widget> out, int i, double w, double h, int zw, int zh) {
    final a = kCarActions[_items[i].arg[0]], r = actRuleOf(a), ch = g.ch, pad = g.pad;
    final live = btCar(widget.obd).live, m = _massage(); // (Bluetooth's, as every figure of the grid)
    final opts = zh == 2 && zw >= 2 && a.options.length > 1;
    final on = actAt(a, g.gs, live: live, massage: m); // the choice the car is at
    String word(int j) => a.options[j].$1 ?? '${a.options[j].$2}';
    // On its choice buttons only what differs ("Profile 1".."Profile 4": 1..4).
    final shown = min(a.options.length, 4);
    var cut = 0;
    for (var k = 0; k < word(0).length; k++) {
      if (word(0)[k] != ' ') continue;
      final pre = word(0).substring(0, k + 1);
      if ([for (var j = 0; j < shown; j++) word(j)].every((w) => w.startsWith(pre) && w.length > pre.length)) {
        cut = k + 1;
      } else {
        break;
      }
    }
    // Its icon alone (glyphs.dart kActionIcons, the screens' alike): the name
    // is the car panel's and the picker's, here it never fit. In the middle
    // of what is over its state, or over its choices.
    final hasState = r != null && !(actMulti(r) && opts && a.options.length <= 4);
    final under = r != null && actMulti(r) ? ch * 0.24 : ch * 0.14; // (a word under it takes more than a dash)
    final bh = ch * 0.45;
    var bot = opts ? pad * 1.6 + bh : hasState ? pad * 1.1 + under : pad, top = hasState || opts ? pad : bot;
    if (a.tag.isNotEmpty) { // its tag over it, where others share its icon (a side, a level): small, the icon under it
      final tag = g.cap(a.tag, color: _w70, width: w - pad, centre: true, spaced: false);
      out.add(_at(Alignment.topCenter, 0, pad * 0.8, tag));
      top = pad * 0.8 + g.fs(0.13, _minCap) * 1.25 + pad * 0.2;
      if (!hasState && !opts) bot = pad;
    }
    final d = max(0.0, min(ch * (zh == 2 ? 0.7 : 0.44), h - top - bot));
    out.add(_at(Alignment.topCenter, 0, top + (h - top - bot - d) / 2, ActionIcon(a.icon, size: d, color: Colors.white)));
    if (opts) { // its options as buttons, in one row, big enough for a finger on the move
      final n = min(a.options.length, 4), g8 = pad * 0.6, bw = (w - 2 * pad - (n - 1) * g8) / n;
      for (var j = 0; j < n; j++) {
        out.add(_opt(g, i, j, pad + j * (bw + g8), h - pad - bh, bw, bh, word(j).substring(cut), j == on));
      }
    }
    // Its state, at one place: centred under its icon, a 2x2 with choices
    // just over them.
    final y = -pad * 1.1, dash = max(ch * 0.035, 3.0);
    const align = Alignment.bottomCenter; // (under its icon, centred, at every size)
    const sx = 0.0;
    // Its press out: a small spinner in its state's place, its middle on the
    // dash's, until the answer (made and gone with it: no animation for a
    // button at rest); any button, with a state or none.
    if (_pending == i) {
      final d = ch * 0.16, below = (opts ? pad * 1.6 + ch * 0.45 : pad * 1.1) - (d - dash) / 2;
      out.add(_at(align, sx, -below, SizedBox(width: d, height: d, child: const _Spinner())));
      return;
    }
    // On a 2x2 with choices none (the choice in blue says it), unless the car
    // is at one past the four shown (follow distance 6 or 7): its word over
    // them; never massage's Off there.
    if (r == null || (opts && (a.options.length <= 4 || on < 4))) return;
    if (actMulti(r)) {
      final massage = r.how != ActHow.opt;
      final text = on >= 0 ? word(on) : massage && live ? 'Off' : '';
      out.add(_at(align, sx, (opts ? -(pad * 1.6 + ch * 0.45) : y) + pad * 0.3,
          Text(text, maxLines: 1, style: g.style(g.fs(0.16, _minCap), FontWeight.w500, on >= 0 ? kAccent : _w54))));
    } else {
      final lit = actLit(a, -1, g.gs, live: live, massage: m);
      out.add(_at(
          align,
          sx,
          y,
          Container(
              width: ch * 0.2,
              height: dash,
              decoration: BoxDecoration(color: lit ? kAccent : _w38, borderRadius: BorderRadius.circular(ch)))));
    }
  }

  /// Time to go as a figure ("38 min", "1:05 h"), [after] it in 70 % white
  /// (the arrival), a traffic delay in amber.
  Widget _navTime(_G g, int m, double big, String after, double room) {
    var num = '—', unit = '';
    if (m >= 60) {
      num = '${m ~/ 60}:${'${m % 60}'.padLeft(2, '0')}';
      unit = 'h';
    } else if (m >= 0) {
      num = '$m';
      unit = 'min';
    } else {
      big *= 0.6; // (none: a quiet dash)
    }
    final d = g.gs[bsNavDelay];
    final dl = m >= 0 && !d.isNaN && d >= 1 ? '  +${d.round()}' : '';
    final small = big * 0.35;
    List<_Part> parts(double f) => [
          _Part(num, big * f, _Kind.fig, m >= 0 ? Colors.white : _w38),
          if (unit.isNotEmpty) _Part(unit, small * f, _Kind.unit, _w70),
          if (after.isNotEmpty) _Part(after, big * 0.48 * f, _Kind.regular, _w70),
          if (dl.isNotEmpty) _Part(dl, big * 0.48 * f, _Kind.medium, kWarn),
        ];
    return g.parts(parts(g.fit(parts, room)));
  }

  void _nav(_G g, List<Widget> out, double w, double h, int zw, int zh) {
    // Bluetooth's alone: the destination (field 6), time to go, distance and
    // charge at arrival the Commander pushes.
    final o = widget.obd, pad = g.pad, ch = g.ch;
    final mv = g.gs[btStatFind('nav_min')];
    final trip = !mv.isNaN && mv > 0 && mv < 10000;
    final mins = trip ? mv : 0.0, m = trip ? mins.round() : -1;
    final pv = g.gs[btStatFind('nav_pct')], pct = trip && !pv.isNaN ? pv : null;
    final dest = btText(o, 6);
    final route = dest.isNotEmpty || m >= 0;
    final clock = trip
        ? TimeOfDay.fromDateTime(DateTime.now().add(Duration(seconds: (mins * 60).round())))
            .format(context)
        : '';
    final distV = g.gs[btStatFind('nav_dist')];
    final dist = !trip || distV.isNaN ? '' : '${distV.round()} ${o.kph ? 'km' : 'mi'}';
    final pc = pct == null ? '' : '${pct.round()} %${zh == 2 ? ' at arrival' : ''}';
    final place = dest.isNotEmpty ? dest : route ? 'Route' : 'No route';
    final full = w - 2 * pad;
    if (zh == 2) { // a column: the destination, time to go and the arrival, the distance and the charge left
      out.add(Positioned(
          left: pad,
          top: pad,
          width: full,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: ch * 0.04, children: [
            Text(place,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: g.style(g.fs(0.22), FontWeight.w500, route ? Colors.white : _w38)),
            _navTime(g, m, 0.46, clock.isEmpty ? '' : '  ·  $clock', full),
            Text([dist, pc].where((s) => s.isNotEmpty).join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: g.style(g.fs(0.2), FontWeight.w400, pct != null && pct < 10 ? kWarn : _w70)),
          ])));
      return;
    }
    final wide = zw >= 4;
    out.add(_at(Alignment.topLeft, wide ? w / 2 + pad : pad, pad, _navTime(g, m, wide ? 0.32 : 0.3, '', wide ? w / 2 - 2 * pad : full)));
    out.add(_at(
        wide ? Alignment.topLeft : Alignment.bottomLeft,
        pad,
        wide ? pad : -pad,
        SizedBox(
            width: (wide ? w / 2 : w) - 2 * pad,
            child: Text(place,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: g.style(g.fs(wide ? 0.22 : 0.16), wide ? FontWeight.w500 : FontWeight.w400,
                    !route ? _w38 : wide ? Colors.white : _w70)))));
    if (wide) { // the arrival, the distance, the charge left
      out.add(_at(
          Alignment.bottomLeft,
          w / 2 + pad,
          -pad,
          SizedBox(
              width: w / 2 - 2 * pad,
              child: Text([clock, dist, pc].where((s) => s.isNotEmpty).join('  ·  '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: g.style(g.fs(0.16), FontWeight.w400, _w70)))));
    }
  }

  void _media(_G g, List<Widget> out, int i, double w, double h, int zw, int zh) {
    final o = widget.obd, pad = g.pad, ch = g.ch;
    final t = btText(o, 14), title = t.isNotEmpty ? t : btText(o, 17);
    final s = btText(o, 15), src = s.isNotEmpty ? s : btText(o, 18), artist = btText(o, 13);
    final vv = g.gs[bsVolume], vol = vv.isNaN ? '' : 'Volume ${vv.round()}';
    String join(List<String> l) => l.where((s) => s.isNotEmpty).join('  ·  ');
    final len = g.gs[bsTrackLen], pos = g.gs[bsTrackAt];
    final prog = len > 0 && !pos.isNaN ? 100 * pos / len : 0.0;
    final titleW = Text(title.isNotEmpty ? title : 'Nothing playing',
        maxLines: zh == 2 ? 2 : 1,
        overflow: TextOverflow.ellipsis,
        style: g.style(g.fs(zh == 2 ? 0.26 : 0.22), FontWeight.w500, title.isNotEmpty ? Colors.white : _w38));
    Widget artistW(String text, double width) => SizedBox(
        width: width,
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: g.style(g.fs(zh == 2 ? 0.2 : 0.16), FontWeight.w400, _w70)));
    if (zh == 2) { // the title and the artist stacked; the progress and the controls along the foot
      final bw = (w - 4 * pad) / 3, bh = ch * 0.45;
      out.add(Positioned(
          left: pad,
          top: pad,
          width: w - 2 * pad,
          height: h * 0.55,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: ch * 0.04, children: [
            Flexible(child: titleW),
            artistW(join([artist, src, vol]), w - 2 * pad),
          ])));
      out.add(_at(Alignment.bottomCenter, 0, -(pad * 2 + bh),
          _Bar(width: w - 2 * pad, height: ch * 0.05, lo: 0, hi: 100, value: prog, color: kAccent)));
      for (var j = 0; j < 3; j++) {
        if (actFind('Media', _mediaCtl[j].$1) >= 0) {
          // (icons, as the car's own controls: previous, play / pause, next)
          final sz = bh * 0.4;
          final icon = switch (j) {
            0 => Icon(Icons.skip_previous, size: sz, color: Colors.white),
            1 => Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.play_arrow, size: sz, color: Colors.white),
                Icon(Icons.pause, size: sz, color: Colors.white),
              ]),
            _ => Icon(Icons.skip_next, size: sz, color: Colors.white),
          };
          out.add(_opt(g, i, j, pad + j * (bw + pad), h - pad - bh, bw, bh, _mediaCtl[j].$2, false, icon: icon));
        }
      }
    } else if (zw >= 4) { // the title left; the artist, the progress and the source right
      out.add(_at(Alignment.centerLeft, pad, 0, SizedBox(width: w / 2 - 2 * pad, child: titleW)));
      out.add(_at(Alignment.topLeft, w / 2 + pad, pad, artistW(artist, w / 2 - 2 * pad)));
      out.add(_at(Alignment.bottomLeft, w / 2 + pad, -pad,
          SizedBox(
              width: w / 2 - 2 * pad,
              child: Text(join([src, vol]),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: g.style(g.fs(0.16), FontWeight.w400, _w70)))));
      out.add(_at(Alignment.centerLeft, w / 2 + pad, 0,
          _Bar(width: w / 2 - 2 * pad, height: ch * 0.05, lo: 0, hi: 100, value: prog, color: kAccent)));
    } else {
      out.add(_at(Alignment.topLeft, pad, pad, SizedBox(width: w - 2 * pad, child: titleW)));
      out.add(_at(Alignment.bottomLeft, pad, -pad, artistW(artist, w - 2 * pad)));
    }
  }

  void _gauge(_G g, List<Widget> out, GwType t, double w, double h, int zw, int zh) {
    final o = widget.obd, pad = g.pad, ch = g.ch, cw = g.geom.cw;
    final sq = zw >= 2 ? min(2 * cw + GridGeom.gap, h) : w, gx = zw >= 4 ? (2 * cw + GridGeom.gap) / 2 : w / 2;
    final full = w - 2 * pad, beside = w - (2 * cw + GridGeom.gap) - 2 * pad;
    final tall = zh == 4, side4 = min(w, h) - 2 * pad; // (the square: the gauge alone)
    final thin = zw == 1 && zh == 2; // (tall: the figure, its word, a bar up the rest)
    final room = tall ? side4 * 0.56 : thin ? full : zh == 2 ? (sq - 2 * pad) * 0.56 : full;
    final wordStyle = g.style(g.fs(tall ? 0.24 : 0.15), FontWeight.w400, _w54);
    double arcV = double.nan;
    var arcC = kAccent;
    late Widget fig, word;
    List<(String, int)> sides = const [];
    switch (t) {
      case GwType.speed:
        var v = g.gs[bsSpeed];
        // (Bluetooth's alone, as every figure of the grid)
        final lim = g.gs[bsSpeedLimit];
        final over = !v.isNaN && !lim.isNaN && lim > 0 && v > lim + 3; // over the limit: amber
        fig = g.run(v.isNaN ? '—' : '${v.round()}', '', v.isNaN ? _w38 : over ? kWarn : Colors.white,
            (tall ? 1.15 : thin ? 0.44 : zh == 2 ? 0.62 : 0.5) * (v.isNaN ? 0.6 : 1), 0.15, room);
        word = Text(o.kph ? 'km/h' : 'mph', style: wordStyle);
        (arcV, arcC) = (v, over ? kWarn : kAccent);
        sides = [('LIMIT', bsSpeedLimit), ('GEAR', bsGear), ('PEDAL', bsPedal), ('ASSIST', bsAutopilot)];
      case GwType.power:
        final v = g.gs[bsPower];
        fig = g.fig(bsPower, v, tall ? 1.0 : thin ? 0.4 : zh == 2 ? 0.52 : 0.46, tall ? 0.26 : 0.16, room);
        word = tall
            ? Text('POWER', style: g.style(g.fs(0.2, _minCap), FontWeight.w500, _w54))
            : g.cap('POWER');
        (arcV, arcC) = (v, !v.isNaN && v < 0 ? kRegen : kAccent);
        sides = [('FRONT', bsFrontKw), ('REAR', bsRearKw), ('MAX OUT', bsMaxDischarge), ('MAX REGEN', bsMaxRegen)];
      default: // the battery
        final soc = g.gs[bsSoc];
        fig = g.fig(bsSoc, soc, tall ? 1.0 : thin ? 0.4 : zh == 2 ? 0.52 : 0.46, tall ? 0.28 : 0.17, room);
        final (n, u, _) = g.fmt(bsRange, g.gs[bsRange]);
        word = Text('$n $u'.trim(), style: wordStyle);
        // low: amber at 20 %, red at 10 %
        (arcV, arcC) = (soc, !soc.isNaN && soc <= 10 ? kAlert : !soc.isNaN && soc <= 20 ? kWarn : kRegen);
        sides = [('LEFT', bsPackLeft), ('CELLS', bsCellTmin), ('IMBALANCE', bsImbalance), ('HEATING', bsHeating)];
    }
    final lo = t == GwType.power ? -100.0 : 0.0;
    final hi = t == GwType.speed ? (o.kph ? 200.0 : 125.0) : t == GwType.power ? 300.0 : 100.0;
    if (thin) { // the figure, its word, a bar up the rest (power's from 0)
      out.add(_at(Alignment.topCenter, 0, pad, fig));
      out.add(_at(Alignment.topCenter, 0, pad + ch * 0.5, word));
      final top = pad + ch * 0.8;
      out.add(_at(Alignment.bottomCenter, 0, -pad,
          _VBar(width: w * 0.22, height: max(0.0, h - top - pad), lo: lo, hi: hi, flow: true, value: arcV, color: arcC)));
      return;
    }
    if (tall) { // the square, full height: the gauge alone, big, its figure and its word in it (nothing else)
      out.add(Positioned(
          left: (w - side4) / 2,
          top: (h - side4) / 2,
          width: side4,
          height: side4,
          child: _Arc(lo: lo, hi: hi, flow: t != GwType.battery, value: arcV, color: arcC)));
      out.add(_at(Alignment.center, 0, -side4 * 0.05, fig));
      out.add(_at(Alignment.topCenter, 0, h / 2 + side4 * 0.15, word));
      return;
    }
    if (zh == 2) {
      final s = sq - 2 * pad;
      out.add(Positioned(
          left: gx - s / 2,
          top: (h - s) / 2,
          width: s,
          height: s,
          child: _Arc(lo: lo, hi: hi, flow: t != GwType.battery, value: arcV, color: arcC)));
    }
    // the figure a little above the middle, its words under it
    out.add(_at(zh == 2 ? Alignment.center : Alignment.topCenter, gx - w / 2, zh == 2 ? -ch * 0.1 : pad + ch * 0.06, fig));
    out.add(_at(Alignment.topCenter, gx - w / 2, zh == 2 ? h / 2 + ch * 0.3 : ch * 0.68, word));
    if (zw >= 4) { // the figures beside it: their words lined up on the left, the figures on the right
      for (var k = 0; k < 4; k++) {
        final y = pad + (k + 0.5) * (h - 2 * pad) / 4 - h / 2;
        out.add(_at(Alignment.centerLeft, 2 * cw + GridGeom.gap + pad, y, g.cap(sides[k].$1)));
        out.add(_at(Alignment.centerRight, -pad, y, g.fig(sides[k].$2, g.gs[sides[k].$2], 0.3, 0.105, beside * 0.62)));
      }
    }
  }

  void _trip(_G g, List<Widget> out, GridItem item, double w, double h, int zw, int zh) {
    final o = widget.obd, pad = g.pad, ch = g.ch;
    final k = item.arg[0] >= 0 && item.arg[0] < 4 ? item.arg[0] : 0;
    final t = widget.trips.trips[k];
    out.add(_at(Alignment.topLeft, pad, pad, g.cap(k == tripA || k == tripB ? kTripNames[k] : 'TRIP · ${kTripNames[k]}')));
    final dist = o.kph ? t.dist : t.dist / 1.609344; // (kept in km)
    final d = dist.toStringAsFixed(1), e = t.kwh.toStringAsFixed(1);
    final wh = dist > 0.5 ? (t.kwh * 1000 / dist).toStringAsFixed(0) : '';
    final av = t.moving > 30 ? (dist / (t.moving / 3600)).toStringAsFixed(0) : '';
    final tm = '${t.moving ~/ 3600}:${'${(t.moving ~/ 60) % 60}'.padLeft(2, '0')}';
    final du = o.kph ? 'km' : 'mi', whu = o.kph ? 'Wh/km' : 'Wh/mi';
    final big = zh == 1 ? 0.36 : zw >= 4 ? 0.46 : 0.34, small = zw >= 4 ? 0.3 : big;
    final room = (w - 2 * pad) / (zw >= 4 ? 3 : 2) - pad * 0.3;
    // (none yet: a quiet dash, smaller)
    Widget fig(String v, String u, double b) =>
        g.run(v.isNotEmpty ? v : '—', u, v.isNotEmpty ? Colors.white : _w38, v.isNotEmpty ? b : b * 0.6, 0.13, room);
    final figs = [
      fig(d, du, big),
      zh == 1 && wh.isNotEmpty ? fig(wh, whu, big) : fig(e, 'kWh', big), // (the 2x1: Wh/km once there is one)
      fig(wh, whu, big),
      fig(av, o.kph ? 'km/h avg' : 'mph avg', small),
      fig(tm, 'driven', small),
    ];
    final n = zw >= 4 ? 5 : zh == 2 ? 4 : 2;
    final top = pad + ch * 0.22, rest = h - top - pad, rh = rest / 2;
    for (var j = 0; j < n; j++) {
      if (zh == 1) {
        out.add(_at(Alignment.bottomLeft, pad + j * (w - 2 * pad) / 2, -pad, figs[j]));
      } else if (zw >= 4) { // three big figures, then the average and the time smaller under them
        out.add(_at(Alignment.centerLeft, pad + (j % 3) * (w - 2 * pad) / 3, top + (j < 3 ? 0.36 : 0.82) * rest - h / 2, figs[j]));
      } else {
        out.add(_at(Alignment.centerLeft, pad + (j % 2) * (w - 2 * pad) / 2, top + (j ~/ 2 + 0.5) * rh - h / 2, figs[j]));
      }
    }
  }

  /// An option button inside a card (a 2x2 button's choices, the media's
  /// controls); [on] lit as the car is.
  Widget _opt(_G g, int i, int j, double x, double y, double w, double h, String word, bool on, {Widget? icon}) =>
      Positioned(
        left: x,
        top: y,
        width: w,
        height: h,
        child: Material(
          color: _optFill,
          borderRadius: BorderRadius.circular(h * 0.25),
          child: InkWell(
            borderRadius: BorderRadius.circular(h * 0.25),
            highlightColor: const Color(0x40FFFFFF),
            onTap: () => _option(i, j),
            child: Center(
                child: icon != null
                    ? Semantics(label: word, child: icon)
                    : Text(word,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: g.style(g.fs(h > g.ch * 0.3 ? 0.15 : 0.13), FontWeight.w500, on ? kAccent : Colors.white))),
          ),
        ),
      );

  static (String, Color) _btWord(BtLink l) => switch (l) {
        BtLink.idle => ('IDLE', _w54),
        BtLink.off => ('OFF', kAlert),
        BtLink.noLocation => ('NO LOC', kAlert),
        BtLink.scanning => ('SCAN', kAccent),
        BtLink.linking => ('LINK', kAccent),
        BtLink.approving => ('PRESS', kWarn),
        BtLink.refused => ('DENIED', kAlert),
        BtLink.dash => ('DASH', _w54),
        BtLink.paused => ('WAIT', kWarn),
        BtLink.away => ('AWAY', _w54),
        BtLink.held => ('HELD', kAlert),
        BtLink.retrying => ('RETRY', kWarn),
        BtLink.borrowed => ('BORROW', kAccent),
        BtLink.buttons => ('ACTION', kAccent),
        BtLink.lean => ('READY', kRegen),
        BtLink.full => ('LIVE', kRegen),
      };
}

/// [c] placed as LVGL's align does: at [a] in its card, moved by (dx, dy).
Widget _at(Alignment a, double dx, double dy, Widget c) => Positioned.fill(
    child: Align(alignment: a, child: Transform.translate(offset: Offset(dx, dy), child: c)));

enum _Kind { fig, unit, regular, medium }

class _Part {
  const _Part(this.text, this.of, this.kind, this.color);
  final String text;
  final double of; // its size, a share of the cell's height
  final _Kind kind;
  final Color color;
}

/// The sizes and styles of one build: the cell's height sets them all.
class _G {
  _G(BuildContext context, this.geom, BtGrid w, this.gs)
      : scaler = MediaQuery.textScalerOf(context),
        hour12 = !MediaQuery.alwaysUse24HourFormatOf(context),
        obd = w.obd,
        cardFill = Color((w.bg.clamp(0, 30) * 255 ~/ 100) << 24 | 0xFFFFFF),
        // a button's card: 7 points lighter than the figures' (it reads as a thing to press)
        ctlFill = Color(((w.bg.clamp(0, 30) + 7) * 255 ~/ 100) << 24 | 0xFFFFFF);

  final GridGeom geom;
  final List<double> gs;
  final TextScaler scaler;
  final bool hour12;
  final Panda obd;
  final Color cardFill, ctlFill;

  double get ch => geom.ch;
  double get pad => ch * 0.09;

  /// A share of the cell's height, [floor] dp at least, in 2 dp steps.
  double fs(double of, [double floor = _minText]) => 2 * (max(ch * of, floor) / 2).roundToDouble();

  TextStyle style(double size, FontWeight weight, Color color, {double? spacing}) => TextStyle(
      // (letter spacing 0 unless asked: not the theme's, which the fitting would not see)
      fontFamily: kFont, fontSize: size, fontWeight: weight, color: color, letterSpacing: spacing ?? 0, height: 1.15);

  /// Every caption and header one style: capitals, Medium, 54 % white, a
  /// little letter spacing.
  /// [width]: held to it, cut with dots ([centre]d in it, or from the left).
  Widget cap(String text, {Color color = _w54, double? width, bool centre = false, bool spaced = true}) {
    final size = fs(0.13, _minCap);
    final t = Text(text,
        maxLines: 1,
        softWrap: false,
        overflow: width == null ? null : TextOverflow.ellipsis,
        textAlign: centre ? TextAlign.center : null,
        style: style(size, FontWeight.w500, color, spacing: spaced ? size * 0.04 : null));
    return width == null ? t : SizedBox(width: max(0.0, width), child: t);
  }

  TextStyle _partStyle(_Part p) => switch (p.kind) {
        // a figure: Light where it is big enough to stay readable, Regular under 48 (thin strokes wash out)
        _Kind.fig => style(fs(p.of), ch * p.of < 48 ? FontWeight.w400 : FontWeight.w300, p.color).copyWith(height: 1.1),
        _Kind.unit => style(fs(p.of, _minUnit), FontWeight.w400, p.color).copyWith(height: 1.1),
        _Kind.regular => style(fs(p.of), FontWeight.w400, p.color).copyWith(height: 1.1),
        _Kind.medium => style(fs(p.of), FontWeight.w500, p.color).copyWith(height: 1.1),
      };

  TextSpan _spans(List<_Part> parts) => TextSpan(children: [
        for (final p in parts) ...[
          // the unit a little apart from its figure
          if (p.kind == _Kind.unit) TextSpan(text: ' ', style: TextStyle(fontSize: max(1.0, ch * p.of * 0.8))),
          TextSpan(text: p.text, style: _partStyle(p)),
        ],
      ]);

  /// The scale at which [parts] fill [room]: as big as asked, smaller in 8 %
  /// steps only when they would not fit.
  double fit(List<_Part> Function(double f) parts, double room) {
    if (room <= 0) return 1;
    var f = 1.0;
    for (; f > 0.4; f -= 0.08) {
      final tp = TextPainter(text: _spans(parts(f)), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)
        ..layout();
      final w = tp.width;
      tp.dispose();
      if (w + ch * 0.1 * f <= room) break;
    }
    return f;
  }

  /// [s] smaller as [text] needs to fit [room] across, [floor] at least.
  TextStyle shrunk(String text, TextStyle s, double room, double floor) {
    final tp = TextPainter(text: TextSpan(text: text, style: s), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)
      ..layout();
    final w = tp.width;
    tp.dispose();
    return w <= room * 0.98 || w == 0 ? s : s.copyWith(fontSize: max(floor, s.fontSize! * room * 0.98 / w));
  }

  Widget parts(List<_Part> p) => Text.rich(_spans(p), maxLines: 1, softWrap: false);

  /// A figure and its unit, fitted to [room].
  Widget run(String num, String unit, Color col, double big, double small, double room) {
    List<_Part> p(double f) =>
        [_Part(num, big * f, _Kind.fig, col), if (unit.isNotEmpty) _Part(unit, small * f, _Kind.unit, _w70)];
    return parts(p(fit(p, room)));
  }

  /// A stat's figure as shown: its digits (or word), its unit, its colour.
  (String, String, Color) fmt(int stat, double v) {
    final s = kBtStats[stat];
    if (v.isNaN) return ('—', '', _w38);
    switch (s.unit) {
      case BtUnit.onOff:
        return (v != 0 ? 'ON' : 'OFF', '', v != 0 ? kRegen : _w54);
      case BtUnit.open:
        return (v != 0 ? 'OPEN' : 'CLOSED', '', v != 0 ? kWarn : _w54);
      case BtUnit.word:
        return (btStatWord(stat, v), '', stat == bsAutopilot && v != 0 ? kAccent : Colors.white);
      case BtUnit.sec:
        return ('${v ~/ 60}:${'${v.toInt() % 60}'.padLeft(2, '0')}', '', Colors.white);
      case BtUnit.min when v >= 60:
        return ('${v ~/ 60}:${'${v.toInt() % 60}'.padLeft(2, '0')}', 'h', Colors.white);
      default:
    }
    var col = Colors.white;
    if (stat >= bsTyreFl && stat <= bsTyreFl + 3 && v < kTyreLow) col = kWarn;
    var dec = s.dec, unit = '';
    switch (s.unit) {
      case BtUnit.pct:
        unit = '%';
      case BtUnit.kw:
        unit = 'kW';
      case BtUnit.kwh:
        unit = 'kWh';
      case BtUnit.v:
        unit = 'V';
      case BtUnit.a:
        unit = 'A';
      case BtUnit.mv:
        unit = 'mV';
      case BtUnit.c:
        unit = obd.fahrenheit ? '°F' : '°C';
        if (obd.fahrenheit) v = v * 9 / 5 + 32;
      case BtUnit.speed:
        unit = obd.kph ? 'km/h' : 'mph';
      case BtUnit.dist:
        unit = obd.kph ? 'km' : 'mi';
      case BtUnit.min:
        unit = 'min';
      case BtUnit.bar:
        unit = obd.psi ? 'psi' : 'bar';
        if (obd.psi) {
          v *= 14.5038;
          dec = 0;
        }
      default:
    }
    if (s.unit == BtUnit.kwh && v.abs() >= 1000) dec = 0;
    if (s.unit == BtUnit.kw && v < 0) col = kRegen;
    return (v.toStringAsFixed(dec), unit, col);
  }

  List<_Part> _figParts(int stat, double v, double big, double small, double f) {
    final (n, u, c) = fmt(stat, v);
    return [_Part(n, big * f, _Kind.fig, c), if (u.isNotEmpty) _Part(u, small * f, _Kind.unit, _w70)];
  }

  double figScale(int stat, double v, double big, double small, double room) =>
      fit((f) => _figParts(stat, v, big, small, f), room);

  Widget figAt(int stat, double v, double big, double small, double f) => parts(_figParts(stat, v, big, small, f));

  Widget fig(int stat, double v, double big, double small, double room) =>
      figAt(stat, v, big, small, figScale(stat, v, big, small, room));
}

/// A gauge: 270° from the lower left, its track white at 18 %, filled from
/// [lo] (a [flow] across 0, power: its size from 0, as the colour says the
/// way).
class _Arc extends StatelessWidget {
  const _Arc({required this.lo, required this.hi, required this.value, required this.color, this.flow = false});
  final double lo, hi, value;
  final Color color;
  final bool flow;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _ArcPainter(_frac(lo, hi, value, flow), color));
}

double _frac(double lo, double hi, double v, bool flow) {
  if (lo < 0 && flow) (lo, hi) = (0, max(hi, 0));
  if (v.isNaN || hi <= lo) return 0;
  final x = flow ? v.abs() : v; // (a flow, speed in reverse: its size; a temperature below 0 as it is)
  return ((x - lo) / (hi - lo)).clamp(0, 1).toDouble();
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.frac, this.color);
  final double frac;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = min(size.width, size.height), w = s * 0.08;
    final r = Rect.fromCircle(center: size.center(Offset.zero), radius: s / 2 - w / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0.75 * pi, 1.5 * pi, false, p..color = _track);
    if (frac > 0) canvas.drawArc(r, 0.75 * pi, 1.5 * pi * frac, false, p..color = color);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.frac != frac || old.color != color;
}

/// A card's bottom-right corner ([tl]: its top-left), its two edges and the
/// round between, [width] thick, flush with the card's outer edge (the resize
/// handles' look).
class _CornerPainter extends CustomPainter {
  const _CornerPainter(this.radius, this.width, {this.tl = false});
  final double radius, width;
  final bool tl;

  @override
  void paint(Canvas canvas, Size size) {
    final i = width / 2, r = max(0.0, radius - i);
    final Path path;
    if (tl) {
      path = Path()
        ..moveTo(i, size.height)
        ..lineTo(i, i + r)
        ..arcToPoint(Offset(i + r, i), radius: Radius.circular(r))
        ..lineTo(size.width, i);
    } else {
      final x = size.width - i, y = size.height - i;
      path = Path()
        ..moveTo(x, 0)
        ..lineTo(x, y - r)
        ..arcToPoint(Offset(x - r, y), radius: Radius.circular(r))
        ..lineTo(0, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = kAccent);
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.radius != radius || old.width != width || old.tl != tl;
}

/// A bar standing up: its track white at 18 %, filled from the foot as [_Bar].
class _VBar extends StatelessWidget {
  const _VBar(
      {required this.width,
      required this.height,
      required this.lo,
      required this.hi,
      required this.value,
      required this.color,
      this.flow = false});
  final double width, height, lo, hi, value;
  final Color color;
  final bool flow;

  @override
  Widget build(BuildContext context) {
    final f = _frac(lo, hi, value, flow), r = BorderRadius.circular(width / 2);
    return Container(
      width: width,
      height: height,
      alignment: Alignment.bottomCenter,
      decoration: BoxDecoration(color: _track, borderRadius: r),
      child: f > 0 ? Container(height: height * f, decoration: BoxDecoration(color: color, borderRadius: r)) : null,
    );
  }
}

/// A bar: its track white at 18 %, filled from [lo] as the gauge.
class _Bar extends StatelessWidget {
  const _Bar(
      {required this.width,
      required this.height,
      required this.lo,
      required this.hi,
      required this.value,
      required this.color,
      this.flow = false});
  final double width, height, lo, hi, value;
  final Color color;
  final bool flow;

  @override
  Widget build(BuildContext context) {
    final f = _frac(lo, hi, value, flow), r = BorderRadius.circular(height / 2);
    return Container(
      width: width,
      height: height,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: _track, borderRadius: r),
      child: f > 0 ? Container(width: width * f, decoration: BoxDecoration(color: color, borderRadius: r)) : null,
    );
  }
}

/// A press out: an accent arc of 240° turning once in 0.9 s, no track.
class _Spinner extends StatefulWidget {
  const _Spinner();

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RotationTransition(turns: _turn, child: const CustomPaint(painter: _SpinPainter(), size: Size.infinite));
}

class _SpinPainter extends CustomPainter {
  const _SpinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final d = min(size.width, size.height), w = max(d * 0.14, 2.0);
    canvas.drawArc(
        Rect.fromCircle(center: size.center(Offset.zero), radius: d / 2 - w / 2),
        0,
        240 * pi / 180,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..color = kAccent);
  }

  @override
  bool shouldRepaint(_SpinPainter old) => false;
}
