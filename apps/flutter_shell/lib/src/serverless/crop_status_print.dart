import 'dart:io';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'crop_status_models.dart';
import 'crop_status_timeline.dart';

const _printChannel = MethodChannel('hangyeol/print');

enum CropPrintMode { timeline, calendar, list }

typedef CropPrintDispatcher = Future<bool> Function({
  required String title,
  required String html,
  required bool landscape,
});

String _esc(String raw) => raw
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String _hex(Color c) {
  final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
  final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
  final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
  return '#$r$g$b';
}

String _rainbowLegendHtml() {
  const items = [
    ('출고', kStageShipColor),
    ('파종', kStageSowColor),
    ('출고(모종)', kStageSeedlingShipColor),
    ('정식', kStageTransplantColor),
    ('수확', kStageHarvestColor),
    ('확인', kStageCheckColor),
    ('기타', kStageEtcColor),
  ];
  final buf = StringBuffer('<div class="legend">');
  for (final (label, color) in items) {
    buf.write('<span class="legend-item"><span class="dot" style="background:${_hex(color)}"></span>${_esc(label)}</span>');
  }
  buf.write('</div>');
  return buf.toString();
}

String _stageBadgesHtml(CropVisualTimeline tl) {
  if (tl.points.isEmpty) return '<span class="muted">-</span>';
  final buf = StringBuffer('<div class="badges">');
  for (final pt in tl.points) {
    final c = _hex(pt.color);
    final opacity = pt.inherited ? '0.68' : '1';
    buf.write(
      '<span class="badge" style="color:$c;border-color:$c;opacity:$opacity;">'
      '${_esc(pt.stageLabel)} ${_esc(pt.span.displayLabel)}${pt.inherited ? '(묶음)' : ''}'
      '</span>',
    );
  }
  buf.write('</div>');
  return buf.toString();
}

