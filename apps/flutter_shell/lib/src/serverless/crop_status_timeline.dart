import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../ui/hangyeol_theme.dart';
import 'crop_status_models.dart';

enum CropTimelineZoom { month, quarter, year }

class CropDisplayRow {
  const CropDisplayRow({
    required this.item,
    this.parent,
    this.depth = 0,
    this.childCount = 0,
    this.expanded = true,
  });

  final CropStatusItem item;
  final CropStatusItem? parent;
  final int depth;
  final int childCount;
  final bool expanded;
}

/// 파종·정식·수확 구간을 캘린더 시간축 위에 선/바로 연결해 보여주는 간트형 타임라인 뷰.
class CropTimelineView extends StatefulWidget {
  const CropTimelineView({
    super.key,
    required this.rows,
    required this.seasonYear,
    required this.onToggleLot,
    required this.onTapItem,
    this.now,
  });

  final List<CropDisplayRow> rows;
  final int seasonYear;
  final ValueChanged<String> onToggleLot;
  final ValueChanged<CropStatusItem> onTapItem;
  final DateTime? now;

  @override
  State<CropTimelineView> createState() => _CropTimelineViewState();
}

class _CropTimelineViewState extends State<CropTimelineView> {
  final _hScroll = ScrollController();
  final _headerScroll = ScrollController();
  CropTimelineZoom _zoom = CropTimelineZoom.quarter;
  bool _syncing = false;
  bool _didInitialScroll = false;

  DateTime get _today => cropDateOnly(widget.now ?? DateTime.now());
  DateTime get _rangeStart => DateTime(widget.seasonYear, 1, 1);
  DateTime get _rangeEnd => DateTime(widget.seasonYear, 12, 31);
  int get _totalDays => _rangeEnd.difference(_rangeStart).inDays + 1;

  double get _dayWidth {
    switch (_zoom) {
      case CropTimelineZoom.month:
        return 14.0;
      case CropTimelineZoom.quarter:
        return 6.4;
      case CropTimelineZoom.year:
        return 2.8;
    }
  }

