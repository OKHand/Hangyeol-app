import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../ui/hangyeol_theme.dart';
import 'crop_status_models.dart';

enum CropTimelineZoom { season, quarter, month }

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

/// 리스트 뷰 · 캘린더 하단 상세 · 타임라인 미정 영역에서 공통 사용하는 풀 정보 카드.
class CropStatusRichCard extends StatelessWidget {
  const CropStatusRichCard({
    super.key,
    required this.item,
    this.parent,
    this.depth = 0,
    this.childCount = 0,
    this.expanded = true,
    this.highlightBadge,
    this.highlightColor,
    this.onToggleExpand,
    this.onTap,
    this.now,
  });

  final CropStatusItem item;
  final CropStatusItem? parent;
  final int depth;
  final int childCount;
  final bool expanded;
  final String? highlightBadge;
  final Color? highlightColor;
  final VoidCallback? onToggleExpand;
  final VoidCallback? onTap;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final tl = CropVisualTimeline.build(item, parent: parent, now: now);
    final isLot = item.isLot;
    final metaParts = <String>[
      if (item.quantityText.isNotEmpty) item.quantityText,
      if (item.cultivationType.isNotEmpty) item.cultivationType,
      if (item.controlVariety.isNotEmpty) '대비종: ${item.controlVariety}',
      if (!isLot && item.sourceName.isNotEmpty && item.sourceName != item.farmName) '출고처: ${item.sourceName}',
    ];

    return Container(
      margin: EdgeInsets.fromLTRB(depth > 0 ? 14 : 0, 3, 0, 3),
      decoration: BoxDecoration(
        color: isLot ? const Color(0xfff4f8f5) : kHangyeolCanvas,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: isLot ? kHangyeolChipBorder : kHangyeolDivider),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (isLot && childCount > 0 && onToggleExpand != null)
                    InkWell(
                      onTap: onToggleExpand,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(expanded ? Icons.expand_more : Icons.chevron_right, size: 18, color: kHangyeolPrimary),
                      ),
                    )
                  else if (depth > 0)
                    const Padding(
                      padding: EdgeInsets.only(right: 5),
                      child: Text('└', style: TextStyle(fontSize: 12, color: kHangyeolSubtle)),
                    ),
                  if (highlightBadge != null && highlightBadge!.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: (highlightColor ?? kHangyeolPrimary).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        highlightBadge!,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: highlightColor ?? kHangyeolPrimary,
                        ),
                      ),
                    ),
                  ],
                  Expanded(
                    child: Text(
                      item.rowHeadline(childCount: childCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: outcomeChipBg(item.outcome),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      item.outcome,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: outcomeChipFg(item.outcome)),
                    ),
                  ),
                ],
              ),
              if (tl.points.isNotEmpty) ...[
                const SizedBox(height: 5),
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (final pt in tl.points)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: pt.color.withValues(alpha: pt.inherited ? 0.08 : 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${pt.stageLabel} ${pt.span.displayLabel}${pt.inherited ? '(묶음)' : ''}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: pt.inherited ? FontWeight.w500 : FontWeight.w700,
                            color: pt.color,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (metaParts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    metaParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted),
                  ),
                ),
              if (item.todoMemo.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '할 일: ${item.todoMemo}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xff92400e)),
                  ),
                ),
              if (item.memo.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    item.memo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: kHangyeolMuted, height: 1.35),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 모바일 시인성을 극대화한 풀-폭 스택형 생육 타임라인 뷰.
