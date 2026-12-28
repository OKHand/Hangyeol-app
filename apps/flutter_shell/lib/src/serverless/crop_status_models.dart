import 'package:flutter/material.dart';

const kCropStages = ['예정', '출고', '육묘중', '재배중', '수확완료'];
const kCropOutcomes = ['진행중', '수확완료', '재배희망', '재확인필요', '미희망', '확인불가', '예정'];
const kCropCategories = ['시교', '주요품종'];
const kCropSeedBatch2026 = 'sample_2026_memo';

/// 단계별 대표 색상
const kStageShipColor = Color(0xff5b7083);
const kStageSowColor = Color(0xffd97706);
const kStageTransplantColor = Color(0xff1e6247);
const kStageHarvestColor = Color(0xffc2410c);
const kStageCheckColor = Color(0xff2563eb);

DateTime cropDateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime? parseIsoDate(String raw) {
  final s = raw.trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return null;
  final parts = s.split('-');
  final y = int.parse(parts[0]), m = int.parse(parts[1]), d = int.parse(parts[2]);
  final dt = DateTime(y, m, d);
  if (dt.year != y || dt.month != m || dt.day != d) return null;
  return dt;
}

String formatIsoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 정확한 날짜·기간·초/중/하순·예정 일정을 모두 수용하는 유연한 날짜 모델.
class CropDateSpan {
  const CropDateSpan({
    required this.label,
    this.start = '',
    this.end = '',
    this.precision = 'exact',
    this.planned = false,
  });

  final String label;
  final String start;
  final String end;
  final String precision; // exact | range | early_month | mid_month | late_month | month | tbd
  final bool planned;

  DateTime? get startDate => parseIsoDate(start);
  DateTime? get endDate => parseIsoDate(end) ?? startDate;
  bool get hasCalendarRange => startDate != null;

  DateTime? get midDate {
    final s = startDate;
    if (s == null) return null;
    final e = endDate ?? s;
    final days = e.difference(s).inDays;
    return s.add(Duration(days: days ~/ 2));
  }

  String get displayLabel {
    if (label.isNotEmpty) return label;
    final s = startDate;
    if (s == null) return planned ? '예정' : '미정';
    final e = endDate;
    if (e != null && e != s) {
      if (s.month == e.month) return '${s.month}/${s.day}~${e.day}';
      return '${s.month}/${s.day}~${e.month}/${e.day}';
    }
    return '${s.month}/${s.day}';
  }

  factory CropDateSpan.exact(DateTime d, {String? label, bool planned = false}) {
    final iso = formatIsoDate(cropDateOnly(d));
    return CropDateSpan(
      label: (label != null && label.trim().isNotEmpty) ? label.trim() : '${d.month}/${d.day}',
      start: iso,
      end: iso,
      precision: 'exact',
      planned: planned,
    );
  }

  factory CropDateSpan.range(DateTime s, DateTime e, {String? label, bool planned = false}) {
    final startD = cropDateOnly(s);
    final endD = cropDateOnly(e).isBefore(startD) ? startD : cropDateOnly(e);
    final autoLabel = startD.month == endD.month
        ? '${startD.month}/${startD.day}~${endD.day}'
        : '${startD.month}/${startD.day}~${endD.month}/${endD.day}';
    return CropDateSpan(
      label: (label != null && label.trim().isNotEmpty) ? label.trim() : autoLabel,
      start: formatIsoDate(startD),
      end: formatIsoDate(endD),
      precision: 'range',
      planned: planned,
    );
  }

  factory CropDateSpan.monthPart(int year, int month, String precision, {bool planned = true, String? label}) {
    final lastDay = DateTime(year, month + 1, 0).day;
    final int sDay;
    final int eDay;
    final String suffix;
    switch (precision) {
      case 'early_month':
        sDay = 1;
        eDay = 10;
        suffix = '초';
        break;
      case 'mid_month':
        sDay = 11;
        eDay = 20;
        suffix = '중순';
        break;
      case 'late_month':
        sDay = 21;
        eDay = lastDay;
        suffix = '하순';
        break;
      default:
        sDay = 1;
        eDay = lastDay;
        suffix = '';
        break;
    }
    final defaultLabel = '$month월$suffix${planned ? ' 예정' : ''}';
    return CropDateSpan(
      label: (label != null && label.trim().isNotEmpty) ? label.trim() : defaultLabel,
      start: formatIsoDate(DateTime(year, month, sDay)),
      end: formatIsoDate(DateTime(year, month, eDay)),
      precision: precision,
      planned: planned,
    );
  }

