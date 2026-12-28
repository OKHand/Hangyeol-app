import 'package:flutter/material.dart';

const kCropStages = ['예정', '출고', '육묘중', '재배중', '수확중', '수확완료'];
const kCropOutcomes = ['진행중', '수확완료', '재배희망', '재확인필요', '미희망', '확인불가', '예정'];
const kCropCategories = ['시교', '주요품종'];
const kCropSeedBatch2026 = 'sample_2026_memo';

/// 7단계 무지개(빨·주·노·초·파·남·보) 시인성 고대비 팔레트
const kStageShipColor = Color(0xffdc2626); // 빨강: 종자출고
const kStageSowColor = Color(0xffea580c); // 주황: 파종·직파
const kStageSeedlingShipColor = Color(0xffca8a04); // 노랑(딥 골드): 모종出
const kStageTransplantColor = Color(0xff16a34a); // 초록: 정식
const kStageHarvestColor = Color(0xff2563eb); // 파랑: 수확(시작·기간)
const kStageHarvestEndColor = Color(0xff1d4ed8); // 진파랑: 수확完(종료)
const kStageCheckColor = Color(0xff4338ca); // 남색: 확인·점검
const kStageEtcColor = Color(0xff9333ea); // 보라: 기타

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
    this.seedlingShipDate,
    this.transplantDate,
    this.harvestDate,
    this.harvestEndDate,
    this.nextCheckDate,
    this.etcDate,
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
  final CropDateSpan? shipDate; // 빨강: 종자출고
  final CropDateSpan? sowDate; // 주황: 파종·직파
  final CropDateSpan? seedlingShipDate; // 노랑: 모종出
  final CropDateSpan? transplantDate; // 초록: 정식
  final CropDateSpan? harvestDate; // 파랑: 수확(시작·기간)
  final CropDateSpan? harvestEndDate; // 진파랑: 수확完(종료)
  final CropDateSpan? nextCheckDate; // 남색: 확인·점검
  final CropDateSpan? etcDate; // 보라: 기타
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

  /// 출고처 또는 농가(지역 포함) 대표 명칭을 반환합니다. (항상 품목·품종보다 먼저 표시)
  String get partyLabel {
    if (isLot) {
      if (sourceName.isNotEmpty) {
        return region.isNotEmpty && !sourceName.contains(region) ? '$region $sourceName' : sourceName;
      }
      if (farmName.isNotEmpty) {
        return region.isNotEmpty && !farmName.contains(region) ? '$region $farmName' : farmName;
      }
      if (region.isNotEmpty) return region;
      return '출고 묶음';
    }
    if (farmName.isNotEmpty) {
      return region.isNotEmpty && !farmName.contains(region) ? '$region $farmName' : farmName;
    }
    if (sourceName.isNotEmpty) {
      return region.isNotEmpty && !sourceName.contains(region) ? '$region $sourceName' : sourceName;
    }
    if (region.isNotEmpty) return region;
    return '';
  }

  /// 단일 제목 표기: 출고처/농가 우선, 없을 때만 품목·품종으로 대체합니다.
  String get displayTitle {
    final party = partyLabel;
    return party.isNotEmpty ? party : shortCropVariety;
  }

  /// 목록·타임라인·캘린더·인쇄 공통 1줄 제목: 항상 [출고처/농가] · [품목 · 품종] 순으로 통일.
  String rowHeadline({int childCount = 0, bool includeQuantity = false}) {
    final party = partyLabel;
    final base = party.isNotEmpty ? '$party · $shortCropVariety' : shortCropVariety;
    final qty = includeQuantity && !isLot && quantityText.isNotEmpty ? ' · $quantityText' : '';
    final kids = isLot && childCount > 0 ? ' ($childCount농가)' : '';
    return '$base$qty$kids';
  }

  String get shortCropVariety => variety.isNotEmpty ? '$crop · $variety' : crop;

  String get photoTargetFarm => farmName.isNotEmpty ? farmName : sourceName;

  /// 하위 농가 건은 상위 출고 묶음의 종자출고/파종일을 참고 일정으로 이어서 표시할 수 있습니다.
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
    CropDateSpan? seedlingShipDate,
    bool clearSeedlingShipDate = false,
    CropDateSpan? transplantDate,
    bool clearTransplantDate = false,
    CropDateSpan? harvestDate,
    bool clearHarvestDate = false,
    CropDateSpan? harvestEndDate,
    bool clearHarvestEndDate = false,
    CropDateSpan? nextCheckDate,
    bool clearNextCheckDate = false,
    CropDateSpan? etcDate,
    bool clearEtcDate = false,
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
        seedlingShipDate: clearSeedlingShipDate ? null : (seedlingShipDate ?? this.seedlingShipDate),
        transplantDate: clearTransplantDate ? null : (transplantDate ?? this.transplantDate),
        harvestDate: clearHarvestDate ? null : (harvestDate ?? this.harvestDate),
        harvestEndDate: clearHarvestEndDate ? null : (harvestEndDate ?? this.harvestEndDate),
        nextCheckDate: clearNextCheckDate ? null : (nextCheckDate ?? this.nextCheckDate),
        etcDate: clearEtcDate ? null : (etcDate ?? this.etcDate),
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
        seedlingShipDate: CropDateSpan.fromJson(j['seedlingShipDate']),
        transplantDate: CropDateSpan.fromJson(j['transplantDate']),
        harvestDate: CropDateSpan.fromJson(j['harvestDate']),
        harvestEndDate: CropDateSpan.fromJson(j['harvestEndDate']),
        nextCheckDate: CropDateSpan.fromJson(j['nextCheckDate']),
        etcDate: CropDateSpan.fromJson(j['etcDate']),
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
        'seedlingShipDate': seedlingShipDate?.toJson(),
        'transplantDate': transplantDate?.toJson(),
        'harvestDate': harvestDate?.toJson(),
        'harvestEndDate': harvestEndDate?.toJson(),
        'nextCheckDate': nextCheckDate?.toJson(),
        'etcDate': etcDate?.toJson(),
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

  final String key; // ship | sow | seedlingShip | transplant | harvest | check | etc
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
    if (item.seedlingShipDate != null) {
      points.add(CropMilestonePoint(key: 'seedlingShip', stageLabel: '모종出', span: item.seedlingShipDate!, color: kStageSeedlingShipColor));
    }
    if (item.transplantDate != null) {
      points.add(CropMilestonePoint(key: 'transplant', stageLabel: '정식', span: item.transplantDate!, color: kStageTransplantColor));
    }
    if (item.harvestDate != null) {
      points.add(CropMilestonePoint(key: 'harvest', stageLabel: '수확', span: item.harvestDate!, color: kStageHarvestColor));
    }
    if (item.harvestEndDate != null) {
      points.add(CropMilestonePoint(key: 'harvestEnd', stageLabel: '수확完', span: item.harvestEndDate!, color: kStageHarvestEndColor));
    }
    if (item.nextCheckDate != null) {
      points.add(CropMilestonePoint(key: 'check', stageLabel: '확인', span: item.nextCheckDate!, color: kStageCheckColor));
    }
    if (item.etcDate != null) {
      points.add(CropMilestonePoint(key: 'etc', stageLabel: '기타', span: item.etcDate!, color: kStageEtcColor));
    }

    // 순서대로 존재하는 핵심 생육 단계(출고 -> 파종 -> 모종出 -> 정식 -> 수확 -> 수확完)를 무지개 색상 구간선으로 연결
    final orderedCore = <CropMilestonePoint>[
      for (final p in points)
        if (const {'ship', 'sow', 'seedlingShip', 'transplant', 'harvest', 'harvestEnd'}.contains(p.key) && p.span.hasCalendarRange) p,
    ];

    final segments = <CropLineSegment>[];
    for (var i = 0; i + 1 < orderedCore.length; i++) {
      final from = orderedCore[i];
      final to = orderedCore[i + 1];
      final s = from.span.startDate;
      final e = to.span.endDate ?? to.span.startDate;
      if (s != null && e != null && !e.isBefore(s)) {
        // 구간 색상은 출발 단계의 무지개 색을 따라감 (출고→빨, 파종→주, 모종出→노, 정식→초, 수확→수확完→파)
        segments.add(CropLineSegment(
          start: s,
          end: e,
          color: from.color,
          label: '${from.stageLabel}→${to.stageLabel}',
          dashed: from.span.planned || to.span.planned,
        ));
      }
    }

    // 수확 자체가 기간(시작~종료)으로 입력된 경우 파란 수확 기간 바 표시
    final harvestStart = item.harvestDate?.startDate;
    final harvestSpanEnd = item.harvestDate?.endDate;
    final harvestFinish = item.harvestEndDate?.endDate ?? item.harvestEndDate?.startDate;
    final hasHarvestRange = harvestStart != null && harvestSpanEnd != null && harvestSpanEnd.isAfter(harvestStart);
    if (hasHarvestRange && harvestFinish == null) {
      segments.add(CropLineSegment(
        start: harvestStart,
        end: harvestSpanEnd,
        color: kStageHarvestColor,
        label: '수확기간',
        dashed: item.harvestDate?.planned == true,
      ));
    }

    // 수확 시작만 입력되고 수확完 미입력 시: 파란색 수확중 오픈 바 추가
    if (harvestStart != null && !hasHarvestRange && harvestFinish == null && item.stage != '수확완료') {
      final defaultEnd = harvestStart.add(const Duration(days: 30));
      final liveEnd = today.isAfter(harvestStart) && today.difference(harvestStart).inDays <= 180
          ? (today.isAfter(defaultEnd) ? today : defaultEnd)
          : defaultEnd;
      segments.add(CropLineSegment(
        start: harvestStart,
        end: liveEnd,
        color: kStageHarvestColor,
        label: '수확중',
        dashed: item.harvestDate?.planned == true,
        openEnded: true,
      ));
    }

    // 정식 후 수확/수확完 미입력 시: 초록색 재배 진행중 오픈 바 추가
    final transStart = item.transplantDate?.startDate;
    if (transStart != null && harvestStart == null && harvestFinish == null && item.stage != '수확완료') {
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
    }

    return CropVisualTimeline(points: points, segments: segments);
  }
}