String _wrapHtmlDocument({
  required String title,
  required String subtitle,
  required String bodyHtml,
  required bool landscape,
  required bool includeAutoPrintScript,
}) {
  final pageSize = landscape ? 'A4 landscape' : 'A4 portrait';
  final autoScript = includeAutoPrintScript
      ? '<script>window.addEventListener("load",function(){setTimeout(function(){window.print();},280);});</script>'
      : '';
  final toolbar = includeAutoPrintScript
      ? '<div class="no-print toolbar"><button onclick="window.print()" class="print-btn">프린터 인쇄 / PDF 저장</button><span class="hint">브라우저 인쇄 창에서 프린터 또는 PDF 저장을 선택해 주세요.</span></div>'
      : '';

  return '''<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<title>${_esc(title)}</title>
<style>
  @page { size: $pageSize; margin: 10mm; }
  * { box-sizing: border-box; -webkit-print-color-adjust: exact !important; print-color-adjust: exact !important; }
  body { font-family: "Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans KR", sans-serif; color: #141e18; margin: 0; padding: 12px; font-size: 11px; line-height: 1.4; }
  h1 { font-size: 17px; margin: 0 0 2px 0; color: #141e18; }
  .sub { font-size: 11px; color: #52635a; margin-bottom: 8px; }
  .header-row { display: flex; justify-content: space-between; align-items: flex-end; border-bottom: 2px solid #1e6247; padding-bottom: 6px; margin-bottom: 10px; }
  .legend { display: flex; flex-wrap: wrap; gap: 10px; align-items: center; font-size: 10.5px; }
  .legend-item { display: inline-flex; align-items: center; gap: 4px; font-weight: 700; }
  .dot { display: inline-block; width: 9px; height: 9px; border-radius: 50%; }
  .toolbar { display: flex; align-items: center; gap: 10px; background: #eef3f0; padding: 8px 12px; border-radius: 8px; margin-bottom: 12px; }
  .print-btn { background: #1e6247; color: #fff; border: 0; border-radius: 6px; padding: 6px 14px; font-weight: 700; cursor: pointer; font-size: 12px; }
  .hint { color: #48574e; font-size: 11px; }
  table { width: 100%; border-collapse: collapse; margin-top: 6px; }
  th, td { border: 1px solid #d2ddd6; padding: 5px 6px; text-align: left; vertical-align: top; }
  th { background: #eef3f0; font-weight: 700; font-size: 10.5px; color: #141e18; }
  tr.lot-row td { background: #f4f8f5; font-weight: 700; }
  .child-indent { padding-left: 14px; }
  .badges { display: flex; flex-wrap: wrap; gap: 3px; }
  .badge { display: inline-block; padding: 1px 5px; border-radius: 9px; border: 1px solid; font-size: 9.5px; font-weight: 700; background: #fff; white-space: nowrap; }
  .outcome { display: inline-block; padding: 1px 6px; border-radius: 9px; font-size: 9.5px; font-weight: 700; }
  .muted { color: #68776e; }
  .memo { white-space: pre-wrap; font-size: 10px; color: #2d3b33; }
  .todo { font-size: 10px; color: #92400e; font-weight: 700; }
  /* 타임라인 출력 전용 */
  .tl-table th.tl-head { padding: 0; }
  .tl-months { display: flex; width: 100%; height: 22px; }
  .tl-month { border-left: 1px solid #d2ddd6; font-size: 10px; font-weight: 700; padding: 3px 4px; text-align: center; }
  .tl-track { position: relative; height: 26px; width: 100%; background: #fafcfb; }
  .tl-grid { position: absolute; top: 0; bottom: 0; border-left: 1px solid #e6ece8; }
  .tl-seg { position: absolute; top: 9px; height: 7px; border-radius: 4px; }
  .tl-seg.dashed { background: transparent !important; border-top: 3px dashed; height: 0; top: 11px; }
  .tl-dot { position: absolute; top: 7px; width: 11px; height: 11px; border-radius: 50%; border: 2px solid #fff; transform: translateX(-50%); }
  .tl-lbl { position: absolute; top: 18px; font-size: 8px; font-weight: 700; transform: translateX(-50%); white-space: nowrap; }
  /* 캘린더 출력 전용 */
  .cal-table th { text-align: center; width: 14.28%; }
  .cal-table td { height: 74px; width: 14.28%; padding: 3px 4px; }
  .cal-day { font-weight: 700; font-size: 11px; margin-bottom: 2px; }
  .cal-sun { color: #dc2626; }
  .cal-sat { color: #2563eb; }
  .cal-out { color: #b0bdb5; background: #f8faf9; }
  .cal-pill { display: block; font-size: 8.5px; font-weight: 700; padding: 1px 3px; border-radius: 4px; margin-bottom: 2px; color: #fff; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .wide-box { background: #f4f8f5; border: 1px solid #d2ddd6; border-radius: 8px; padding: 6px 8px; margin-bottom: 8px; }
  .card-box { border: 1px solid #d2ddd6; border-radius: 8px; padding: 10px; margin-bottom: 10px; background: #fff; }
  @media print { .no-print { display: none !important; } body { padding: 0; } tr { page-break-inside: avoid; } }
</style>
</head>
<body>
$toolbar
<div class="header-row">
  <div>
    <h1>${_esc(title)}</h1>
    <div class="sub">${_esc(subtitle)}</div>
  </div>
  ${_rainbowLegendHtml()}
</div>
$bodyHtml
$autoScript
</body>
</html>''';
}