  factory CropDateSpan.tbd(String label, {bool planned = true}) => CropDateSpan(
        label: label.trim().isEmpty ? '예정' : label.trim(),
        start: '',
        end: '',
        precision: 'tbd',
        planned: planned,
      );

  static CropDateSpan? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final label = '${raw['label'] ?? ''}'.trim();
    final start = '${raw['start'] ?? ''}'.trim();
    final end = '${raw['end'] ?? ''}'.trim();
    if (label.isEmpty && start.isEmpty) return null;
    return CropDateSpan(
      label: label,
      start: start,
      end: end.isEmpty ? start : end,
      precision: '${raw['precision'] ?? 'exact'}',
      planned: raw['planned'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'label': label,
        'start': start,
        'end': end,
        'precision': precision,
        'planned': planned,
      };
}

class CropStatusItem {
  const CropStatusItem({
    required this.id,
    this.parentId = '',
    this.recordType = 'plot',
    required this.seasonYear,
    this.category = '시교',
    required this.crop,
    this.variety = '',
    this.controlVariety = '',
    this.sourceName = '',
    this.region = '',
    this.farmName = '',
    this.farmId = '',
    this.cultivationType = '',
    this.quantityText = '',
    this.shipDate,
    this.sowDate,
    this.transplantDate,
    this.harvestDate,
    this.nextCheckDate,
    this.stage = '예정',
    this.outcome = '진행중',
    this.memo = '',
    this.todoMemo = '',
    this.seedBatch = '',
    this.archived = false,
    this.version = '',
    this.createdAt = '',
    this.createdBy = '',
    this.updatedAt = '',
    this.updatedBy = '',
  });

  final String id;
  final String parentId;
  final String recordType; // 'lot' | 'plot'
  final int seasonYear;
  final String category;
  final String crop;
  final String variety;
  final String controlVariety;
  final String sourceName;
  final String region;
  final String farmName;
  final String farmId;
  final String cultivationType;
  final String quantityText;
  final CropDateSpan? shipDate;
  final CropDateSpan? sowDate;
  final CropDateSpan? transplantDate;
  final CropDateSpan? harvestDate;
  final CropDateSpan? nextCheckDate;
  final String stage;
  final String outcome;
  final String memo;
  final String todoMemo;
  final String seedBatch;
  final bool archived;
  final String version;
  final String createdAt;
  final String createdBy;
  final String updatedAt;
  final String updatedBy;

  bool get isLot => recordType == 'lot';
  bool get isSeedSample => seedBatch == kCropSeedBatch2026;

  bool canEdit({required String email, required bool canCreate, required bool canManage}) =>
      canCreate && (canManage || createdBy == email);

  String get displayTitle {
    if (isLot) {
      final head = '$crop${variety.isNotEmpty ? ' $variety' : ''}';
      return sourceName.isNotEmpty ? '$head · $sourceName' : head;
    }
    if (farmName.isNotEmpty) {
      return region.isNotEmpty ? '$region $farmName' : farmName;
    }
    if (sourceName.isNotEmpty) {
      return region.isNotEmpty ? '$region $sourceName' : sourceName;
    }
    return '$crop${variety.isNotEmpty ? ' $variety' : ''}';
  }

  String get shortCropVariety => variety.isNotEmpty ? '$crop · $variety' : crop;

  String get photoTargetFarm => farmName.isNotEmpty ? farmName : sourceName;

  /// 하위 농가 건은 상위 출고 묶음의 출고/파종일을 참고 일정으로 이어서 표시할 수 있습니다.
  CropDateSpan? effectiveShipDate(CropStatusItem? parent) => shipDate ?? parent?.shipDate;
  CropDateSpan? effectiveSowDate(CropStatusItem? parent) => sowDate ?? parent?.sowDate;