/// - 실제 일정이 존재하는 활성 월 범위(예: 4월~11월)에 자동 맞춤 (빈 1~2월 화면 제거)
/// - 상단: 풀-폭 작물·품종·농가·일정 텍스트 (잘림 없음)
/// - 하단: 고정 월 눈금자에 정확히 정렬된 굵은 생육 구간 선/바 (출고→파종→정식→수확)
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
  CropTimelineZoom _zoom = CropTimelineZoom.season;
  bool _syncing = false;
  bool _showUndated = true;
  int _lastRowCount = 0;

  DateTime get _today => cropDateOnly(widget.now ?? DateTime.now());

  Map<String, CropStatusItem> get _byId => {for (final r in widget.rows) r.item.id: r.item};

  ({DateTime start, DateTime end}) get _bounds {
    final active = cropTimelineActiveBounds(
      widget.rows.map((r) => r.item).toList(),
      widget.seasonYear,
      byId: _byId,
      now: _today,
    );
    // 월 줌·분기 줌에서 오늘이 같은 연도면 오늘까지 포함
    if (_today.year == widget.seasonYear) {
      final start = _today.isBefore(active.start) ? DateTime(widget.seasonYear, _today.month, 1) : active.start;
      final end = _today.isAfter(active.end) ? DateTime(widget.seasonYear, _today.month + 1, 0) : active.end;
      return (start: start, end: end);
    }
    return active;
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
  }

  @override
  void didUpdateWidget(covariant CropTimelineView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.rows.length != _lastRowCount || oldWidget.seasonYear != widget.seasonYear) {
      _lastRowCount = widget.rows.length;
      if (_zoom != CropTimelineZoom.season) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFocus(animate: false));
      }
    }
  }

  DateTime _focusDate() {
    final anchors = <DateTime>[];
    for (final row in widget.rows) {
      final tl = CropVisualTimeline.build(row.item, parent: row.parent, now: _today);
      for (final p in tl.points) {
        if (p.anchor != null && p.anchor!.year == widget.seasonYear) anchors.add(p.anchor!);
      }
    }
    if (anchors.isNotEmpty) {
      anchors.sort();
      // 오늘 근처 일정이 있으면 오늘 기준, 아니면 일정이 가장 밀집한 중앙 위치로 이동
      if (_today.year == widget.seasonYear &&
          anchors.any((d) => (d.difference(_today).inDays).abs() <= 45)) {
        return _today;
      }
      return anchors[anchors.length ~/ 2];
    }
    return _today.year == widget.seasonYear ? _today : DateTime(widget.seasonYear, 7, 1);
  }

  void _scrollToDate(DateTime target, {required double dayWidth, required DateTime rangeStart, required int totalDays, bool animate = true}) {
    if (!_hScroll.hasClients) return;
    final dayIdx = target.difference(rangeStart).inDays.clamp(0, totalDays - 1);
    final viewport = _hScroll.position.viewportDimension;
    final desired = (dayIdx * dayWidth - viewport * 0.35).clamp(0.0, _hScroll.position.maxScrollExtent);
    if (animate) {
      _hScroll.animateTo(desired, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
    } else {
      _hScroll.jumpTo(desired);
    }
  }

  void _scrollToFocus({bool animate = true}) {
    if (!_hScroll.hasClients) return;
    final bounds = _bounds;
    final totalDays = bounds.end.difference(bounds.start).inDays + 1;
    final dayWidth = _zoom == CropTimelineZoom.month ? 13.0 : 5.6;
    _scrollToDate(_focusDate(), dayWidth: dayWidth, rangeStart: bounds.start, totalDays: totalDays, animate: animate);
  }

  @override
  void dispose() {
    _hScroll.dispose();
    _headerScroll.dispose();
    super.dispose();
  }

  Widget _legendDot(Color color, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 3),
          Text(label, style: const TextStyle(fontSize: 10.5, color: kHangyeolMuted, fontWeight: FontWeight.w600)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final bounds = _bounds;
    final totalDays = math.max(1, bounds.end.difference(bounds.start).inDays + 1);

    // 날짜가 있는 행(또는 하위 농가 중 날짜가 있는 묶음)을 상단에, 미정·메모 중심 행은 하단에 정돈
    final datedIds = <String>{};
    for (final row in widget.rows) {
      final tl = CropVisualTimeline.build(row.item, parent: row.parent, now: _today);
      if (tl.hasAnyCalendarDate) {
        datedIds.add(row.item.id);
        if (row.item.parentId.isNotEmpty) datedIds.add(row.item.parentId);
      }
    }
    final datedRows = widget.rows.where((r) => datedIds.contains(r.item.id)).toList();
    final undatedRows = widget.rows.where((r) => !datedIds.contains(r.item.id)).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;
        final double trackWidth;
        final double dayWidth;
        switch (_zoom) {
          case CropTimelineZoom.season:
            trackWidth = viewportWidth;
            dayWidth = trackWidth / totalDays;
            break;
          case CropTimelineZoom.quarter:
            dayWidth = 5.6;
            trackWidth = math.max(viewportWidth, totalDays * dayWidth);
            break;
          case CropTimelineZoom.month:
            dayWidth = 13.0;
            trackWidth = math.max(viewportWidth, totalDays * dayWidth);
            break;
        }
        final isScrollable = trackWidth > viewportWidth + 1;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1줄: 줌 전환 바 (시즌전체 / 분기 / 월간 / 이동)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
              child: Row(
                children: [
                  for (final entry in const [
                    (CropTimelineZoom.season, '시즌전체'),
                    (CropTimelineZoom.quarter, '분기'),
                    (CropTimelineZoom.month, '월간'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: InkWell(
                        key: Key('timeline-zoom-${entry.$1.name}'),
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() => _zoom = entry.$1);
                          if (entry.$1 != CropTimelineZoom.season) {
                            WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFocus(animate: false));
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: _zoom == entry.$1 ? kHangyeolPrimary : kHangyeolSurface,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            entry.$2,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _zoom == entry.$1 ? Colors.white : kHangyeolInk,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (isScrollable)
                    InkWell(
                      key: const Key('timeline-jump-today'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _scrollToDate(
                        _today.year == widget.seasonYear ? _today : _focusDate(),
                        dayWidth: dayWidth,
                        rangeStart: bounds.start,
                        totalDays: totalDays,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          border: Border.all(color: kHangyeolBorder),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text('이동', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: kHangyeolPrimary)),
                      ),
                    ),
                ],
              ),
            ),
            // 2줄: 풀-폭 7색 무지개 범례 (모바일에서도 출고·파종·모종出·정식·수확~完·확인·기타 잘림 없이 전부 표시)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 1, 10, 4),
              child: SingleChildScrollView(
                key: const Key('timeline-legend-bar'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _legendDot(kStageShipColor, '출고'),
                    const SizedBox(width: 8),
                    _legendDot(kStageSowColor, '파종'),
                    const SizedBox(width: 8),
                    _legendDot(kStageSeedlingShipColor, '모종出'),
                    const SizedBox(width: 8),
                    _legendDot(kStageTransplantColor, '정식'),
                    const SizedBox(width: 8),
                    _legendDot(kStageHarvestColor, '수확~完'),
                    const SizedBox(width: 8),
                    _legendDot(kStageCheckColor, '확인'),
                    const SizedBox(width: 8),
                    _legendDot(kStageEtcColor, '기타'),
                  ],
                ),
              ),
            ),
            // 고정 월 캘린더 눈금자 (풀 폭!)
            SizedBox(
              height: 28,
              child: SingleChildScrollView(
                controller: _headerScroll,
                scrollDirection: Axis.horizontal,
                physics: isScrollable ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
                child: SizedBox(
                  width: trackWidth,
                  height: 28,
                  child: CustomPaint(
                    painter: _SeasonRulerPainter(
                      rangeStart: bounds.start,
                      rangeEnd: bounds.end,
                      dayWidth: dayWidth,
                      today: _today,
                      showSubDays: _zoom == CropTimelineZoom.month,
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: kHangyeolDivider),
            // 본문 타임라인 카드 리스트
            Expanded(
              child: widget.rows.isEmpty
                  ? const Center(child: Text('조건에 맞는 작황현황이 없습니다.', style: TextStyle(color: kHangyeolMuted)))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 72),
                      children: [
                        if (datedRows.isNotEmpty)
                          SingleChildScrollView(
                            controller: _hScroll,
                            scrollDirection: Axis.horizontal,
                            physics: isScrollable ? const ClampingScrollPhysics() : const NeverScrollableScrollPhysics(),
                            child: SizedBox(
                              width: trackWidth,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final row in datedRows)
                                    _StackedTimelineRow(
                                      row: row,
                                      rangeStart: bounds.start,
                                      rangeEnd: bounds.end,
                                      dayWidth: dayWidth,
                                      trackWidth: trackWidth,
                                      today: _today,
                                      onToggleLot: widget.onToggleLot,
                                      onTapItem: widget.onTapItem,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        // 날짜 미입력·예정·평가 메모 항목 섹션
                        if (undatedRows.isNotEmpty) ...[
                          InkWell(
                            onTap: () => setState(() => _showUndated = !_showUndated),
                            child: Container(
                              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: kHangyeolSurface,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(_showUndated ? Icons.expand_more : Icons.chevron_right, size: 18, color: kHangyeolPrimary),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      '일정 미입력 · 예정 / 평가 메모 (${undatedRows.length}건)',
                                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_showUndated)
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              child: Column(
                                children: [
                                  for (final row in undatedRows)
                                    CropStatusRichCard(
                                      key: Key('timeline-label-${row.item.id}'),
                                      item: row.item,
                                      parent: row.parent,
                                      depth: row.depth,
                                      childCount: row.childCount,
                                      expanded: row.expanded,
                                      now: _today,
                                      onToggleExpand: row.item.isLot && row.childCount > 0
                                          ? () => widget.onToggleLot(row.item.id)
                                          : null,
                                      onTap: () => widget.onTapItem(row.item),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _StackedTimelineRow extends StatelessWidget {
  const _StackedTimelineRow({
    required this.row,
    required this.rangeStart,
    required this.rangeEnd,
    required this.dayWidth,
    required this.trackWidth,
    required this.today,
    required this.onToggleLot,
    required this.onTapItem,
  });

  final CropDisplayRow row;
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final double dayWidth;
  final double trackWidth;
  final DateTime today;
  final ValueChanged<String> onToggleLot;
  final ValueChanged<CropStatusItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    final item = row.item;
    final isLot = item.isLot;
    final tl = CropVisualTimeline.build(item, parent: row.parent, now: today);
    final ownPoints = tl.points.where((p) => !p.inherited).toList();

    return InkWell(
      key: Key('timeline-label-${item.id}'),
      onTap: () => onTapItem(item),
      child: Container(
        decoration: BoxDecoration(
          color: isLot ? const Color(0xfff4f8f5) : kHangyeolCanvas,
          border: Border(
            left: row.depth > 0 ? const BorderSide(color: kHangyeolTint, width: 4) : BorderSide.none,
            bottom: const BorderSide(color: kHangyeolDivider, width: 0.8),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1단: 잘림 없는 풀-폭 제목 + 평가 뱃지
            Padding(
              padding: EdgeInsets.fromLTRB(row.depth > 0 ? 12 : 10, 6, 10, ownPoints.isNotEmpty ? 2 : 1),
              child: Row(
                children: [
                  if (isLot && row.childCount > 0)
                    InkWell(
                      key: Key('timeline-toggle-${item.id}'),
                      onTap: () => onToggleLot(item.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(row.expanded ? Icons.expand_more : Icons.chevron_right, size: 17, color: kHangyeolPrimary),
                      ),
                    )
                  else if (row.depth > 0)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: Text('└', style: TextStyle(fontSize: 11.5, color: kHangyeolSubtle)),
                    ),
                  Expanded(
                    child: Text(
                      item.rowHeadline(childCount: row.childCount, includeQuantity: true),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isLot ? FontWeight.w700 : FontWeight.w600,
                        color: kHangyeolInk,
                      ),
                    ),
                  ),
                  if (item.outcome != '진행중') ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: outcomeChipBg(item.outcome), borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        item.outcome,
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: outcomeChipFg(item.outcome)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            // 1.5단: 단계별 7색 무지개 일정 칩 (모바일 오버플로우 방지)
            if (ownPoints.isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(row.depth > 0 ? 12 : 10, 0, 10, 2),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final pt in ownPoints)
                        Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: pt.color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${pt.stageLabel} ${pt.span.displayLabel}',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: pt.color),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            // 2단: 월 눈금자에 정확히 정렬된 생육 기간 라인/바
            SizedBox(
              height: 36,
              width: trackWidth,
              child: CustomPaint(
                key: Key('timeline-track-${item.id}'),
                painter: _StackedTimelineBarPainter(
                  timeline: tl,
                  rangeStart: rangeStart,
                  rangeEnd: rangeEnd,
                  dayWidth: dayWidth,
                  today: today,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeasonRulerPainter extends CustomPainter {
  _SeasonRulerPainter({
    required this.rangeStart,
    required this.rangeEnd,
    required this.dayWidth,
    required this.today,
    required this.showSubDays,
  });

  final DateTime rangeStart;
  final DateTime rangeEnd;
  final double dayWidth;
  final DateTime today;
  final bool showSubDays;

  @override
  void paint(Canvas canvas, Size size) {
    final bgOdd = Paint()..color = const Color(0xfff3f7f4);
    final bgEven = Paint()..color = kHangyeolCanvas;
    final linePaint = Paint()
      ..color = kHangyeolDivider
      ..strokeWidth = 0.9;

    var cur = DateTime(rangeStart.year, rangeStart.month, 1);
    while (!cur.isAfter(rangeEnd)) {
      final next = DateTime(cur.year, cur.month + 1, 1);
      final x1 = cur.difference(rangeStart).inDays * dayWidth;
      final x2 = math.min(size.width, next.difference(rangeStart).inDays * dayWidth);
      canvas.drawRect(Rect.fromLTRB(x1, 0, x2, size.height), cur.month.isOdd ? bgOdd : bgEven);
      canvas.drawLine(Offset(x1, 0), Offset(x1, size.height), linePaint);

      final tp = TextPainter(
        text: TextSpan(
          text: '${cur.month}월',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kHangyeolInk),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (x2 - x1 >= tp.width + 4) {
        tp.paint(canvas, Offset(x1 + 5, (size.height - tp.height) / 2));
      }

      if (showSubDays) {
        for (final d in const [10, 20]) {
          final dx = DateTime(cur.year, cur.month, d).difference(rangeStart).inDays * dayWidth;
          final sub = TextPainter(
            text: TextSpan(text: '$d', style: const TextStyle(fontSize: 9.5, color: kHangyeolSubtle)),
            textDirection: TextDirection.ltr,
          )..layout();
          sub.paint(canvas, Offset(dx + 2, size.height - sub.height - 2));
        }
      }
      cur = next;
    }

    if (!today.isBefore(rangeStart) && !today.isAfter(rangeEnd)) {
      final tx = (today.difference(rangeStart).inDays + 0.5) * dayWidth;
      canvas.drawLine(Offset(tx, 0), Offset(tx, size.height), Paint()..color = const Color(0xffdc2626)..strokeWidth = 1.6);
      final cx = tx.clamp(18.0, size.width - 18.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, 14), width: 30, height: 15), const Radius.circular(8)),
        Paint()..color = const Color(0xffdc2626),
      );
      final tp = TextPainter(
        text: const TextSpan(text: '오늘', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, 14 - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _SeasonRulerPainter old) =>
      old.rangeStart != rangeStart || old.rangeEnd != rangeEnd || old.dayWidth != dayWidth || old.today != today;
}

class _StackedTimelineBarPainter extends CustomPainter {
  _StackedTimelineBarPainter({
    required this.timeline,
    required this.rangeStart,
    required this.rangeEnd,
    required this.dayWidth,
    required this.today,
  });

  final CropVisualTimeline timeline;
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final double dayWidth;
  final DateTime today;

  double _x(DateTime d) => (d.difference(rangeStart).inDays + 0.5) * dayWidth;

  void _drawDashedBar(Canvas canvas, double x1, double x2, double y, Color color) {
    final p = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..strokeWidth = 6.0
      ..strokeCap = StrokeCap.round;
    var cur = x1;
    while (cur < x2) {
      final end = math.min(cur + 7, x2);
      canvas.drawLine(Offset(cur, y), Offset(end, y), p);
      cur += 11;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = kHangyeolDivider.withValues(alpha: 0.7)
      ..strokeWidth = 0.7;

    // 월 세로 가이드선
    var cur = DateTime(rangeStart.year, rangeStart.month, 1);
    while (!cur.isAfter(rangeEnd)) {
      final x = cur.difference(rangeStart).inDays * dayWidth;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      cur = DateTime(cur.year, cur.month + 1, 1);
    }

    // 오늘 세로선
    if (!today.isBefore(rangeStart) && !today.isAfter(rangeEnd)) {
      final tx = _x(today);
      canvas.drawLine(Offset(tx, 0), Offset(tx, size.height), Paint()..color = const Color(0x55dc2626)..strokeWidth = 1.4);
    }

    final cy = 12.0;

    // 1. 굵고 선명한 구간 연결 바
    for (final seg in timeline.segments) {
      final x1 = _x(seg.start).clamp(6.0, size.width - 6.0);
      final x2 = _x(seg.end).clamp(6.0, size.width - 6.0);
      if (x2 <= x1 + 1) continue;

      if (seg.dashed) {
        _drawDashedBar(canvas, x1, x2, cy, seg.color);
      } else {
        final rrect = RRect.fromRectAndRadius(Rect.fromLTRB(x1, cy - 4.5, x2, cy + 4.5), const Radius.circular(4.5));
        canvas.drawRRect(rrect, Paint()..color = seg.openEnded ? seg.color.withValues(alpha: 0.30) : seg.color.withValues(alpha: 0.88));
        if (seg.openEnded) {
          canvas.drawLine(
            Offset(x1, cy),
            Offset(x2, cy),
            Paint()
              ..color = seg.color
              ..strokeWidth = 2.5
              ..strokeCap = StrokeCap.round,
          );
          final arrow = Path()
            ..moveTo(x2 + 1, cy)
            ..lineTo(x2 - 6, cy - 4)
            ..lineTo(x2 - 6, cy + 4)
            ..close();
          canvas.drawPath(arrow, Paint()..color = seg.color);
        }
      }
    }

    // 2. 마일스톤 점 + 아래쪽에 깔끔한 날짜 라벨 (겹침 방지)
    double lastLabelRight = -999;
    for (final pt in timeline.points) {
      final s = pt.span.startDate;
      final e = pt.span.endDate ?? s;
      if (s == null || e == null) continue;
      final sx = _x(s).clamp(7.0, size.width - 7.0);
      final ex = _x(e).clamp(7.0, size.width - 7.0);

      if (ex - sx >= 6) {
        final spanRect = RRect.fromRectAndRadius(Rect.fromLTRB(sx, cy - 6, ex, cy + 6), const Radius.circular(6));
        canvas.drawRRect(spanRect, Paint()..color = pt.color.withValues(alpha: pt.span.planned ? 0.22 : 0.35));
        canvas.drawRRect(
          spanRect,
          Paint()
            ..color = pt.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }

      final cx = (sx + ex) / 2;
      final radius = pt.inherited ? 4.2 : 5.5;
      canvas.drawCircle(Offset(cx, cy), radius + 1.6, Paint()..color = Colors.white);
      if (pt.span.planned || pt.inherited) {
        canvas.drawCircle(
          Offset(cx, cy),
          radius,
          Paint()
            ..color = pt.color.withValues(alpha: pt.inherited ? 0.6 : 0.95)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.0,
        );
      } else {
        canvas.drawCircle(Offset(cx, cy), radius, Paint()..color = pt.color);
      }

      // 아래쪽 날짜 라벨
      final label = pt.span.displayLabel;
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: pt.inherited ? FontWeight.w500 : FontWeight.w700,
            color: pt.inherited ? kHangyeolSubtle : pt.color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final left = (cx - tp.width / 2).clamp(4.0, size.width - tp.width - 4.0);
      if (left > lastLabelRight + 4) {
        tp.paint(canvas, Offset(left, 21));
        lastLabelRight = left + tp.width;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StackedTimelineBarPainter old) =>
      old.timeline != timeline || old.rangeStart != rangeStart || old.dayWidth != dayWidth || old.today != today;
}

/// 중복 없는 깔끔한 모바일 캘린더 + 하단에 항상 보이는 리스트형 상세 카드 패널.
/// - 월 전체/초·중·하순 일정은 달력 위 '기간·예정 일정' 바에 1회만 표시 (매일 중복 제거!)
/// - 일간 셀에는 확정·단기 일정만 단계별 컬러 뱃지(예: '정식 2', '출고 1')로 잘림 없이 표시
/// - 날짜 선택 시 바로 아래에 리스트 모드와 동일한 풀 정보 카드가 펼쳐지며, 누르면 상세 시트 오픈
class CropCalendarView extends StatefulWidget {
  const CropCalendarView({
    super.key,
    required this.items,
    required this.byId,
    required this.seasonYear,
    required this.onTapItem,
    this.onMonthChanged,
    this.now,
  });

  final List<CropStatusItem> items;
  final Map<String, CropStatusItem> byId;
  final int seasonYear;
  final ValueChanged<CropStatusItem> onTapItem;
  final ValueChanged<DateTime>? onMonthChanged;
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

  void _notifyMonth() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onMonthChanged?.call(_month);
    });
  }

  void _initMonth() {
    final t = _today;
    if (t.year == widget.seasonYear && cropExactEventCountForMonth(widget.items, t.year, t.month) > 0) {
      _month = DateTime(t.year, t.month, 1);
      _selected = _pickBestDayInMonth(t.year, t.month, preferred: t);
      _notifyMonth();
      return;
    }
    // 확정 일정이 가장 많은 월을 기본 선택해서 빈 달력이 뜨지 않도록 함
    final countsByMonth = <int, int>{};
    for (final i in widget.items) {
      for (final d in [
        i.shipDate,
        i.sowDate,
        i.seedlingShipDate,
        i.transplantDate,
        i.harvestDate,
        i.harvestEndDate,
        i.nextCheckDate,
        i.etcDate,
      ]) {
        if (d?.startDate != null && d!.startDate!.year == widget.seasonYear) {
          countsByMonth[d.startDate!.month] = (countsByMonth[d.startDate!.month] ?? 0) + 1;
        }
      }
    }
    if (countsByMonth.isNotEmpty) {
      final bestMonth = countsByMonth.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
      _month = DateTime(widget.seasonYear, bestMonth, 1);
      _selected = _pickBestDayInMonth(widget.seasonYear, bestMonth);
    } else if (t.year == widget.seasonYear) {
      _month = DateTime(t.year, t.month, 1);
      _selected = t;
    } else {
      _month = DateTime(widget.seasonYear, 8, 1);
      _selected = DateTime(widget.seasonYear, 8, 1);
    }
    _notifyMonth();
  }

  DateTime _pickBestDayInMonth(int year, int month, {DateTime? preferred}) {
    if (preferred != null &&
        preferred.year == year &&
        preferred.month == month &&
        cropEventsForDay(widget.items, preferred, byId: widget.byId).isNotEmpty) {
      return preferred;
    }
    final days = DateTime(year, month + 1, 0).day;
    for (var d = 1; d <= days; d++) {
      final candidate = DateTime(year, month, d);
      if (cropEventsForDay(widget.items, candidate, byId: widget.byId).isNotEmpty) {
        return candidate;
      }
    }
    return preferred != null && preferred.year == year && preferred.month == month ? preferred : DateTime(year, month, 1);
  }

  @override
  void didUpdateWidget(covariant CropCalendarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seasonYear != widget.seasonYear) {
      _initMonth();
    }
  }

  void _shiftMonth(int delta) {
    final next = DateTime(_month.year, _month.month + delta, 1);
    setState(() {
      _month = next;
      _selected = _pickBestDayInMonth(next.year, next.month);
    });
    _notifyMonth();
  }

  /// 일간 셀 안에 겹치지 않게 표시할 7단계 무지개 집계 칩 (예: 정식2, 모종出1, 수확完1)
  List<({String label, int count, Color color})> _summarizeDayStages(List<CropCalendarEvent> events) {
    const order = ['출고', '파종', '모종出', '정식', '수확', '수확完', '확인', '기타'];
    final counts = <String, int>{};
    final colors = <String, Color>{};
    for (final ev in events) {
      counts[ev.shortStageLabel] = (counts[ev.shortStageLabel] ?? 0) + 1;
      colors[ev.shortStageLabel] = ev.color;
    }
    final out = <({String label, int count, Color color})>[];
    for (final k in order) {
      if (counts.containsKey(k)) {
        out.add((label: k, count: counts[k]!, color: colors[k]!));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(_month.year, _month.month, 1);
    final leadingEmpty = firstOfMonth.weekday % 7; // Sunday = 0
    final gridStart = firstOfMonth.subtract(Duration(days: leadingEmpty));
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final weeks = ((leadingEmpty + daysInMonth) / 7).ceil();

    final widePeriodEvents = cropWidePeriodEventsForMonth(widget.items, _month.year, _month.month);
    final exactMonthCount = cropExactEventCountForMonth(widget.items, _month.year, _month.month);
    final selectedEvents = cropEventsForDay(widget.items, _selected, byId: widget.byId);

    return Column(
      children: [
        // 1. 상단 고정: 월 이동 + 월간 건수 요약
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 10, 2),
          child: Row(
            children: [
              IconButton(
                key: const Key('calendar-prev-month'),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: () => _shiftMonth(-1),
                icon: const Icon(Icons.chevron_left),
              ),
              Text(
                '${_month.year}년 ${_month.month}월',
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
              ),
              IconButton(
                key: const Key('calendar-next-month'),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: () => _shiftMonth(1),
                icon: const Icon(Icons.chevron_right),
              ),
              const SizedBox(width: 4),
              Text(
                '일정 $exactMonthCount건${widePeriodEvents.isNotEmpty ? ' · 기간 ${widePeriodEvents.length}' : ''}',
                style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted, fontWeight: FontWeight.w500),
              ),
              const Spacer(),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  minimumSize: const Size(0, 28),
                ),
                onPressed: () {
                  setState(() {
                    _month = DateTime(_today.year, _today.month, 1);
                    _selected = _today;
                  });
                  _notifyMonth();
                },
                child: const Text('오늘', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: kHangyeolDivider),

        // 2. 달력 + 상세내용 전체 통합 스크롤 (분리 스크롤 제거 -> 시원하게 한 번에 스크롤!)
        Expanded(
          child: ListView(
            key: const Key('calendar-unified-scroll'),
            padding: const EdgeInsets.only(bottom: 72),
            children: [
              // 7색 무지개 범례 슬림 바
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in const [
                        ('출고', kStageShipColor),
                        ('파종', kStageSowColor),
                        ('모종出', kStageSeedlingShipColor),
                        ('정식', kStageTransplantColor),
                        ('수확~完', kStageHarvestColor),
                        ('확인', kStageCheckColor),
                        ('기타', kStageEtcColor),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(width: 7, height: 7, decoration: BoxDecoration(color: entry.$2, shape: BoxShape.circle)),
                              const SizedBox(width: 3),
                              Text(entry.$1, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: kHangyeolMuted)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // 월간 기간·예정 일정 1회 표시 스트립 (일간 중복 완전 제거!)
              if (widePeriodEvents.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 5),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text(
                          '${_month.month}월 기간·예정:',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kHangyeolMuted),
                        ),
                        const SizedBox(width: 6),
                        for (final ev in widePeriodEvents)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              key: Key('calendar-wide-${ev.item.id}-${ev.stageLabel}'),
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => widget.onTapItem(ev.item),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: ev.color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: ev.color.withValues(alpha: 0.45)),
                                ),
                                child: Text(
                                  '${ev.stageLabel}(${ev.dateLabel}) · ${ev.item.rowHeadline()}',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ev.color),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

              // 요일 헤더
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    for (final (idx, label) in const ['일', '월', '화', '수', '목', '금', '토'].indexed)
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11,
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

              // 달력 격자
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 3, 6, 6),
                child: Column(
                  children: [
                    for (var w = 0; w < weeks; w++)
                      Row(
                        children: [
                          for (var dow = 0; dow < 7; dow++)
                            Expanded(
                              child: _buildDayCell(gridStart.add(Duration(days: w * 7 + dow))),
                            ),
                        ],
                      ),
                  ],
                ),
              ),

              const Divider(height: 1, color: kHangyeolDivider),

              // 선택한 날짜 헤더
              Container(
                color: const Color(0xfff7faf8),
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    Text(
                      '${_selected.month}월 ${_selected.day}일 (${const ['월', '화', '수', '목', '금', '토', '일'][_selected.weekday - 1]})',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: kHangyeolInk),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(
                        color: selectedEvents.isNotEmpty ? kHangyeolPrimary : kHangyeolChipUnselected,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${selectedEvents.length}건',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: selectedEvents.isNotEmpty ? Colors.white : kHangyeolMuted,
                        ),
                      ),
                    ),
                    const Spacer(),
                    const Text('카드를 누르면 상세·편집', style: TextStyle(fontSize: 11, color: kHangyeolSubtle)),
                  ],
                ),
              ),

              // 선택한 날짜의 리스트형 상세 카드 전체 (통합 스크롤로 시원하게 열람!)
              if (selectedEvents.isEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Text(
                    '선택한 날짜에 확정 일정이 없습니다. 색상이 표시된 날짜를 눌러보세요.',
                    style: TextStyle(fontSize: 12.5, color: kHangyeolMuted),
                  ),
                ),
                if (widePeriodEvents.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                    child: Text(
                      '${_month.month}월 기간·예정 일정 (${widePeriodEvents.length}건)',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      children: [
                        for (final ev in widePeriodEvents)
                          CropStatusRichCard(
                            item: ev.item,
                            parent: ev.item.parentId.isNotEmpty ? widget.byId[ev.item.parentId] : null,
                            highlightBadge: '${ev.stageLabel} ${ev.dateLabel}',
                            highlightColor: ev.color,
                            now: _today,
                            onTap: () => widget.onTapItem(ev.item),
                          ),
                      ],
                    ),
                  ),
                ],
              ] else
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                  child: Column(
                    children: [
                      for (final ev in selectedEvents)
                        CropStatusRichCard(
                          key: Key('calendar-agenda-${ev.item.id}-${ev.stageLabel}'),
                          item: ev.item,
                          parent: ev.item.parentId.isNotEmpty ? widget.byId[ev.item.parentId] : null,
                          highlightBadge: '${ev.stageLabel} ${ev.dateLabel}',
                          highlightColor: ev.color,
                          now: _today,
                          onTap: () => widget.onTapItem(ev.item),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDayCell(DateTime day) {
    final inMonth = day.month == _month.month;
    final isToday = day == _today;
    final isSelected = day == _selected;
    final events = cropEventsForDay(widget.items, day, byId: widget.byId);
    final summary = _summarizeDayStages(events);

    return InkWell(
      key: Key('calendar-day-${formatIsoDate(day)}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() => _selected = day),
      child: Container(
        height: 52,
        margin: const EdgeInsets.all(1),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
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
                    : kHangyeolDivider.withValues(alpha: 0.7),
            width: isSelected || isToday ? 1.4 : 0.6,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 0.5),
              decoration: isToday ? BoxDecoration(color: const Color(0xffdc2626), borderRadius: BorderRadius.circular(8)) : null,
              child: Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isToday || isSelected || events.isNotEmpty ? FontWeight.w700 : FontWeight.w500,
                  color: isToday
                      ? Colors.white
                      : !inMonth
                          ? kHangyeolSubtle.withValues(alpha: 0.45)
                          : day.weekday == DateTime.sunday
                              ? const Color(0xffdc2626)
                              : day.weekday == DateTime.saturday
                                  ? const Color(0xff2563eb)
                                  : kHangyeolInk,
                ),
              ),
            ),
            const SizedBox(height: 2),
            if (summary.isNotEmpty)
              Column(
                children: [
                  for (final s in summary.take(2))
                    Container(
                      margin: const EdgeInsets.only(bottom: 1),
                      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
                      decoration: BoxDecoration(
                        color: s.color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        s.count > 1 ? '${s.label}${s.count}' : s.label,
                        maxLines: 1,
                        overflow: TextOverflow.clip,
                        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, color: s.color, height: 1.1),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