/// 타임라인 + 요약표 인쇄 HTML 생성 (A4 가로)
String buildCropTimelinePrintHtml({
  required List<CropDisplayRow> rows,
  required int seasonYear,
  required String filterSubtitle,
  required DateTime now,
  required bool includeAutoPrintScript,
}) {
  final byId = {for (final r in rows) r.item.id: r.item};
  final bounds = cropTimelineActiveBounds(
    rows.map((r) => r.item).toList(),
    seasonYear,
    byId: byId,
    now: now,
  );
  final totalDays = (bounds.end.difference(bounds.start).inDays + 1).clamp(1, 366);

  // 월 헤더 비율 계산
  final months = <({int month, double pct, double leftPct})>[];
  var cur = DateTime(bounds.start.year, bounds.start.month, 1);
  while (!cur.isAfter(bounds.end)) {
    final next = DateTime(cur.year, cur.month + 1, 1);
    final startIdx = cur.difference(bounds.start).inDays.clamp(0, totalDays);
    final endIdx = next.difference(bounds.start).inDays.clamp(startIdx, totalDays);
    months.add((month: cur.month, leftPct: startIdx * 100 / totalDays, pct: (endIdx - startIdx) * 100 / totalDays));
    cur = next;
  }

  final buf = StringBuffer('<table class="tl-table"><thead><tr>');
  buf.write('<th style="width:24%">품종 · 농가 · 수량</th>');
  buf.write('<th class="tl-head" style="width:52%"><div class="tl-months">');
  for (final m in months) {
    buf.write('<div class="tl-month" style="width:${m.pct.toStringAsFixed(2)}%">${m.month}월</div>');
  }
  buf.write('</div></th>');
  buf.write('<th style="width:24%">일정 요약 · 평가 · 메모</th></tr></thead><tbody>');

  for (final row in rows) {
    final item = row.item;
    final tl = CropVisualTimeline.build(item, parent: row.parent, now: now);
    final rowClass = item.isLot ? ' class="lot-row"' : '';
    final indent = row.depth > 0 ? ' class="child-indent"' : '';
    buf.write('<tr$rowClass>');
    buf.write('<td$indent>');
    buf.write('<div>${row.depth > 0 ? '└ ' : ''}${_esc(item.displayTitle)}</div>');
    buf.write('<div class="muted" style="font-size:9.5px">${_esc(item.shortCropVariety)}${item.quantityText.isNotEmpty ? ' · ${_esc(item.quantityText)}' : ''}</div>');
    buf.write('</td>');

    // 타임라인 트랙 셀
    buf.write('<td style="padding:2px 4px;"><div class="tl-track">');
    for (final m in months) {
      buf.write('<div class="tl-grid" style="left:${m.leftPct.toStringAsFixed(2)}%"></div>');
    }
    for (final seg in tl.segments) {
      final sPct = (seg.start.difference(bounds.start).inDays / totalDays * 100).clamp(0.0, 100.0);
      final ePct = ((seg.end.difference(bounds.start).inDays + 1) / totalDays * 100).clamp(sPct, 100.0);
      final wPct = (ePct - sPct).clamp(0.6, 100.0 - sPct);
      final c = _hex(seg.color);
      final style = seg.dashed
          ? 'left:${sPct.toStringAsFixed(2)}%;width:${wPct.toStringAsFixed(2)}%;border-color:$c;'
          : 'left:${sPct.toStringAsFixed(2)}%;width:${wPct.toStringAsFixed(2)}%;background:$c;opacity:${seg.openEnded ? '0.55' : '0.9'};';
      buf.write('<div class="tl-seg${seg.dashed ? ' dashed' : ''}" style="$style"></div>');
    }
    double lastPct = -20;
    for (final pt in tl.points) {
      final anchor = pt.anchor;
      if (anchor == null) continue;
      final pct = ((anchor.difference(bounds.start).inDays + 0.5) / totalDays * 100).clamp(1.0, 99.0);
      final c = _hex(pt.color);
      buf.write('<div class="tl-dot" style="left:${pct.toStringAsFixed(2)}%;background:$c;opacity:${pt.inherited ? '0.6' : '1'};"></div>');
      if (pct - lastPct >= 8.5) {
        buf.write('<div class="tl-lbl" style="left:${pct.toStringAsFixed(2)}%;color:$c;">${_esc(pt.span.displayLabel)}</div>');
        lastPct = pct;
      }
    }
    buf.write('</div></td>');

    // 우측 일정·메모 요약
    buf.write('<td>');
    buf.write(_stageBadgesHtml(tl));
    if (item.outcome != '진행중') {
      buf.write('<div style="margin-top:3px"><span class="outcome" style="background:${_hex(outcomeChipBg(item.outcome))};color:${_hex(outcomeChipFg(item.outcome))}">${_esc(item.outcome)}</span></div>');
    }
    if (item.todoMemo.isNotEmpty) {
      buf.write('<div class="todo">할 일: ${_esc(item.todoMemo)}</div>');
    }
    if (item.memo.isNotEmpty) {
      buf.write('<div class="memo">${_esc(item.memo)}</div>');
    }
    buf.write('</td></tr>');
  }

  buf.write('</tbody></table>');
  return _wrapHtmlDocument(
    title: '한결씨드 $seasonYear년 작황현황 (타임라인)',
    subtitle: '출력일: ${formatIsoDate(now)} · 총 ${rows.length}건${filterSubtitle.isNotEmpty ? ' · $filterSubtitle' : ''}',
    bodyHtml: buf.toString(),
    landscape: true,
    includeAutoPrintScript: includeAutoPrintScript,
  );
}

