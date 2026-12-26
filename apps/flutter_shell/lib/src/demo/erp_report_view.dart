import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'demo_erp.dart';
import '../ui/hangyeol_theme.dart';

/// Scales the whole report, including cell spacing and row heights, while
/// keeping the column header row pinned at the top during vertical scrolling.
class ErpReportView extends StatefulWidget {
  const ErpReportView({super.key, required this.report, required this.condition,
    required this.online, required this.onBack, required this.onRowTap});
  final DemoReport report;
  final String condition;
  final bool online;
  final VoidCallback onBack;
  final ValueChanged<List<String>> onRowTap;

  @override
  State<ErpReportView> createState() => _ErpReportViewState();
}

class _ErpReportViewState extends State<ErpReportView> {
  static const double _headerHeight = 36;
  static const double _minRowHeight = 36;
  static const double _cellPaddingX = 12;

  static const int _windowThreshold = 80;
  static const double _overscanNaturalPx = 900;
  static const int _windowQuantum = 10;

  final _activeCellKey = GlobalKey();
  final _headerHorizontal = ScrollController();
  final _horizontal = ScrollController();
  final _vertical = ScrollController();
  final _reportFocus = FocusNode();
  final _findFocus = FocusNode();
  final _findText = TextEditingController();
  List<double> _colWidths = const [];
  List<double> _rowHeights = const [];
  List<double> _rowOffsets = const [0];
  Uint8List _numericCells = Uint8List(0);
  int _dataRowCount = 0;
  double _naturalWidth = 0;
  double _naturalBodyHeight = 0;
  double _zoom = 1;
  double _lastScale = 1;
  double _lastViewportHeight = 600;
  int _windowStart = 0;
  int _windowEnd = 0;
  bool _fitWidth = false, _findOpen = false, _syncingHorizontal = false;
  List<({int row, int column})> _matches = [];
  Set<({int row, int column})> _matchingCells = {};
  int _matchIndex = -1, _revealVersion = 0;

  @override
  void initState() {
    super.initState();
    _horizontal.addListener(_syncHeaderFromBody);
    _headerHorizontal.addListener(_syncBodyFromHeader);
    _vertical.addListener(_onVerticalScroll);
    _computeMetrics();
  }