  CropStatusItem copyWith({
    String? parentId,
    String? recordType,
    int? seasonYear,
    String? category,
    String? crop,
    String? variety,
    String? controlVariety,
    String? sourceName,
    String? region,
    String? farmName,
    String? farmId,
    String? cultivationType,
    String? quantityText,
    CropDateSpan? shipDate,
    bool clearShipDate = false,
    CropDateSpan? sowDate,
    bool clearSowDate = false,
    CropDateSpan? transplantDate,
    bool clearTransplantDate = false,
    CropDateSpan? harvestDate,
    bool clearHarvestDate = false,
    CropDateSpan? nextCheckDate,
    bool clearNextCheckDate = false,
    String? stage,
    String? outcome,
    String? memo,
    String? todoMemo,
  }) =>
      CropStatusItem(
        id: id,
        parentId: parentId ?? this.parentId,
        recordType: recordType ?? this.recordType,
        seasonYear: seasonYear ?? this.seasonYear,
        category: category ?? this.category,
        crop: crop ?? this.crop,
        variety: variety ?? this.variety,
        controlVariety: controlVariety ?? this.controlVariety,
        sourceName: sourceName ?? this.sourceName,
        region: region ?? this.region,
        farmName: farmName ?? this.farmName,
        farmId: farmId ?? this.farmId,
        cultivationType: cultivationType ?? this.cultivationType,
        quantityText: quantityText ?? this.quantityText,
        shipDate: clearShipDate ? null : (shipDate ?? this.shipDate),
        sowDate: clearSowDate ? null : (sowDate ?? this.sowDate),
        transplantDate: clearTransplantDate ? null : (transplantDate ?? this.transplantDate),
        harvestDate: clearHarvestDate ? null : (harvestDate ?? this.harvestDate),
        nextCheckDate: clearNextCheckDate ? null : (nextCheckDate ?? this.nextCheckDate),
        stage: stage ?? this.stage,
        outcome: outcome ?? this.outcome,
        memo: memo ?? this.memo,
        todoMemo: todoMemo ?? this.todoMemo,
        seedBatch: seedBatch,
        archived: archived,
        version: version,
        createdAt: createdAt,
        createdBy: createdBy,
        updatedAt: updatedAt,
        updatedBy: updatedBy,
      );

  factory CropStatusItem.fromJson(Map<String, dynamic> j) => CropStatusItem(
        id: '${j['id'] ?? ''}',
        parentId: '${j['parentId'] ?? ''}',
        recordType: '${j['recordType'] ?? 'plot'}',
        seasonYear: (j['seasonYear'] as num?)?.toInt() ?? DateTime.now().year,
        category: '${j['category'] ?? '시교'}',
        crop: '${j['crop'] ?? ''}',
        variety: '${j['variety'] ?? ''}',
        controlVariety: '${j['controlVariety'] ?? ''}',
        sourceName: '${j['sourceName'] ?? ''}',
        region: '${j['region'] ?? ''}',
        farmName: '${j['farmName'] ?? ''}',
        farmId: '${j['farmId'] ?? ''}',
        cultivationType: '${j['cultivationType'] ?? ''}',
        quantityText: '${j['quantityText'] ?? ''}',
        shipDate: CropDateSpan.fromJson(j['shipDate']),
        sowDate: CropDateSpan.fromJson(j['sowDate']),
        transplantDate: CropDateSpan.fromJson(j['transplantDate']),
        harvestDate: CropDateSpan.fromJson(j['harvestDate']),
        nextCheckDate: CropDateSpan.fromJson(j['nextCheckDate']),
        stage: '${j['stage'] ?? '예정'}',
        outcome: '${j['outcome'] ?? '진행중'}',
        memo: '${j['memo'] ?? ''}',
        todoMemo: '${j['todoMemo'] ?? ''}',
        seedBatch: '${j['seedBatch'] ?? ''}',
        archived: j['archived'] == true,
        version: '${j['version'] ?? ''}',
        createdAt: '${j['createdAt'] ?? ''}',
        createdBy: '${j['createdBy'] ?? ''}',
        updatedAt: '${j['updatedAt'] ?? ''}',
        updatedBy: '${j['updatedBy'] ?? ''}',
      );