/// 월간 캘린더 + 해당 월 상세 리스트 인쇄 HTML 생성 (A4 세로)
String buildCropCalendarPrintHtml({
  required List<CropStatusItem> items,
  required Map<String, CropStatusItem> byId,
  required int year,
  required int month,
  required String filterSubtitle,
  required DateTime now,
  required bool includeAutoPrintScript,
}) {
  final firstOfMonth = DateTime(year, month, 1);
  final leading = firstOfMonth.weekday % 7;
  final gridStart = firstOfMonth.subtract(Duration(days: leading));
  final daysInMonth = DateTime(year, month + 1, 0).day;
  final weeks = ((leading + daysInMonth) / 7).ceil();
  final wideEvents = cropWidePeriodEventsForMonth(items, year, month);

  final buf = StringBuffer();
  if (wideEvents.isNotEmpty) {
    buf.write('<div class="wide-box"><strong>$month월 기간·예정 일정 (${wideEvents.length}건):</strong> ');
    for (final ev in wideEvents) {
      final c = _hex(ev.color);
      buf.write('<span class="badge" style="color:$c;border-color:$c;margin-right:4px;">${_esc(ev.stageLabel)}(${_esc(ev.dateLabel)}) ${_esc(ev.item.rowHeadline())}</span>');
    }
    buf.write('</div>');
  }

  // 달력 격자
  buf.write('<table class="cal-table"><thead><tr>');
  for (final (i, w) in const ['일', '월', '화', '수', '목', '금', '토'].indexed) {
    final cls = i == 0 ? ' class="cal-sun"' : i == 6 ? ' class="cal-sat"' : '';
    buf.write('<th$cls>$w</th>');
  }
  buf.write('</tr></thead><tbody>');

  final monthAgenda = <(DateTime, CropCalendarEvent)>[];
  for (var w = 0; w < weeks; w++) {
    buf.write('<tr>');
    for (var dow = 0; dow < 7; dow++) {
      final day = gridStart.add(Duration(days: w * 7 + dow));
      final inMonth = day.month == month;
      final events = inMonth ? cropEventsForDay(items, day, byId: byId) : const <CropCalendarEvent>[];
      if (inMonth) {
        for (final ev in events) {
          monthAgenda.add((day, ev));
        }
      }
      final tdClass = inMonth ? '' : ' class="cal-out"';
      final dayClass = !inMonth
          ? ''
          : dow == 0
              ? ' cal-sun'
              : dow == 6
                  ? ' cal-sat'
                  : '';
      buf.write('<td$tdClass><div class="cal-day$dayClass">${day.day}</div>');
      for (final ev in events.take(4)) {
        final name = ev.item.displayTitle;
        buf.write('<span class="cal-pill" style="background:${_hex(ev.color)}">${_esc(ev.shortStageLabel)} ${_esc(name)}</span>');
      }
      if (events.length > 4) {
        buf.write('<div class="muted" style="font-size:8.5px;font-weight:700;">+${events.length - 4}건</div>');
      }
      buf.write('</td>');
    }
    buf.write('</tr>');
  }
  buf.write('</tbody></table>');

  // 하단 해당 월 일자별 상세표
  buf.write('<h2 style="font-size:13px;margin:12px 0 4px 0;">$year년 $month월 일자별 상세 내역 (${monthAgenda.length}건)</h2>');
  if (monthAgenda.isEmpty) {
    buf.write('<div class="muted">해당 월에 확정된 일간 일정이 없습니다.</div>');
  } else {
    buf.write('<table><thead><tr><th style="width:10%">일자</th><th style="width:12%">단계</th><th style="width:20%">출고처 · 농가</th><th style="width:22%">품목 · 품종 · 수량</th><th style="width:36%">평가 · 메모</th></tr></thead><tbody>');
    for (final (day, ev) in monthAgenda) {
      final item = ev.item;
      final c = _hex(ev.color);
      buf.write('<tr>');
      buf.write('<td><strong>${day.month}/${day.day}</strong></td>');
      buf.write('<td><span class="badge" style="color:$c;border-color:$c;">${_esc(ev.stageLabel)}</span></td>');
      buf.write('<td>${_esc(item.displayTitle)}</td>');
      buf.write('<td>${_esc(item.shortCropVariety)}${item.quantityText.isNotEmpty ? ' · ${_esc(item.quantityText)}' : ''}</td>');
      buf.write('<td>${item.outcome != '진행중' ? '[${_esc(item.outcome)}] ' : ''}${_esc(item.memo.isNotEmpty ? item.memo : item.todoMemo)}</td>');
      buf.write('</tr>');
    }
    buf.write('</tbody></table>');
  }

  return _wrapHtmlDocument(
    title: '한결씨드 $year년 $month월 작황 캘린더',
    subtitle: '출력일: ${formatIsoDate(now)}${filterSubtitle.isNotEmpty ? ' · $filterSubtitle' : ''}',
    bodyHtml: buf.toString(),
    landscape: false,
    includeAutoPrintScript: includeAutoPrintScript,
  );
}