  @override
  void didUpdateWidget(covariant ErpReportView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report != widget.report) {
      _computeMetrics();
    }
  }

  @override
  void dispose() {
    _horizontal.removeListener(_syncHeaderFromBody);
    _headerHorizontal.removeListener(_syncBodyFromHeader);
    _vertical.removeListener(_onVerticalScroll);
    _headerHorizontal.dispose();
    _horizontal.dispose();
    _vertical.dispose();
    _reportFocus.dispose();
    _findFocus.dispose();
    _findText.dispose();
    super.dispose();
  }

  int _rowAtOffset(double naturalY) {
    if (_rowHeights.isEmpty || naturalY <= 0) return 0;
    if (naturalY >= _naturalBodyHeight) return _rowHeights.length;
    var lo = 0;
    var hi = _rowHeights.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (_rowOffsets[mid + 1] <= naturalY) {
        lo = mid + 1;
      } else if (_rowOffsets[mid] > naturalY) {
        hi = mid - 1;
      } else {
        return mid;
      }
    }
    return lo.clamp(0, _rowHeights.length);
  }

  (int, int) _computeWindowBounds(double scale, double viewportHeight) {
    final total = widget.report.rows.length;
    if (total <= _windowThreshold) return (0, total);
    final effScale = scale > 0 ? scale : 1.0;
    final scrollPx = _vertical.hasClients ? _vertical.offset : 0.0;
    final minNaturalY = (scrollPx / effScale) - _overscanNaturalPx;
    final maxNaturalY = ((scrollPx + viewportHeight) / effScale) + _overscanNaturalPx;
    final rawStart = _rowAtOffset(minNaturalY);
    final rawEnd = (_rowAtOffset(maxNaturalY) + 1).clamp(0, total);
    final qStart = ((rawStart ~/ _windowQuantum) * _windowQuantum).clamp(0, total);
    final qEnd = (((rawEnd + _windowQuantum - 1) ~/ _windowQuantum) * _windowQuantum).clamp(qStart, total);
    return (qStart, qEnd);
  }

  void _onVerticalScroll() {
    if (widget.report.rows.length <= _windowThreshold || !mounted) return;
    final (nextStart, nextEnd) = _computeWindowBounds(_lastScale, _lastViewportHeight);
    if (nextStart != _windowStart || nextEnd != _windowEnd) {
      setState(() {
        _windowStart = nextStart;
        _windowEnd = nextEnd;
      });
    }
  }

  void _syncHeaderFromBody() {
    if (_syncingHorizontal || !_horizontal.hasClients || !_headerHorizontal.hasClients) {
      return;
    }
    final target = _horizontal.offset.clamp(0.0, _headerHorizontal.position.maxScrollExtent).toDouble();
    if ((_headerHorizontal.offset - target).abs() > 0.1) {
      _syncingHorizontal = true;
      _headerHorizontal.jumpTo(target);
      _syncingHorizontal = false;
    }
  }

  void _syncBodyFromHeader() {
    if (_syncingHorizontal || !_horizontal.hasClients || !_headerHorizontal.hasClients) {
      return;
    }
    final target = _headerHorizontal.offset.clamp(0.0, _horizontal.position.maxScrollExtent).toDouble();
    if ((_horizontal.offset - target).abs() > 0.1) {
      _syncingHorizontal = true;
      _horizontal.jumpTo(target);
      _syncingHorizontal = false;
    }
  }

  void _scheduleHeaderSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) { _syncHeaderFromBody(); }
    });
  }

  double _measureLineWidth(String text, TextStyle style, [Map<String, double>? cache]) {
    if (text.isEmpty) { return 0; }
    if (cache != null) {
      final cached = cache[text];
      if (cached != null) return cached;
    }
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    if (cache != null && cache.length < 4096) {
      cache[text] = width;
    }
    return width;
  }

  void _computeMetrics() {
    final columns = widget.report.columns;
    final rows = widget.report.rows;
    _dataRowCount = rows.where((r) => r.isNotEmpty && r.first != '[ 총 합 계 ]').length;
    if (columns.isEmpty) {
      _colWidths = const [];
      _rowHeights = const [];
      _rowOffsets = const [0];
      _numericCells = Uint8List(0);
      _naturalWidth = 0;
      _naturalBodyHeight = 0;
      _windowStart = 0;
      _windowEnd = 0;
      return;
    }
    const headingStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.bold);
    const cellStyle = TextStyle(fontSize: 12);
    final headingCache = <String, double>{};
    final cellWidthCache = <String, double>{};
    final maxTextWidths = List<double>.generate(
      columns.length,
      (i) => _measureLineWidth(columns[i], headingStyle, headingCache),
    );
    final heights = List<double>.filled(rows.length, _minRowHeight);
    final offsets = List<double>.filled(rows.length + 1, 0);
    final numericFlags = Uint8List(rows.length * columns.length);
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final rowBase = r * columns.length;
      var maxLines = 1;
      for (var c = 0; c < columns.length && c < row.length; c++) {
        final raw = row[c];
        if (raw.isEmpty) { continue; }
        if (num.tryParse(raw.replaceAll(',', '')) != null) {
          numericFlags[rowBase + c] = 1;
        }
        if (raw.contains('\n')) {
          final lines = raw.split('\n');
          if (lines.length > maxLines) { maxLines = lines.length; }
          for (final line in lines) {
            final w = _measureLineWidth(line, cellStyle, cellWidthCache);
            if (w > maxTextWidths[c]) { maxTextWidths[c] = w; }
          }
        } else {
          final w = _measureLineWidth(raw, cellStyle, cellWidthCache);
          if (w > maxTextWidths[c]) { maxTextWidths[c] = w; }
        }
      }
      if (maxLines > 1) {
        heights[r] = math.max(_minRowHeight, maxLines * 18.0 + 14.0);
      }
      offsets[r + 1] = offsets[r] + heights[r];
    }
    _colWidths = maxTextWidths
        .map((w) => math.max(52.0, w.ceilToDouble() + _cellPaddingX * 2 + 8.0))
        .toList();
    _rowHeights = heights;
    _rowOffsets = offsets;
    _numericCells = numericFlags;
    _naturalWidth = _colWidths.fold(0.0, (sum, w) => sum + w);
    _naturalBodyHeight = offsets.last;
    final (ws, we) = _computeWindowBounds(_lastScale, _lastViewportHeight);
    _windowStart = ws;
    _windowEnd = we;
  }

  void _revealMatch() {
    final version = ++_revealVersion;
    if (_findOpen && _matchIndex >= 0 && widget.report.rows.length > _windowThreshold) {
      final targetRow = _matches[_matchIndex].row;
      if (targetRow >= 0 && (targetRow < _windowStart || targetRow >= _windowEnd)) {
        if (_vertical.hasClients) {
          final effScale = _lastScale > 0 ? _lastScale : 1.0;
          final targetPx = (_rowOffsets[targetRow] * effScale - _lastViewportHeight * 0.35)
              .clamp(0.0, _vertical.position.maxScrollExtent)
              .toDouble();
          _vertical.jumpTo(targetPx);
        }
        final total = widget.report.rows.length;
        setState(() {
          _windowStart = (targetRow - 20).clamp(0, total);
          _windowEnd = (targetRow + 30).clamp(_windowStart, total);
        });
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || version != _revealVersion || !_findOpen || _matchIndex < 0) { return; }
      final cell = _activeCellKey.currentContext;
      if (cell != null) {
        // ensureVisible follows both scroll axes and the table's scale transform.
        Scrollable.ensureVisible(cell, alignment: .5,
          duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
      }
    });
  }

  void _search(String value) {
    final query = value.trim().toLowerCase();
    final found = <({int row, int column})>[];
    if (query.isNotEmpty) {
      for (final column in widget.report.columns.indexed) {
        if (column.$2.toLowerCase().contains(query)) { found.add((row: -1, column: column.$1)); }
      }
      for (final row in widget.report.rows.indexed) {
        for (final cell in row.$2.indexed) {
          if (cell.$2.toLowerCase().contains(query)) { found.add((row: row.$1, column: cell.$1)); }
        }
      }
    }
    setState(() { _matches = found; _matchingCells = found.toSet(); _matchIndex = found.isEmpty ? -1 : 0; });
    _revealMatch();
  }

  void _openFind() {
    if (widget.report.rows.isEmpty) { return; }
    setState(() => _findOpen = true);
    _search(_findText.text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_findOpen) { return; }
      _findFocus.requestFocus();
      _findText.selection = TextSelection(baseOffset: 0, extentOffset: _findText.text.length);
    });
  }

  void _closeFind() {
    setState(() { _findOpen = false; _matches = []; _matchingCells = {}; _matchIndex = -1; });
    _revealVersion++;
    _reportFocus.requestFocus();
  }

  void _moveMatch(int delta) {
    if (_matches.isEmpty) { return; }
    setState(() => _matchIndex = (_matchIndex + delta) % _matches.length);
    _revealMatch();
  }

  void _changeZoom(double current, double factor) {
    setState(() { _zoom = (current * factor).clamp(.01, 3).toDouble(); _fitWidth = false; });
    _scheduleHeaderSync();
    _revealMatch();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (_findFocus.hasFocus || event is! KeyDownEvent && event is! KeyRepeatEvent || !_horizontal.hasClients) {
      return KeyEventResult.ignored;
    }
    final direction = event.logicalKey == LogicalKeyboardKey.arrowRight ? 1
      : event.logicalKey == LogicalKeyboardKey.arrowLeft ? -1 : 0;
    if (direction == 0) { return KeyEventResult.ignored; }
    final position = _horizontal.position;
    _horizontal.jumpTo((position.pixels + direction * 120).clamp(0.0, position.maxScrollExtent).toDouble());
    return KeyEventResult.handled;
  }

  bool _active(int row, int column) => _matchIndex >= 0 &&
    _matches[_matchIndex] == (row: row, column: column);

  bool _isNumericAt(int row, int column) {
    if (row < 0) return false;
    final idx = row * widget.report.columns.length + column;
    return idx >= 0 && idx < _numericCells.length && _numericCells[idx] == 1;
  }

  Widget _cell(String value, int row, int column, {bool heading = false}) {
    final active = _active(row, column);
    Widget text = Text(value, key: active ? const Key('erp-active-find-cell') : null,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: TextStyle(fontSize: 12, fontWeight: heading ? FontWeight.bold : null,
        color: !heading && value.startsWith('-') ? const Color(0xff965044) : null));
    text = Align(
      alignment: heading
          ? Alignment.centerLeft
          : (_isNumericAt(row, column) ? Alignment.centerRight : Alignment.centerLeft),
      child: text,
    );
    if (_matchingCells.isEmpty || !_matchingCells.contains((row: row, column: column))) { return text; }
    return DecoratedBox(key: active ? _activeCellKey : null,
      decoration: BoxDecoration(color: active ? const Color(0xffffd36a) : const Color(0xfffff0b3),
        border: active ? Border.all(color: const Color(0xff865c00), width: 2) : null), child: text);
  }

  Widget _headerRow() => Container(
    key: const Key('erp-sticky-header'),
    width: _naturalWidth,
    height: _headerHeight,
    decoration: const BoxDecoration(
      color: Color(0xffe7efe9),
      border: Border(bottom: BorderSide(color: Color(0xffb8cdbf), width: 1.5)),
    ),
    child: Row(
      children: [
        for (var c = 0; c < widget.report.columns.length; c++)
          SizedBox(
            width: _colWidths[c],
            height: _headerHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _cellPaddingX),
              child: _cell(widget.report.columns[c], -1, c, heading: true),
            ),
          ),
      ],
    ),
  );

  Widget _bodyRows() {
    final total = widget.report.rows.length;
    final startRow = total <= _windowThreshold ? 0 : _windowStart.clamp(0, total);
    final endRow = total <= _windowThreshold ? total : _windowEnd.clamp(startRow, total);
    final topSpacer = startRow > 0 ? _rowOffsets[startRow] : 0.0;
    final bottomSpacer = endRow < total ? math.max(0.0, _naturalBodyHeight - _rowOffsets[endRow]) : 0.0;
    return SizedBox(
      width: _naturalWidth,
      height: _naturalBodyHeight,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (topSpacer > 0) SizedBox(width: _naturalWidth, height: topSpacer),
          for (var r = startRow; r < endRow; r++)
            Material(
              color: widget.report.rows[r].isNotEmpty && widget.report.rows[r].first == '[ 총 합 계 ]'
                  ? const Color(0xffdce9df)
                  : (r.isEven ? Colors.white : const Color(0xfff4f7f4)),
              child: InkWell(
                onTap: () => widget.onRowTap(widget.report.rows[r]),
                child: Container(
                  width: _naturalWidth,
                  height: _rowHeights[r],
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: kHangyeolDivider, width: 0.7)),
                  ),
                  child: Row(
                    children: [
                      for (var c = 0; c < widget.report.columns.length; c++)
                        SizedBox(
                          width: _colWidths[c],
                          height: _rowHeights[r],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: _cellPaddingX),
                            child: _cell(
                              c < widget.report.rows[r].length ? widget.report.rows[r][c] : '',
                              r,
                              c,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (bottomSpacer > 0) SizedBox(width: _naturalWidth, height: bottomSpacer),
        ],
      ),
    );
  }

  Widget _findBar() => TextFieldTapRegion(child: Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Column(children: [
      Row(children: [
        Expanded(child: TextField(key: const Key('erp-find-input'), controller: _findText,
          focusNode: _findFocus, onChanged: _search, onSubmitted: (_) => _moveMatch(1),
          onTapOutside: (_) => _findFocus.unfocus(),
          decoration: const InputDecoration(labelText: '찾을 글자', isDense: true, border: OutlineInputBorder()))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(
          '${_matchIndex < 0 ? 0 : _matchIndex + 1}/${_matches.length}',
          key: const Key('erp-find-count'), style: const TextStyle(fontSize: 12))),
        IconButton(key: const Key('erp-find-previous'), tooltip: '이전 일치 항목',
          onPressed: _matches.isEmpty ? null : () => _moveMatch(-1), icon: const Icon(Icons.keyboard_arrow_up)),
        IconButton(key: const Key('erp-find-next'), tooltip: '다음 일치 항목',
          onPressed: _matches.isEmpty ? null : () => _moveMatch(1), icon: const Icon(Icons.keyboard_arrow_down)),
        IconButton(tooltip: '찾기 닫기', onPressed: _closeFind, icon: const Icon(Icons.close)),
      ]),
      if (_findText.text.trim().isNotEmpty && _matches.isEmpty)
        const Align(alignment: Alignment.centerLeft, child: Text('일치하는 내용이 없습니다.', style: TextStyle(fontSize: 12))),
    ]),
  ));

  Widget _scrollingTable(double scale) {
    final platform = Theme.of(context).platform;
    final desktop = [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux].contains(platform);
    final behavior = ScrollConfiguration.of(context);
    final scaledWidth = _naturalWidth * scale;
    final scaledHeaderHeight = _headerHeight * scale;
    final scaledBodyHeight = _naturalBodyHeight * scale;

    return ScrollConfiguration(behavior: behavior.copyWith(scrollbars: false,
      dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse}),
      child: Listener(onPointerDown: (_) => _reportFocus.requestFocus(),
        child: SizedBox.expand(key: const Key('erp-table-viewport'), child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: scaledHeaderHeight,
              child: SingleChildScrollView(
                key: const Key('erp-header-horizontal-scroll'),
                controller: _headerHorizontal,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: scaledWidth,
                  height: scaledHeaderHeight,
                  child: FittedBox(
                    fit: BoxFit.fill,
                    alignment: Alignment.topLeft,
                    child: _headerRow(),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Scrollbar(
                key: const Key('erp-horizontal-scrollbar'),
                controller: _horizontal, thumbVisibility: desktop, interactive: true,
                scrollbarOrientation: ScrollbarOrientation.bottom,
                notificationPredicate: (event) => event.metrics.axis == Axis.horizontal,
                child: Scrollbar(key: const Key('erp-vertical-scrollbar'),
                  controller: _vertical, thumbVisibility: desktop, interactive: true,
                  scrollbarOrientation: ScrollbarOrientation.right,
                  notificationPredicate: (event) => event.metrics.axis == Axis.vertical,
                  child: SingleChildScrollView(key: const Key('erp-vertical-scroll'), controller: _vertical,
                    child: SingleChildScrollView(key: const Key('erp-horizontal-scroll'), controller: _horizontal,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        key: const Key('erp-scaled-table'),
                        width: scaledWidth,
                        height: scaledBodyHeight,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          alignment: Alignment.topLeft,
                          child: _bodyRows(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, viewport) {
    final scale = _fitWidth && _naturalWidth > 0
      ? math.min(1.0, viewport.maxWidth / _naturalWidth) : _zoom;
    if (scale != _lastScale || viewport.maxHeight != _lastViewportHeight) {
      _lastScale = scale;
      _lastViewportHeight = viewport.maxHeight;
      final (ws, we) = _computeWindowBounds(scale, viewport.maxHeight);
      _windowStart = ws;
      _windowEnd = we;
    }
    final header = Column(mainAxisSize: MainAxisSize.min, children: [
      Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: SizedBox(width: double.infinity, child: Wrap(
          alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back), label: const Text('조회 조건')),
            Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: '표 복사', onPressed: () async {
                await Clipboard.setData(ClipboardData(text: widget.report.csv()));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('열 제목과 전체 결과를 CSV로 복사했습니다.')));
                }
              }, icon: const Icon(Icons.copy_outlined)),
              IconButton(tooltip: '글자 작게', onPressed: scale <= .01 ? null
                : () => _changeZoom(scale, 1 / 1.2), icon: const Icon(Icons.text_decrease)),
              Tooltip(message: '표 크기 초기화', child: TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(42, 40), padding: EdgeInsets.zero),
                onPressed: () { setState(() { _zoom = 1; _fitWidth = false; }); _scheduleHeaderSync(); _revealMatch(); },
                child: Text('${(scale * 100).round()}%', style: const TextStyle(fontSize: 12)),
              )),
              IconButton(tooltip: '글자 크게', onPressed: scale >= 3 ? null
                : () => _changeZoom(scale, 1.2), icon: const Icon(Icons.text_increase)),
              IconButton(key: const Key('erp-fit-columns'), tooltip: '전체 열 보기',
                onPressed: widget.report.rows.isEmpty ? null : () {
                  setState(() => _fitWidth = true); _scheduleHeaderSync(); _revealMatch();
                }, icon: const Icon(Icons.fit_screen)),
            ]),
          ],
        ))),
      Container(width: double.infinity, margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: kHangyeolSurface, borderRadius: BorderRadius.circular(12)),
        child: Text(widget.condition, style: const TextStyle(fontSize: 12, color: kHangyeolInk))),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
        Expanded(child: Text('결과 $_dataRowCount건${widget.online ? "" : " · 샘플 자료"}',
          style: const TextStyle(fontSize: 12, color: kHangyeolMuted))),
        TextButton.icon(key: const Key('erp-open-find'), onPressed: widget.report.rows.isEmpty ? null : _openFind,
          icon: const Icon(Icons.search, size: 18), label: const Text('찾기')),
      ])),
      if (_findOpen) _findBar() else const Divider(height: 1, color: kHangyeolDivider),
    ]);
    return CallbackShortcuts(bindings: {
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): _openFind,
      const SingleActivator(LogicalKeyboardKey.f3): () { if (_findOpen) { _moveMatch(1); } else { _openFind(); } },
      const SingleActivator(LogicalKeyboardKey.f3, shift: true): () => _moveMatch(-1),
      if (_findOpen) const SingleActivator(LogicalKeyboardKey.escape): _closeFind,
    }, child: Focus(focusNode: _reportFocus, autofocus: true, onKeyEvent: _handleKey,
      child: Column(children: [
        ConstrainedBox(constraints: BoxConstraints(maxHeight: viewport.maxHeight * .65),
          child: SingleChildScrollView(primary: false, child: header)),
        Expanded(child: widget.report.rows.isEmpty
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(widget.report.emptyMessage ?? '조건에 맞는 내역이 없습니다.\n조회 조건으로 돌아가 조건을 바꿔 주세요.', textAlign: TextAlign.center),
            ))
          : _scrollingTable(scale),
        ),
      ]),
    ));
  });
}