  Map<String, dynamic> toUpsertParams({required String operationId}) => {
        'operationId': operationId,
        if (id.isNotEmpty) 'id': id,
        if (id.isNotEmpty) 'expectedVersion': version,
        'parentId': parentId,
        'recordType': recordType,
        'seasonYear': seasonYear,
        'category': category,
        'crop': crop,
        'variety': variety,
        'controlVariety': controlVariety,
        'sourceName': sourceName,
        'region': region,
        'farmName': farmName,
        'farmId': farmId,
        'cultivationType': cultivationType,
        'quantityText': quantityText,
        'shipDate': shipDate?.toJson(),
        'sowDate': sowDate?.toJson(),
        'transplantDate': transplantDate?.toJson(),
        'harvestDate': harvestDate?.toJson(),
        'nextCheckDate': nextCheckDate?.toJson(),
        'stage': stage,
        'outcome': outcome,
        'memo': memo,
        'todoMemo': todoMemo,
      };
}

class CropMilestonePoint {
  const CropMilestonePoint({
    required this.key,
    required this.stageLabel,
    required this.span,
    required this.color,
    this.inherited = false,
  });

  final String key; // ship | sow | transplant | harvest | check
  final String stageLabel;
  final CropDateSpan span;
  final Color color;
  final bool inherited;

  DateTime? get anchor => span.midDate;
}

class CropLineSegment {
  const CropLineSegment({
    required this.start,
    required this.end,
    required this.color,
    required this.label,
    this.dashed = false,
    this.openEnded = false,
  });

  final DateTime start;
  final DateTime end;
  final Color color;
  final String label;
  final bool dashed;
  final bool openEnded;
}

class CropVisualTimeline {
  const CropVisualTimeline({required this.points, required this.segments});
  final List<CropMilestonePoint> points;
  final List<CropLineSegment> segments;

  bool get hasAnyCalendarDate => points.any((p) => p.span.hasCalendarRange);