/// 전체 상세 리스트표 인쇄 HTML 생성 (A4 가로)
String buildCropListPrintHtml({
  required List<CropDisplayRow> rows,
  required int seasonYear,
  required String filterSubtitle,
  required DateTime now,
  required bool includeAutoPrintScript,
}) {
  final buf = StringBuffer(
    '<table><thead><tr>'
    '<th style="width:15%">출고처 · 농가</th>'
    '<th style="width:15%">품목 · 품종</th>'
    '<th style="width:12%">수량 · 작형</th>'
    '<th style="width:26%">단계별 일정 (빨주노초파남보)</th>'
    '<th style="width:8%">평가</th>'
    '<th style="width:24%">메모 · 할 일</th>'
    '</tr></thead><tbody>',
  );

  for (final row in rows) {
    final item = row.item;
    final tl = CropVisualTimeline.build(item, parent: row.parent, now: now);
    final rowClass = item.isLot ? ' class="lot-row"' : '';
    final indent = row.depth > 0 ? ' class="child-indent"' : '';
    buf.write('<tr$rowClass>');
    buf.write('<td$indent>${row.depth > 0 ? '└ ' : ''}${_esc(item.displayTitle)}${item.isLot ? ' <span class="muted">(묶음)</span>' : ''}${!item.isLot && item.sourceName.isNotEmpty && item.sourceName != item.farmName ? '<div class="muted">출고처: ${_esc(item.sourceName)}</div>' : ''}</td>');
    buf.write('<td>${_esc(item.shortCropVariety)}${item.controlVariety.isNotEmpty ? '<div class="muted">대비: ${_esc(item.controlVariety)}</div>' : ''}</td>');
    buf.write('<td>${_esc([item.quantityText, item.cultivationType].where((s) => s.isNotEmpty).join(' · '))}</td>');
    buf.write('<td>${_stageBadgesHtml(tl)}</td>');
    buf.write('<td><span class="outcome" style="background:${_hex(outcomeChipBg(item.outcome))};color:${_hex(outcomeChipFg(item.outcome))}">${_esc(item.outcome)}</span></td>');
    buf.write('<td>');
    if (item.todoMemo.isNotEmpty) buf.write('<div class="todo">할 일: ${_esc(item.todoMemo)}</div>');
    if (item.memo.isNotEmpty) buf.write('<div class="memo">${_esc(item.memo)}</div>');
    buf.write('</td></tr>');
  }
  buf.write('</tbody></table>');

  return _wrapHtmlDocument(
    title: '한결씨드 $seasonYear년 작황현황 상세표',
    subtitle: '출력일: ${formatIsoDate(now)} · 총 ${rows.length}건${filterSubtitle.isNotEmpty ? ' · $filterSubtitle' : ''}',
    bodyHtml: buf.toString(),
    landscape: true,
    includeAutoPrintScript: includeAutoPrintScript,
  );
}