enum CropTodoBucket { all, upcoming, growing, needsDate, planned }

bool cropMatchesBucket(CropStatusItem item, CropTodoBucket bucket, {CropStatusItem? parent, DateTime? now}) {
  if (bucket == CropTodoBucket.all) return true;
  final today = cropDateOnly(now ?? DateTime.now());
  final soonEnd = today.add(const Duration(days: 14));
  final dates = [
    item.shipDate,
    item.sowDate,
    item.seedlingShipDate,
    item.transplantDate,
    item.harvestDate,
    item.harvestEndDate,
    item.nextCheckDate,
    item.etcDate,
  ].whereType<CropDateSpan>().toList();

  switch (bucket) {
    case CropTodoBucket.upcoming:
      return dates.any((d) {
        final s = d.startDate;
        final e = d.endDate ?? s;
        if (s == null || e == null) return false;
        return !e.isBefore(today) && !s.isAfter(soonEnd);
      });
    case CropTodoBucket.growing:
      return item.stage == '재배중' || item.stage == '육묘중' || item.stage == '수확중';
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
    required this.shortStageLabel,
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
  final String shortStageLabel;
  final String dateLabel;
  final Color color;
  final bool planned;
  final bool isRangeStart;
  final bool isRangeEnd;
  final bool isMultiDay;
  final bool isWidePeriod;
}

final _naturalTokenRe = RegExp(r'\d+|\D+');

int _compareNaturalText(String a, String b) {
  final sa = a.trim().toLowerCase();
  final sb = b.trim().toLowerCase();
  if (sa == sb) return 0;
  final ta = _naturalTokenRe.allMatches(sa).map((m) => m.group(0)!).toList();
  final tb = _naturalTokenRe.allMatches(sb).map((m) => m.group(0)!).toList();
  final len = ta.length < tb.length ? ta.length : tb.length;
  for (var i = 0; i < len; i++) {
    final na = int.tryParse(ta[i]);
    final nb = int.tryParse(tb[i]);
    final cmp = (na != null && nb != null) ? na.compareTo(nb) : ta[i].compareTo(tb[i]);
    if (cmp != 0) return cmp;
  }
  return ta.length.compareTo(tb.length);
}

/// 모든 보기 방식(타임라인·캘린더·리스트·인쇄) 공통 정렬: 품목(crop) → 품종(variety) → 묶음 우선 → 출고처/농가 → 일정순.
int compareCropStatusByCropVariety(CropStatusItem a, CropStatusItem b) {
  final cropCmp = _compareNaturalText(a.crop, b.crop);
  if (cropCmp != 0) return cropCmp;
  final varCmp = _compareNaturalText(a.variety, b.variety);
  if (varCmp != 0) return varCmp;
  if (a.isLot != b.isLot) return a.isLot ? -1 : 1;
  final partyCmp = _compareNaturalText(a.displayTitle, b.displayTitle);
  if (partyCmp != 0) return partyCmp;
  final da = a.transplantDate?.startDate ??
      a.seedlingShipDate?.startDate ??
      a.sowDate?.startDate ??
      a.shipDate?.startDate ??
      a.harvestDate?.startDate ??
      a.harvestEndDate?.startDate ??
      a.etcDate?.startDate;
  final db = b.transplantDate?.startDate ??
      b.seedlingShipDate?.startDate ??
      b.sowDate?.startDate ??
      b.shipDate?.startDate ??
      b.harvestDate?.startDate ??
      b.harvestEndDate?.startDate ??
      b.etcDate?.startDate;
  if (da != null && db != null) return da.compareTo(db);
  if (da != null) return -1;
  if (db != null) return 1;
  return a.id.compareTo(b.id);
}

int _stageRank(String stageLabel) => switch (stageLabel) {
      '출고' => 0,
      '파종' => 1,
      '모종出' => 2,
      '정식' => 3,
      '수확' => 4,
      '수확完' => 5,
      '확인' => 6,
      '기타' => 7,
      _ => 8,
    };

List<(String, String, CropDateSpan?, Color)> _itemStageSlots(CropStatusItem item) => [
      ('출고', '출고', item.shipDate, kStageShipColor),
      ('파종', '파종', item.sowDate, kStageSowColor),
      ('모종出', '모종出', item.seedlingShipDate, kStageSeedlingShipColor),
      ('정식', '정식', item.transplantDate, kStageTransplantColor),
      ('수확', '수확', item.harvestDate, kStageHarvestColor),
      ('수확完', '수확完', item.harvestEndDate, kStageHarvestEndColor),
      ('확인', '확인', item.nextCheckDate, kStageCheckColor),
      ('기타', '기타', item.etcDate, kStageEtcColor),
    ];

List<CropCalendarEvent> cropEventsForDay(
  List<CropStatusItem> items,
  DateTime day, {
  Map<String, CropStatusItem>? byId,
  bool includeWidePeriods = false,
}) {
  final target = cropDateOnly(day);
  final out = <CropCalendarEvent>[];
  for (final item in items) {
    for (final (stageLabel, shortLabel, span, color) in _itemStageSlots(item)) {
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
          shortStageLabel: shortLabel,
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
  out.sort((a, b) {
    final cmp = compareCropStatusByCropVariety(a.item, b.item);
    if (cmp != 0) return cmp;
    return _stageRank(a.stageLabel).compareTo(_stageRank(b.stageLabel));
  });
  return out;
}

/// 해당 월에 걸치는 월/초·중·하순/장기 기간 일정을 중복 없이 1건씩 반환합니다. (품목 → 품종순 정렬)
List<CropCalendarEvent> cropWidePeriodEventsForMonth(
  List<CropStatusItem> items,
  int year,
  int month,
) {
  final monthStart = DateTime(year, month, 1);
  final monthEnd = DateTime(year, month + 1, 0);
  final out = <CropCalendarEvent>[];
  for (final item in items) {
    for (final (stageLabel, shortLabel, span, color) in _itemStageSlots(item)) {
      if (span == null || !isCalendarWideSpan(span)) continue;
      final s = span.startDate;
      final e = span.endDate ?? s;
      if (s == null || e == null) continue;
      if (!e.isBefore(monthStart) && !s.isAfter(monthEnd)) {
        out.add(CropCalendarEvent(
          item: item,
          stageLabel: stageLabel,
          shortStageLabel: shortLabel,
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
  out.sort((a, b) {
    final cmp = compareCropStatusByCropVariety(a.item, b.item);
    if (cmp != 0) return cmp;
    return _stageRank(a.stageLabel).compareTo(_stageRank(b.stageLabel));
  });
  return out;
}

/// 해당 월에 확정/단기 일정이 몇 건 있는지 계산합니다.
int cropExactEventCountForMonth(List<CropStatusItem> items, int year, int month) {
  final monthStart = DateTime(year, month, 1);
  final monthEnd = DateTime(year, month + 1, 0);
  var count = 0;
  for (final item in items) {
    for (final (_, _, span, _) in _itemStageSlots(item)) {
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