  static CropVisualTimeline build(CropStatusItem item, {CropStatusItem? parent, DateTime? now}) {
    final today = cropDateOnly(now ?? DateTime.now());
    final points = <CropMilestonePoint>[];

    final ship = item.shipDate ?? parent?.shipDate;
    final shipInherited = item.shipDate == null && parent?.shipDate != null;
    if (ship != null) {
      points.add(CropMilestonePoint(key: 'ship', stageLabel: '출고', span: ship, color: kStageShipColor, inherited: shipInherited));
    }
    final sow = item.sowDate ?? parent?.sowDate;
    final sowInherited = item.sowDate == null && parent?.sowDate != null;
    if (sow != null) {
      points.add(CropMilestonePoint(key: 'sow', stageLabel: '파종', span: sow, color: kStageSowColor, inherited: sowInherited));
    }
    if (item.transplantDate != null) {
      points.add(CropMilestonePoint(key: 'transplant', stageLabel: '정식', span: item.transplantDate!, color: kStageTransplantColor));
    }
    if (item.harvestDate != null) {
      points.add(CropMilestonePoint(key: 'harvest', stageLabel: '수확', span: item.harvestDate!, color: kStageHarvestColor));
    }
    if (item.nextCheckDate != null) {
      points.add(CropMilestonePoint(key: 'check', stageLabel: '확인', span: item.nextCheckDate!, color: kStageCheckColor));
    }

    final segments = <CropLineSegment>[];
    DateTime? shipStart = ship?.startDate;
    DateTime? sowStart = sow?.startDate;
    DateTime? sowEnd = sow?.endDate;
    DateTime? transStart = item.transplantDate?.startDate;
    DateTime? transEnd = item.transplantDate?.endDate;
    DateTime? harvestEnd = item.harvestDate?.endDate;

    // 1. 출고 -> 파종 (또는 파종 없이 출고 -> 정식)
    if (shipStart != null && sowStart != null && !sowStart.isBefore(shipStart)) {
      segments.add(CropLineSegment(
        start: shipStart,
        end: sowEnd ?? sowStart,
        color: kStageShipColor,
        label: '출고→파종',
        dashed: (ship?.planned ?? false) || (sow?.planned ?? false),
      ));
    } else if (shipStart != null && sowStart == null && transStart != null && !transStart.isBefore(shipStart)) {
      segments.add(CropLineSegment(
        start: shipStart,
        end: transStart,
        color: kStageSowColor,
        label: '육묘·정식준비',
        dashed: (ship?.planned ?? false) || (item.transplantDate?.planned ?? false),
      ));
    }

    // 2. 파종 -> 정식 (육묘기)
    if (sowStart != null && transStart != null && !transStart.isBefore(sowStart)) {
      segments.add(CropLineSegment(
        start: sowStart,
        end: transEnd ?? transStart,
        color: kStageSowColor,
        label: '육묘기',
        dashed: (sow?.planned ?? false) || (item.transplantDate?.planned ?? false),
      ));
    }

    // 3. 정식 -> 수확 (재배기)
    if (transStart != null && harvestEnd != null && !harvestEnd.isBefore(transStart)) {
      segments.add(CropLineSegment(
        start: transStart,
        end: harvestEnd,
        color: kStageTransplantColor,
        label: '재배기',
        dashed: (item.transplantDate?.planned ?? false) || (item.harvestDate?.planned ?? false),
      ));
    } else if (transStart != null && harvestEnd == null && item.stage != '수확완료') {
      // 정식 후 수확 미입력: 진행 중임을 시각적으로 선으로 연결 (오늘 또는 정식+45일 중 적절한 구간)
      final defaultEnd = transStart.add(const Duration(days: 45));
      final liveEnd = today.isAfter(transStart) && today.difference(transStart).inDays <= 180
          ? (today.isAfter(defaultEnd) ? today : defaultEnd)
          : defaultEnd;
      segments.add(CropLineSegment(
        start: transStart,
        end: liveEnd,
        color: kStageTransplantColor,
        label: '재배중',
        dashed: item.transplantDate?.planned == true,
        openEnded: true,
      ));
    } else if (sowStart != null && transStart == null && harvestEnd != null && !harvestEnd.isBefore(sowStart)) {
      // 직파 -> 수확
      segments.add(CropLineSegment(
        start: sowStart,
        end: harvestEnd,
        color: kStageTransplantColor,
        label: '직파재배',
        dashed: (sow?.planned ?? false) || (item.harvestDate?.planned ?? false),
      ));
    } else if (shipStart != null && sowStart == null && transStart == null && harvestEnd != null && !harvestEnd.isBefore(shipStart)) {
      segments.add(CropLineSegment(
        start: shipStart,
        end: harvestEnd,
        color: kStageTransplantColor,
        label: '재배완료',
        dashed: item.harvestDate?.planned == true,
      ));
    }

    return CropVisualTimeline(points: points, segments: segments);
  }
}

enum CropTodoBucket { all, upcoming, growing, needsDate, planned }

bool cropMatchesBucket(CropStatusItem item, CropTodoBucket bucket, {CropStatusItem? parent, DateTime? now}) {
  if (bucket == CropTodoBucket.all) return true;
  final today = cropDateOnly(now ?? DateTime.now());
  final soonEnd = today.add(const Duration(days: 14));
  final dates = [item.shipDate, item.sowDate, item.transplantDate, item.harvestDate, item.nextCheckDate]
      .whereType<CropDateSpan>()
      .toList();

  switch (bucket) {
    case CropTodoBucket.upcoming:
      return dates.any((d) {
        final s = d.startDate;
        final e = d.endDate ?? s;
        if (s == null || e == null) return false;
        return !e.isBefore(today) && !s.isAfter(soonEnd);
      });
    case CropTodoBucket.growing:
      return item.stage == '재배중' || item.stage == '육묘중';
    case CropTodoBucket.needsDate:
      return item.todoMemo.isNotEmpty ||
          item.outcome == '재확인필요' ||
          dates.any((d) => d.precision == 'tbd' && !d.planned) ||
          (!item.isLot && dates.isEmpty && item.stage != '수확완료');
    case CropTodoBucket.planned:
      return item.stage == '예정' || item.outcome == '예정' || dates.any((d) => d.planned);
    case CropTodoBucket.all:
      return true;
  }
}

Color outcomeChipBg(String outcome) {
  switch (outcome) {
    case '재배희망':
      return const Color(0xffdcfce7);
    case '재확인필요':
      return const Color(0xfffef3c7);
    case '미희망':
      return const Color(0xfffee2e2);
    case '확인불가':
      return const Color(0xfff1f5f9);
    case '수확완료':
      return const Color(0xffdbeafe);
    case '예정':
      return const Color(0xfff3e8ff);
    default:
      return const Color(0xffeef3f0);
  }
}

Color outcomeChipFg(String outcome) {
  switch (outcome) {
    case '재배희망':
      return const Color(0xff166534);
    case '재확인필요':
      return const Color(0xff92400e);
    case '미희망':
      return const Color(0xff991b1b);
    case '확인불가':
      return const Color(0xff475569);
    case '수확완료':
      return const Color(0xff1d4ed8);
    case '예정':
      return const Color(0xff6b21a8);
    default:
      return const Color(0xff1e6247);
  }
}

/// 월 전체·초/중/하순·6일 이상 장기 구간은 일간 달력 셀에 매일 반복하지 않고
/// 월간 기간 일정 배너에 1회만 깔끔하게 표시합니다.
bool isCalendarWideSpan(CropDateSpan span) {
  if (const {'month', 'early_month', 'mid_month', 'late_month'}.contains(span.precision)) {
    return true;
  }
  final s = span.startDate;
  final e = span.endDate ?? s;
  if (s != null && e != null && e.difference(s).inDays >= 6) {
    return true;
  }
  return false;
}

/// 캘린더의 특정 날짜(day)에 걸치는 일정 이벤트 요약.
class CropCalendarEvent {
  const CropCalendarEvent({
    required this.item,
    required this.stageLabel,
    required this.dateLabel,
    required this.color,
    required this.planned,
    required this.isRangeStart,
    required this.isRangeEnd,
    required this.isMultiDay,
    this.isWidePeriod = false,
  });