/// 단건 상세(농가 또는 묶음+하위 농가) 인쇄 HTML 생성 (A4 세로)
String buildSingleCropPrintHtml({
  required CropStatusItem item,
  CropStatusItem? parent,
  required List<CropStatusItem> children,
  required DateTime now,
  required bool includeAutoPrintScript,
}) {
  final tl = CropVisualTimeline.build(item, parent: parent, now: now);
  final buf = StringBuffer('<div class="card-box">');
  buf.write('<div style="font-size:15px;font-weight:700;margin-bottom:4px;">${_esc(item.rowHeadline())}</div>');
  buf.write('<div class="muted" style="margin-bottom:8px;">'
      '${_esc([item.category, '${item.seasonYear}년', item.stage, item.outcome, item.quantityText, item.cultivationType].where((s) => s.isNotEmpty).join(' · '))}'
      '</div>');
  if (parent != null) {
    buf.write('<div style="margin-bottom:6px;"><strong>상위 출고 묶음:</strong> ${_esc(parent.rowHeadline())} (${_esc(parent.quantityText)})</div>');
  }
  if (item.controlVariety.isNotEmpty) {
    buf.write('<div style="margin-bottom:6px;"><strong>대비종:</strong> ${_esc(item.controlVariety)}</div>');
  }
  if (item.sourceName.isNotEmpty) {
    buf.write('<div style="margin-bottom:6px;"><strong>출고처:</strong> ${_esc(item.sourceName)}</div>');
  }
  buf.write('<div style="margin:8px 0;"><strong>단계별 일정:</strong><div style="margin-top:4px;">${_stageBadgesHtml(tl)}</div></div>');
  if (item.todoMemo.isNotEmpty) {
    buf.write('<div class="todo" style="margin-top:8px;">다음 할 일: ${_esc(item.todoMemo)}</div>');
  }
  buf.write('<div style="margin-top:8px;"><strong>작황 메모:</strong><div class="memo" style="margin-top:3px;">${_esc(item.memo.isEmpty ? '등록된 메모가 없습니다.' : item.memo)}</div></div>');
  buf.write('</div>');

  if (children.isNotEmpty) {
    buf.write('<h2 style="font-size:13px;margin:10px 0 4px 0;">배분된 농가 (${children.length}건)</h2>');
    buf.write('<table><thead><tr><th>농가 · 지역</th><th>품종 · 수량</th><th>단계별 일정</th><th>평가 · 메모</th></tr></thead><tbody>');
    for (final c in children) {
      final ctl = CropVisualTimeline.build(c, parent: item, now: now);
      buf.write('<tr>');
      buf.write('<td>${_esc(c.displayTitle)}</td>');
      buf.write('<td>${_esc(c.shortCropVariety)}${c.quantityText.isNotEmpty ? ' · ${_esc(c.quantityText)}' : ''}</td>');
      buf.write('<td>${_stageBadgesHtml(ctl)}</td>');
      buf.write('<td>${c.outcome != '진행중' ? '[${_esc(c.outcome)}] ' : ''}${_esc(c.memo)}</td>');
      buf.write('</tr>');
    }
    buf.write('</tbody></table>');
  }

  return _wrapHtmlDocument(
    title: '작황현황 상세 · ${item.displayTitle}',
    subtitle: '출력일: ${formatIsoDate(now)}',
    bodyHtml: buf.toString(),
    landscape: false,
    includeAutoPrintScript: includeAutoPrintScript,
  );
}

/// 플랫폼(Android 네이티브 PrintManager / Windows 브라우저 인쇄)별 HTML 인쇄 실행기.
Future<bool> printCropStatusHtml({
  required String title,
  required String html,
  required bool landscape,
  CropPrintDispatcher? dispatcher,
}) async {
  if (dispatcher != null) {
    return dispatcher(title: title, html: html, landscape: landscape);
  }
  if (Platform.isAndroid) {
    final ok = await _printChannel.invokeMethod<bool>('printHtml', {
      'title': title,
      'html': html,
      'landscape': landscape,
    });
    return ok == true;
  }
  // Windows / Desktop: UTF-8 임시 HTML 파일 생성 후 기본 브라우저로 열어 즉시 인쇄 대화상자 표시
  final safeName = 'hangyeol_crop_print_${DateTime.now().millisecondsSinceEpoch}.html';
  final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}$safeName');
  await file.writeAsString(html, flush: true);
  final uri = Uri.file(file.path);
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (launched) return true;
  } catch (_) {}
  if (Platform.isWindows) {
    await Process.start('cmd', ['/c', 'start', '', file.path]);
    return true;
  }
  return false;
}