  @override
  void initState() {
    super.initState();
    _hScroll.addListener(() {
      if (_syncing || !_headerScroll.hasClients) return;
      _syncing = true;
      _headerScroll.jumpTo(_hScroll.offset.clamp(0.0, _headerScroll.position.maxScrollExtent));
      _syncing = false;
    });
    _headerScroll.addListener(() {
      if (_syncing || !_hScroll.hasClients) return;
      _syncing = true;
      _hScroll.jumpTo(_headerScroll.offset.clamp(0.0, _hScroll.position.maxScrollExtent));
      _syncing = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFocus(animate: false));
  }

  @override
  void didUpdateWidget(covariant CropTimelineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seasonYear != widget.seasonYear) {
      _didInitialScroll = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFocus(animate: false));
    }
  }

  DateTime _focusDate() {
    // 오늘이 해당 연도 안에 있으면 오늘 기준, 아니면 데이터가 가장 많은 월 기준
    if (_today.year == widget.seasonYear) return _today;
    final anchors = <DateTime>[];
    for (final row in widget.rows) {
      final tl = CropVisualTimeline.build(row.item, parent: row.parent, now: _today);
      for (final p in tl.points) {
        if (p.anchor != null) anchors.add(p.anchor!);
      }
    }
    if (anchors.isEmpty) return DateTime(widget.seasonYear, 7, 1);
    anchors.sort();
    return anchors[anchors.length ~/ 2];
  }

  void _scrollToDate(DateTime target, {bool animate = true}) {
    if (!_hScroll.hasClients) return;
    final dayIdx = target.difference(_rangeStart).inDays.clamp(0, _totalDays - 1);
    final viewport = _hScroll.position.viewportDimension;
    final desired = (dayIdx * _dayWidth - viewport * 0.32).clamp(0.0, _hScroll.position.maxScrollExtent);
    if (animate) {
      _hScroll.animateTo(desired, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    } else {
      _hScroll.jumpTo(desired);
    }
  }

  void _scrollToFocus({bool animate = true}) {
    if (_didInitialScroll && !animate) return;
    _didInitialScroll = true;
    _scrollToDate(_focusDate(), animate: animate);
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _headerScroll.dispose();
    super.dispose();
  }

  Widget _legendDot(Color color, String label, {bool dashed = false}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dashed)
            Container(
              width: 14,
              height: 3,
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: color, width: 2)),
              ),
            )
          else
            Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11, color: kHangyeolMuted, fontWeight: FontWeight.w500)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final labelWidth = screenWidth < 600 ? 136.0 : 196.0;
    final trackWidth = math.max(_totalDays * _dayWidth, screenWidth - labelWidth);
    const rowHeight = 58.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 상단 줌 + 범례 + 오늘로 이동 바
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final entry in const [
                    (CropTimelineZoom.month, '월간'),
                    (CropTimelineZoom.quarter, '분기'),
                    (CropTimelineZoom.year, '연간'),
                  ])
                    hangyeolChoicePill(
                      key: Key('timeline-zoom-${entry.$1.name}'),
                      label: entry.$2,
                      selected: _zoom == entry.$1,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                      onSelected: (_) {
                        setState(() => _zoom = entry.$1);
                        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToDate(_focusDate(), animate: false));
                      },
                    ),
                  OutlinedButton.icon(
                    key: const Key('timeline-jump-today'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 30),
                    ),
                    onPressed: () => _scrollToDate(_today.year == widget.seasonYear ? _today : _focusDate()),
                    icon: const Icon(Icons.my_location, size: 14),
                    label: Text(_today.year == widget.seasonYear ? '오늘로' : '일정 위치', style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  _legendDot(kStageShipColor, '출고'),
                  _legendDot(kStageSowColor, '파종·육묘'),
                  _legendDot(kStageTransplantColor, '정식·재배'),
                  _legendDot(kStageHarvestColor, '수확'),
                  _legendDot(kStageCheckColor, '확인'),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: kHangyeolDivider),
        // 고정 월 캘린더 헤더
        SizedBox(
          height: 36,
          child: Row(
            children: [
              Container(
                width: labelWidth,
                height: 36,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: const BoxDecoration(
                  color: kHangyeolSurface,
                  border: Border(
                    right: BorderSide(color: kHangyeolBorder),
                    bottom: BorderSide(color: kHangyeolDivider),
                  ),
                ),
                child: Text(
                  '품종 · 농가 (${widget.rows.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kHangyeolInk),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _headerScroll,
                  scrollDirection: Axis.horizontal,
                  physics: const ClampingScrollPhysics(),
                  child: SizedBox(
                    width: trackWidth,
                    height: 36,
                    child: CustomPaint(
                      painter: _TimelineHeaderPainter(
                        year: widget.seasonYear,
                        rangeStart: _rangeStart,
                        dayWidth: _dayWidth,
                        today: _today,
                        zoom: _zoom,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        // 본문 타임라인 행 (좌측 고정 + 우측 가로 스크롤 동기화)
        Expanded(
          child: widget.rows.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('조건에 맞는 작황현황이 없습니다.', style: TextStyle(color: kHangyeolMuted)),
                  ),
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 좌측 고정 라벨 컬럼 & 우측 가로스크롤을 하나의 세로 ListView로 묶기 위해
                    // 수평 SingleChildScrollView가 우측 영역 전체를 감싸고 세로는 공용 ScrollController로 동기화하는 대신,
                    // 더 단순하고 60fps 락스텝인 방식: 전체 세로 스크롤 안에 좌/우를 분리하는 대신
                    // CustomScroll + SingleChildScrollView 조합으로 구현
                    Expanded(
                      child: _SyncedTimelineBody(
                        rows: widget.rows,
                        labelWidth: labelWidth,
                        trackWidth: trackWidth,
                        rowHeight: rowHeight,
                        rangeStart: _rangeStart,
                        dayWidth: _dayWidth,
                        today: _today,
                        hScroll: _hScroll,
                        onToggleLot: widget.onToggleLot,
                        onTapItem: widget.onTapItem,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _SyncedTimelineBody extends StatefulWidget {
  const _SyncedTimelineBody({
    required this.rows,
    required this.labelWidth,
    required this.trackWidth,
    required this.rowHeight,
    required this.rangeStart,
    required this.dayWidth,
    required this.today,
    required this.hScroll,
    required this.onToggleLot,
    required this.onTapItem,
  });

  final List<CropDisplayRow> rows;
  final double labelWidth;
  final double trackWidth;
  final double rowHeight;
  final DateTime rangeStart;
  final double dayWidth;
  final DateTime today;
  final ScrollController hScroll;
  final ValueChanged<String> onToggleLot;
  final ValueChanged<CropStatusItem> onTapItem;

  @override
  State<_SyncedTimelineBody> createState() => _SyncedTimelineBodyState();
}

class _SyncedTimelineBodyState extends State<_SyncedTimelineBody> {
  final _leftV = ScrollController();
  final _rightV = ScrollController();
  bool _syncingV = false;

  @override
  void initState() {
    super.initState();
    _leftV.addListener(() {
      if (_syncingV || !_rightV.hasClients) return;
      _syncingV = true;
      _rightV.jumpTo(_leftV.offset.clamp(0.0, _rightV.position.maxScrollExtent));
      _syncingV = false;
    });
    _rightV.addListener(() {
      if (_syncingV || !_leftV.hasClients) return;
      _syncingV = true;
      _leftV.jumpTo(_rightV.offset.clamp(0.0, _leftV.position.maxScrollExtent));
      _syncingV = false;
    });
  }

  @override
  void dispose() {
    _leftV.dispose();
    _rightV.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // 좌측 고정 라벨 리스트
        SizedBox(
          width: widget.labelWidth,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: kHangyeolCanvas,
              border: Border(right: BorderSide(color: kHangyeolBorder)),
            ),
            child: ListView.builder(
              controller: _leftV,
              padding: const EdgeInsets.only(bottom: 64),
              itemCount: widget.rows.length,
              itemExtent: widget.rowHeight,
              itemBuilder: (context, index) {
                final row = widget.rows[index];
                final item = row.item;
                final isLot = item.isLot;
                return InkWell(
                  key: Key('timeline-label-${item.id}'),
                  onTap: () => widget.onTapItem(item),
                  child: Container(
                    padding: EdgeInsets.fromLTRB(row.depth > 0 ? 14 : 8, 5, 6, 5),
                    decoration: BoxDecoration(
                      color: isLot ? const Color(0xfff5f9f6) : kHangyeolCanvas,
                      border: const Border(bottom: BorderSide(color: kHangyeolDivider, width: 0.7)),
                    ),
                    child: Row(
                      children: [
                        if (isLot && row.childCount > 0)
                          InkWell(
                            key: Key('timeline-toggle-${item.id}'),
                            onTap: () => widget.onToggleLot(item.id),
                            borderRadius: BorderRadius.circular(12),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                row.expanded ? Icons.expand_more : Icons.chevron_right,
                                size: 17,
                                color: kHangyeolPrimary,
                              ),
                            ),
                          )
                        else if (row.depth > 0)
                          const Padding(
                            padding: EdgeInsets.only(right: 4),
                            child: Text('└', style: TextStyle(fontSize: 12, color: kHangyeolSubtle)),
                          ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      isLot ? item.shortCropVariety : item.displayTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: isLot ? 12.5 : 12.5,
                                        fontWeight: isLot ? FontWeight.w700 : FontWeight.w600,
                                        color: kHangyeolInk,
                                      ),
                                    ),
                                  ),
                                  if (item.outcome != '진행중')
                                    Container(
                                      width: 7,
                                      height: 7,
                                      margin: const EdgeInsets.only(left: 3),
                                      decoration: BoxDecoration(
                                        color: outcomeChipFg(item.outcome),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isLot
                                    ? '${item.sourceName}${row.childCount > 0 ? ' · ${row.childCount}농가' : ''}'
                                    : '${item.shortCropVariety}${item.quantityText.isNotEmpty ? ' · ${item.quantityText}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: kHangyeolMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        // 우측 가로 스크롤 타임라인 트랙
        Expanded(
          child: SingleChildScrollView(
            controller: widget.hScroll,
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            child: SizedBox(
              width: widget.trackWidth,
              child: ListView.builder(
                controller: _rightV,
                padding: const EdgeInsets.only(bottom: 64),
                itemCount: widget.rows.length,
                itemExtent: widget.rowHeight,
                itemBuilder: (context, index) {
                  final row = widget.rows[index];
                  final timeline = CropVisualTimeline.build(row.item, parent: row.parent, now: widget.today);
                  return InkWell(
                    key: Key('timeline-track-${row.item.id}'),
                    onTap: () => widget.onTapItem(row.item),
                    child: CustomPaint(
                      size: Size(widget.trackWidth, widget.rowHeight),
                      painter: _TimelineRowPainter(
                        item: row.item,
                        timeline: timeline,
                        rangeStart: widget.rangeStart,
                        dayWidth: widget.dayWidth,
                        today: widget.today,
                        isLot: row.item.isLot,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimelineHeaderPainter extends CustomPainter {
  _TimelineHeaderPainter({
    required this.year,
    required this.rangeStart,
    required this.dayWidth,
    required this.today,
    required this.zoom,
  });

  final int year;
  final DateTime rangeStart;
  final double dayWidth;
  final DateTime today;
  final CropTimelineZoom zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final bgEven = Paint()..color = kHangyeolCanvas;
    final bgOdd = Paint()..color = const Color(0xfff6f9f7);
    final borderPaint = Paint()
      ..color = kHangyeolDivider
      ..strokeWidth = 1;

    for (var m = 1; m <= 12; m++) {
      final start = DateTime(year, m, 1);
      final next = DateTime(year, m + 1, 1);
      final x1 = start.difference(rangeStart).inDays * dayWidth;
      final x2 = next.difference(rangeStart).inDays * dayWidth;
      canvas.drawRect(Rect.fromLTRB(x1, 0, x2, size.height), m.isOdd ? bgOdd : bgEven);
      canvas.drawLine(Offset(x1, 0), Offset(x1, size.height), borderPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: '$m월',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: kHangyeolInk),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x1 + 6, zoom == CropTimelineZoom.month ? 3 : (size.height - tp.height) / 2));

      // 월간 줌일 때 10일·20일 보조 눈금 표시
      if (zoom == CropTimelineZoom.month) {
        for (final d in const [10, 20]) {
          final dx = DateTime(year, m, d).difference(rangeStart).inDays * dayWidth;
          final subTp = TextPainter(
            text: TextSpan(text: '$d일', style: const TextStyle(fontSize: 10, color: kHangyeolSubtle)),
            textDirection: TextDirection.ltr,
          )..layout();
          subTp.paint(canvas, Offset(dx + 2, 19));
        }
      }
    }

    // 하단 구분선
    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), borderPaint);

    // 오늘 배지
    if (today.year == year) {
      final tx = (today.difference(rangeStart).inDays + 0.5) * dayWidth;
      final todayPaint = Paint()
        ..color = const Color(0xffdc2626)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset(tx, 0), Offset(tx, size.height), todayPaint);
      final badgeRect = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(tx, 10), width: 32, height: 15), const Radius.circular(8));
      canvas.drawRRect(badgeRect, Paint()..color = const Color(0xffdc2626));
      final tp = TextPainter(
        text: const TextSpan(text: '오늘', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(tx - tp.width / 2, 10 - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineHeaderPainter old) =>
      old.year != year || old.dayWidth != dayWidth || old.today != today || old.zoom != zoom;
}

class _TimelineRowPainter extends CustomPainter {
  _TimelineRowPainter({
    required this.item,
    required this.timeline,
    required this.rangeStart,
    required this.dayWidth,
    required this.today,
    required this.isLot,
  });

  final CropStatusItem item;
  final CropVisualTimeline timeline;
  final DateTime rangeStart;
  final double dayWidth;
  final DateTime today;
  final bool isLot;

  double _x(DateTime d) => (d.difference(rangeStart).inDays + 0.5) * dayWidth;

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    final total = (p2.dx - p1.dx).abs();
    const dash = 6.0;
    const gap = 4.0;
    var cur = 0.0;
    while (cur < total) {
      final next = math.min(cur + dash, total);
      canvas.drawLine(Offset(p1.dx + cur, p1.dy), Offset(p1.dx + next, p1.dy), paint);
      cur += dash + gap;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final year = rangeStart.year;
    final oddBg = Paint()..color = isLot ? const Color(0xfff1f7f3) : const Color(0xfffafcfb);
    final evenBg = Paint()..color = isLot ? const Color(0xfff6faf7) : kHangyeolCanvas;
    final gridPaint = Paint()
      ..color = kHangyeolDivider
      ..strokeWidth = 0.7;

    // 월별 배경 + 세로선
    for (var m = 1; m <= 12; m++) {
      final x1 = DateTime(year, m, 1).difference(rangeStart).inDays * dayWidth;
      final x2 = DateTime(year, m + 1, 1).difference(rangeStart).inDays * dayWidth;
      canvas.drawRect(Rect.fromLTRB(x1, 0, x2, size.height), m.isOdd ? oddBg : evenBg);
      canvas.drawLine(Offset(x1, 0), Offset(x1, size.height), gridPaint);
    }

    // 하단 구분선
    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), gridPaint);

    // 오늘 세로 기준선
    if (today.year == year) {
      final tx = _x(today);
      canvas.drawLine(
        Offset(tx, 0),
        Offset(tx, size.height),
        Paint()
          ..color = const Color(0x55dc2626)
          ..strokeWidth = 1.4,
      );
    }

    final cy = size.height * 0.54;

    // 1. 구간 연결 선/바 그리기 (파종→정식, 정식→수확 등)
    for (final seg in timeline.segments) {
      final x1 = _x(seg.start).clamp(0.0, size.width);
      final x2 = _x(seg.end).clamp(0.0, size.width);
      if (x2 <= x1) continue;

      if (seg.dashed) {
        final p = Paint()
          ..color = seg.color.withValues(alpha: 0.75)
          ..strokeWidth = 5.0
          ..strokeCap = StrokeCap.round;
        _drawDashedLine(canvas, Offset(x1, cy), Offset(x2, cy), p);
      } else {
        final barRect = RRect.fromRectAndRadius(
          Rect.fromLTRB(x1, cy - 4.5, x2, cy + 4.5),
          const Radius.circular(4.5),
        );
        final barPaint = Paint()
          ..color = seg.openEnded ? seg.color.withValues(alpha: 0.35) : seg.color.withValues(alpha: 0.85);
        canvas.drawRRect(barRect, barPaint);
        if (seg.openEnded) {
          // 진행중 선 테두리 + 화살촉
          canvas.drawLine(
            Offset(x1, cy),
            Offset(x2, cy),
            Paint()
              ..color = seg.color
              ..strokeWidth = 2.4
              ..strokeCap = StrokeCap.round,
          );
          final arrow = Path()
            ..moveTo(x2, cy)
            ..lineTo(x2 - 6, cy - 4)
            ..lineTo(x2 - 6, cy + 4)
            ..close();
          canvas.drawPath(arrow, Paint()..color = seg.color);
        }
      }
    }

    // 2. 대략/기간 일정(예: 9월초, 9/5~10) 폭 바 + 마일스톤 점 + 라벨
    double lastLabelEnd = -999;
    for (final pt in timeline.points) {
      final s = pt.span.startDate;
      final e = pt.span.endDate ?? s;
      if (s == null || e == null) continue;
      final sx = _x(s).clamp(4.0, size.width - 4.0);
      final ex = _x(e).clamp(4.0, size.width - 4.0);

      // 기간형 마일스톤은 반투명 필 바 표시
      if (ex - sx >= 5) {
        final spanRect = RRect.fromRectAndRadius(
          Rect.fromLTRB(sx, cy - 7, ex, cy + 7),
          const Radius.circular(7),
        );
        canvas.drawRRect(
          spanRect,
          Paint()..color = pt.color.withValues(alpha: pt.span.planned ? 0.22 : 0.34),
        );
        canvas.drawRRect(
          spanRect,
          Paint()
            ..color = pt.color.withValues(alpha: 0.85)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }

      // 마일스톤 점
      final cx = (sx + ex) / 2;
      final radius = pt.inherited ? 4.2 : 5.6;
      canvas.drawCircle(Offset(cx, cy), radius + 1.5, Paint()..color = Colors.white);
      if (pt.span.planned || pt.inherited) {
        canvas.drawCircle(
          Offset(cx, cy),
          radius,
          Paint()
            ..color = pt.color.withValues(alpha: pt.inherited ? 0.55 : 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      } else {
        canvas.drawCircle(Offset(cx, cy), radius, Paint()..color = pt.color);
      }

      // 점 위 짧은 라벨 (겹침 방지)
      final text = '${pt.span.displayLabel} ${pt.stageLabel}';
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: pt.inherited ? FontWeight.w500 : FontWeight.w700,
            color: pt.inherited ? kHangyeolSubtle : pt.color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelLeft = math.max(4.0, math.min(cx - tp.width / 2, size.width - tp.width - 4));
      if (labelLeft > lastLabelEnd + 4) {
        tp.paint(canvas, Offset(labelLeft, 5));
        lastLabelEnd = labelLeft + tp.width;
      }
    }

    // 3. 캘린더 날짜가 아예 없는 건 (예: '가지 넘버원', '내년 예정') 안내 배지
    if (!timeline.hasAnyCalendarDate) {
      final tbdText = timeline.points.isNotEmpty
          ? timeline.points.map((p) => '${p.stageLabel}: ${p.span.displayLabel}').join(' · ')
          : (item.outcome != '진행중' ? '[${item.outcome}] ${item.memo.split('\n').first}' : '일정 미입력 · 탭하여 날짜 추가');
      final anchorX = today.year == year ? math.max(12.0, _x(today) - 60) : 24.0;
      final tp = TextPainter(
        text: TextSpan(
          text: tbdText,
          style: const TextStyle(fontSize: 11, color: kHangyeolMuted, fontWeight: FontWeight.w500),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 260);
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(anchorX, cy - 11, tp.width + 16, 22),
        const Radius.circular(11),
      );
      canvas.drawRRect(pill, Paint()..color = outcomeChipBg(item.outcome));
      tp.paint(canvas, Offset(anchorX + 8, cy - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _TimelineRowPainter old) =>
      old.item != item || old.dayWidth != dayWidth || old.today != today;
}

/// 캘린더 앱처럼 월간 달력 격자 위에 파종·정식·수확 일정 바를 보여주고 날짜별 상세를 바로 여는 뷰.
class CropCalendarView extends StatefulWidget {
  const CropCalendarView({
    super.key,
    required this.items,
    required this.byId,
    required this.seasonYear,
    required this.onTapItem,
    this.now,
  });

  final List<CropStatusItem> items;
  final Map<String, CropStatusItem> byId;
  final int seasonYear;
  final ValueChanged<CropStatusItem> onTapItem;
  final DateTime? now;

  @override
  State<CropCalendarView> createState() => _CropCalendarViewState();
}

class _CropCalendarViewState extends State<CropCalendarView> {
  late DateTime _month;
  late DateTime _selected;

  DateTime get _today => cropDateOnly(widget.now ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _initMonth();
  }

  void _initMonth() {
    final t = _today;
    if (t.year == widget.seasonYear) {
      _month = DateTime(t.year, t.month, 1);
      _selected = t;
      return;
    }
    // 해당 연도에 일정이 있는 첫 월(또는 8월)로 이동
    final dated = <DateTime>[];
    for (final i in widget.items) {
      for (final d in [i.transplantDate, i.sowDate, i.harvestDate, i.shipDate, i.nextCheckDate]) {
        if (d?.startDate != null && d!.startDate!.year == widget.seasonYear) {
          dated.add(d.startDate!);
        }
      }
    }
    if (dated.isNotEmpty) {
      dated.sort();
      final pick = dated[dated.length ~/ 2];
      _month = DateTime(pick.year, pick.month, 1);
      _selected = pick;
    } else {
      _month = DateTime(widget.seasonYear, 8, 1);
      _selected = DateTime(widget.seasonYear, 8, 1);
    }
  }

  @override
  void didUpdateWidget(covariant CropCalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seasonYear != widget.seasonYear) {
      _initMonth();
    }
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
      _selected = _month;
    });
  }

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(_month.year, _month.month, 1);
    final leadingEmpty = firstOfMonth.weekday % 7; // Sunday = 0
    final gridStart = firstOfMonth.subtract(Duration(days: leadingEmpty));
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final totalCells = ((leadingEmpty + daysInMonth) / 7).ceil() * 7;
    final selectedEvents = cropEventsForDay(widget.items, _selected, byId: widget.byId);

    return Column(
      children: [
        // 월 이동 헤더
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
          child: Row(
            children: [
              IconButton(
                key: const Key('calendar-prev-month'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${_month.year}년 ${_month.month}월',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kHangyeolInk),
              ),
              IconButton(
                key: const Key('calendar-next-month'),
                visualDensity: VisualDensity.compact,
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
              const Spacer(),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  minimumSize: const Size(0, 30),
                ),
                onPressed: () => setState(() {
                  _month = DateTime(_today.year, _today.month, 1);
                  _selected = _today;
                }),
                child: const Text('오늘', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        // 요일 헤더
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              for (final (idx, label) in const ['일', '월', '화', '수', '목', '금', '토'].indexed)
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: idx == 0
                              ? const Color(0xffdc2626)
                              : idx == 6
                                  ? const Color(0xff2563eb)
                                  : kHangyeolMuted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: kHangyeolDivider),
        // 달력 격자 + 선택 날짜 일정 목록
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 64),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: totalCells,
                  itemBuilder: (context, index) {
                    final day = gridStart.add(Duration(days: index));
                    final inMonth = day.month == _month.month;
                    final isToday = day == _today;
                    final isSelected = day == _selected;
                    final events = cropEventsForDay(widget.items, day, byId: widget.byId);

                    return InkWell(
                      key: Key('calendar-day-${formatIsoDate(day)}'),
                      onTap: () => setState(() => _selected = day),
                      child: Container(
                        margin: const EdgeInsets.all(1),
                        padding: const EdgeInsets.fromLTRB(2, 3, 2, 2),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? kHangyeolTint
                              : inMonth
                                  ? kHangyeolCanvas
                                  : const Color(0xfff7f9f8),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? kHangyeolPrimary
                                : isToday
                                    ? const Color(0xffdc2626)
                                    : kHangyeolDivider,
                            width: isSelected || isToday ? 1.3 : 0.6,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.topCenter,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: isToday
                                    ? BoxDecoration(color: const Color(0xffdc2626), borderRadius: BorderRadius.circular(10))
                                    : null,
                                child: Text(
                                  '${day.day}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: isToday || isSelected ? FontWeight.w700 : FontWeight.w500,
                                    color: isToday
                                        ? Colors.white
                                        : !inMonth
                                            ? kHangyeolSubtle.withValues(alpha: 0.5)
                                            : day.weekday == DateTime.sunday
                                                ? const Color(0xffdc2626)
                                                : day.weekday == DateTime.saturday
                                                    ? const Color(0xff2563eb)
                                                    : kHangyeolInk,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            for (final ev in events.take(2))
                              Container(
                                margin: const EdgeInsets.only(bottom: 1.5),
                                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                                decoration: BoxDecoration(
                                  color: ev.planned ? ev.color.withValues(alpha: 0.16) : ev.color.withValues(alpha: 0.88),
                                  borderRadius: BorderRadius.horizontal(
                                    left: Radius.circular(!ev.isMultiDay || ev.isRangeStart ? 4 : 0),
                                    right: Radius.circular(!ev.isMultiDay || ev.isRangeEnd ? 4 : 0),
                                  ),
                                ),
                                child: Text(
                                  '${ev.stageLabel} ${ev.item.farmName.isNotEmpty ? ev.item.farmName : ev.item.crop}',
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w600,
                                    color: ev.planned ? ev.color : Colors.white,
                                  ),
                                ),
                              ),
                            if (events.length > 2)
                              Text(
                                '+${events.length - 2}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: kHangyeolMuted),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1, color: kHangyeolDivider),
              // 선택한 날짜 일정 목록
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Text(
                  '${_selected.month}월 ${_selected.day}일 일정 (${selectedEvents.length}건)',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                ),
              ),
              if (selectedEvents.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 6, 14, 16),
                  child: Text('선택한 날짜에 등록된 일정이 없습니다.', style: TextStyle(fontSize: 12.5, color: kHangyeolMuted)),
                )
              else
                for (final ev in selectedEvents)
                  InkWell(
                    onTap: () => widget.onTapItem(ev.item),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: kHangyeolSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border(left: BorderSide(color: ev.color, width: 4)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: ev.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              ev.stageLabel,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ev.color),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${ev.item.displayTitle} · ${ev.item.shortCropVariety}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kHangyeolInk),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${ev.dateLabel}${ev.item.quantityText.isNotEmpty ? ' · ${ev.item.quantityText}' : ''}${ev.item.memo.isNotEmpty ? ' · ${ev.item.memo.split('\n').first}' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18, color: kHangyeolSubtle),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