  final CropStatusItem item;
  final String stageLabel;
  final String dateLabel;
  final Color color;
  final bool planned;
  final bool isRangeStart;
  final bool isRangeEnd;
  final bool isMultiDay;
  final bool isWidePeriod;
}

List<CropCalendarEvent> cropEventsForDay(
  List<CropStatusItem> items,
  DateTime day, {
  Map<String, CropStatusItem>? byId,
  bool includeWidePeriods = false,
}) {
  final target = cropDateOnly(day);
  final out = <CropCalendarEvent>[];
  for (final item in items) {
    final slots = <(String, CropDateSpan?, Color)>[
      ('출고', item.shipDate, kStageShipColor),
      ('파종', item.sowDate, kStageSowColor),
      ('정식', item.transplantDate, kStageTransplantColor),
      ('수확', item.harvestDate, kStageHarvestColor),
      ('확인', item.nextCheckDate, kStageCheckColor),
    ];
    for (final (stageLabel, span, color) in slots) {
      if (span == null) continue;
      final wide = isCalendarWideSpan(span);
      if (wide && !includeWidePeriods) continue;
      final s = span.startDate;
      final e = span.endDate ?? s;
      if (s == null || e == null) continue;
      if (!target.isBefore(s) && !target.isAfter(e)) {
        out.add(CropCalendarEvent(
          item: item,
          stageLabel: stageLabel,
          dateLabel: span.displayLabel,
          color: color,
          planned: span.planned,
          isRangeStart: target == s,
          isRangeEnd: target == e,
          isMultiDay: s != e,
          isWidePeriod: wide,
        ));
      }
    }
  }
  return out;
}

/// 해당 월에 걸치는 월/초·중·하순/장기 기간 일정을 중복 없이 1건씩 반환합니다.
List<CropCalendarEvent> cropWidePeriodEventsForMonth(
  List<CropStatusItem> items,
  int year,
  int month,
) {
  final monthStart = DateTime(year, month, 1);
  final monthEnd = DateTime(year, month + 1, 0);
  final out = <CropCalendarEvent>[];
  for (final item in items) {
    final slots = <(String, CropDateSpan?, Color)>[
      ('출고', item.shipDate, kStageShipColor),
      ('파종', item.sowDate, kStageSowColor),
      ('정식', item.transplantDate, kStageTransplantColor),
      ('수확', item.harvestDate, kStageHarvestColor),
      ('확인', item.nextCheckDate, kStageCheckColor),
    ];
    for (final (stageLabel, span, color) in slots) {
      if (span == null || !isCalendarWideSpan(span)) continue;
      final s = span.startDate;
      final e = span.endDate ?? s;
      if (s == null || e == null) continue;
      if (!e.isBefore(monthStart) && !s.isAfter(monthEnd)) {
        out.add(CropCalendarEvent(
          item: item,
          stageLabel: stageLabel,
          dateLabel: span.displayLabel,
          color: color,
          planned: span.planned,
          isRangeStart: true,
          isRangeEnd: true,
          isMultiDay: true,
          isWidePeriod: true,
        ));
      }
    }
  }
  return out;
}

/// 해당 월에 확정/단기 일정이 몇 건 있는지 계산합니다.
int cropExactEventCountForMonth(List<CropStatusItem> items, int year, int month) {
  final monthStart = DateTime(year, month, 1);
  final monthEnd = DateTime(year, month + 1, 0);
  var count = 0;
  for (final item in items) {
    for (final span in [item.shipDate, item.sowDate, item.transplantDate, item.harvestDate, item.nextCheckDate]) {
      if (span == null || isCalendarWideSpan(span)) continue;
      final s = span.startDate;
      final e = span.endDate ?? s;
      if (s == null || e == null) continue;
      if (!e.isBefore(monthStart) && !s.isAfter(monthEnd)) {
        count++;
      }
    }
  }
  return count;
}

/// 타임라인에 실제 일정이 분포한 시작월~종료월 범위를 계산합니다 (빈 겨울 월 제거).
({DateTime start, DateTime end}) cropTimelineActiveBounds(
  List<CropStatusItem> items,
  int seasonYear, {
  Map<String, CropStatusItem>? byId,
  DateTime? now,
}) {
  int? minMonth;
  int? maxMonth;
  for (final item in items) {
    final parent = item.parentId.isNotEmpty && byId != null ? byId[item.parentId] : null;
    final tl = CropVisualTimeline.build(item, parent: parent, now: now);
    for (final pt in tl.points) {
      final s = pt.span.startDate;
      final e = pt.span.endDate ?? s;
      if (s != null && s.year == seasonYear) {
        minMonth = minMonth == null ? s.month : (s.month < minMonth ? s.month : minMonth);
      }
      if (e != null && e.year == seasonYear) {
        maxMonth = maxMonth == null ? e.month : (e.month > maxMonth ? e.month : maxMonth);
      }
    }
    for (final seg in tl.segments) {
      if (seg.start.year == seasonYear) {
        minMonth = minMonth == null ? seg.start.month : (seg.start.month < minMonth ? seg.start.month : minMonth);
      }
      if (seg.end.year == seasonYear) {
        maxMonth = maxMonth == null ? seg.end.month : (seg.end.month > maxMonth ? seg.end.month : maxMonth);
      }
    }
  }
  if (minMonth == null || maxMonth == null) {
    return (start: DateTime(seasonYear, 1, 1), end: DateTime(seasonYear, 12, 31));
  }
  final startMonth = minMonth.clamp(1, 12);
  final endMonth = maxMonth.clamp(startMonth, 12);
  return (
    start: DateTime(seasonYear, startMonth, 1),
    end: DateTime(seasonYear, endMonth + 1, 0),
  );
}
