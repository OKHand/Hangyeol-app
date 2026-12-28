import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hangyeol_platform/src/serverless/client.dart';
import 'package:hangyeol_platform/src/serverless/crop_hub_page.dart';
import 'package:hangyeol_platform/src/serverless/crop_status_models.dart';
import 'package:hangyeol_platform/src/serverless/crop_status_print.dart';
import 'package:hangyeol_platform/src/serverless/crop_status_timeline.dart';
import 'package:hangyeol_platform/src/ui/hangyeol_theme.dart';

class _FakeCropClient extends AppsScriptPlatformClient {
  _FakeCropClient(this.items, {this.seedBatchCount = 1})
      : super(Uri.parse('https://script.google.com/macros/s/test/exec'));

  List<Map<String, dynamic>> items;
  int seedBatchCount;
  final calls = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> call(String action, {Map<String, dynamic>? params, bool authenticated = true}) async {
    calls.add({'action': action, 'params': Map<String, dynamic>.from(params ?? const {})});
    if (action == 'cropStatus.list') {
      return {
        'ready': true,
        'items': items,
        'suggestions': {
          'crop': ['방울토마토', '양파', '가지'],
          'variety': ['크런치', '맘모스킹', '넘버원'],
          'region': ['부여', '서산', '광주'],
          'farmName': ['백승호', '유충곤', '이상우'],
          'sourceName': ['평택한국표준육묘', '서산아그로'],
        },
        'seedBatchCount': seedBatchCount,
      };
    }
    if (action == 'cropStatus.upsert') {
      final p = Map<String, dynamic>.from(params ?? const {});
      final id = '${p['id'] ?? ''}';
      final idx = items.indexWhere((e) => e['id'] == id);
      if (idx >= 0) {
        final next = Map<String, dynamic>.from(items[idx])
          ..addAll(p)
          ..['version'] = 'v-next-${calls.length}';
        items[idx] = next;
        return {'item': next};
      }
      final created = {
        'id': 'created-${calls.length}',
        'version': 'v1',
        'createdBy': 'member@example.com',
        'seedBatch': '',
        ...p,
      };
      items.add(created);
      return {'item': created};
    }
    if (action == 'cropStatus.clearSeedBatch') {
      final before = items.length;
      items = items.where((i) => i['seedBatch'] != kCropSeedBatch2026).toList();
      final cleared = before - items.length;
      seedBatchCount = 0;
      return {'cleared': cleared, 'seedBatch': kCropSeedBatch2026};
    }
    if (action == 'photos.list') {
      return {
        'photos': <Map<String, dynamic>>[],
        'nextOffset': null,
        'total': 0,
        'suggestions': <String, dynamic>{},
        'groups': <String, dynamic>{},
        'config': {'ready': true, 'discordConfigured': false},
      };
    }
    return {};
  }
}

List<Map<String, dynamic>> _sampleItems() => [
      {
        'id': 'lot-1',
        'parentId': '',
        'recordType': 'lot',
        'seasonYear': 2026,
        'category': '시교',
        'crop': '방울토마토',
        'variety': '크런치',
        'sourceName': '평택한국표준육묘',
        'quantityText': '250립',
        'shipDate': {'label': '5/26', 'start': '2026-05-26', 'end': '2026-05-26', 'precision': 'exact', 'planned': false},
        'stage': '출고',
        'outcome': '진행중',
        'memo': '',
        'todoMemo': '',
        'seedBatch': kCropSeedBatch2026,
        'version': 'v1',
        'createdBy': 'owner@example.com',
      },
      {
        'id': 'plot-1',
        'parentId': 'lot-1',
        'recordType': 'plot',
        'seasonYear': 2026,
        'category': '시교',
        'crop': '방울토마토',
        'variety': '크런치',
        'sourceName': '평택한국표준육묘',
        'region': '부여',
        'farmName': '백승호',
        'quantityText': '50주',
        'seedlingShipDate': {'label': '7/20', 'start': '2026-07-20', 'end': '2026-07-20', 'precision': 'exact', 'planned': false},
        'transplantDate': {'label': '7/21', 'start': '2026-07-21', 'end': '2026-07-21', 'precision': 'exact', 'planned': false},
        'etcDate': {'label': '7/25 순치기', 'start': '2026-07-25', 'end': '2026-07-25', 'precision': 'exact', 'planned': true},
        'stage': '재배중',
        'outcome': '진행중',
        'memo': '착과 양호',
        'todoMemo': '수확 시기 확인',
        'seedBatch': kCropSeedBatch2026,
        'version': 'v1',
        'createdBy': 'owner@example.com',
      },
      {
        'id': 'plot-2',
        'parentId': '',
        'recordType': 'plot',
        'seasonYear': 2026,
        'category': '시교',
        'crop': '양파',
        'variety': '맘모스킹',
        'region': '논산연무',
        'farmName': '정주영',
        'quantityText': '3캔',
        'shipDate': {'label': '8/27', 'start': '2026-08-27', 'end': '2026-08-27', 'precision': 'exact', 'planned': false},
        'sowDate': {'label': '9/5~10', 'start': '2026-09-05', 'end': '2026-09-10', 'precision': 'range', 'planned': false},
        'stage': '육묘중',
        'outcome': '진행중',
        'memo': '',
        'todoMemo': '',
        'seedBatch': '',
        'version': 'v1',
        'createdBy': 'member@example.com',
      },
    ];

void main() {
  test('CropVisualTimeline connects 7 rainbow stages, fits active months, and builds escaped print HTML', () {
    final lot = CropStatusItem.fromJson(_sampleItems()[0]);
    final plot = CropStatusItem.fromJson(_sampleItems()[1]);
    final onion = CropStatusItem.fromJson(_sampleItems()[2]);
    final augustWide = CropStatusItem(
      id: 'wide-1',
      seasonYear: 2026,
      crop: '쪽파',
      variety: '평화1호',
      sourceName: '삼성플라스틱',
      shipDate: CropDateSpan.monthPart(2026, 8, 'month', planned: false, label: '8월'),
    );

    // 빨·주·노·초·파·남·보 7색 모두 고유 색상 검증
    final rainbowColors = {
      kStageShipColor,
      kStageSowColor,
      kStageSeedlingShipColor,
      kStageTransplantColor,
      kStageHarvestColor,
      kStageCheckColor,
      kStageEtcColor,
    };
    expect(rainbowColors.length, 7);

    // 부모 종자출고(빨) -> 농가 모종출고(노) -> 정식(초) -> 기타(보) 순서 연결 확인
    final tl = CropVisualTimeline.build(plot, parent: lot, now: DateTime(2026, 8, 10));
    expect(tl.points.map((p) => p.key), ['ship', 'seedlingShip', 'transplant', 'etc']);
    expect(tl.points[0].inherited, isTrue);
    expect(tl.points[1].color, kStageSeedlingShipColor);
    expect(tl.points[3].color, kStageEtcColor);
    expect(tl.segments.length, greaterThanOrEqualTo(3));

    // 5~9월 데이터만 있을 때 1월이 아닌 5월부터 자동 범위 계산
    final bounds = cropTimelineActiveBounds([lot, plot, onion], 2026, byId: {lot.id: lot}, now: DateTime(2026, 8, 10));
    expect(bounds.start, DateTime(2026, 5, 1));
    expect(bounds.end.month, greaterThanOrEqualTo(9));

    // 단기 구간(9/5~10)은 일간 달력에 표시되고, '8월' 전체 기간은 일간 셀에서 제외되어 월간 배너에 1회만 표시
    final shortEvents = cropEventsForDay([lot, plot, onion, augustWide], DateTime(2026, 9, 7));
    expect(shortEvents.length, 1);
    expect(shortEvents.single.stageLabel, '파종');

    final augDayEvents = cropEventsForDay([lot, plot, onion, augustWide], DateTime(2026, 8, 15));
    expect(augDayEvents, isEmpty);

    final augWideEvents = cropWidePeriodEventsForMonth([lot, plot, onion, augustWide], 2026, 8);
    expect(augWideEvents.length, 1);
    expect(augWideEvents.single.item.id, 'wide-1');

    // 인쇄 HTML 빌더 검증 (XSS 이스케이프 + 7색 범례 + 출고(모종)/기타 포함)
    final xssPlot = plot.copyWith(memo: '<script>alert(1)</script> & 특이사항');
    final rows = [
      CropDisplayRow(item: lot, depth: 0, childCount: 1),
      CropDisplayRow(item: xssPlot, parent: lot, depth: 1),
    ];
    final tlHtml = buildCropTimelinePrintHtml(
      rows: rows,
      seasonYear: 2026,
      filterSubtitle: '작물: 방울토마토',
      now: DateTime(2026, 7, 21),
      includeAutoPrintScript: false,
    );
    expect(tlHtml, contains('모종出'));
    expect(tlHtml, contains('기타'));
    expect(tlHtml, contains('&lt;script&gt;'));
    expect(tlHtml, isNot(contains('<script>alert(1)</script>')));

    final calHtml = buildCropCalendarPrintHtml(
      items: [lot, xssPlot],
      byId: {lot.id: lot, xssPlot.id: xssPlot},
      year: 2026,
      month: 7,
      filterSubtitle: '',
      now: DateTime(2026, 7, 21),
      includeAutoPrintScript: true,
    );
    expect(calHtml, contains('2026년 7월'));
    expect(calHtml, contains('window.print()'));
    expect(calHtml, contains('백승호'));

    final listHtml = buildCropListPrintHtml(
      rows: rows,
      seasonYear: 2026,
      filterSubtitle: '',
      now: DateTime(2026, 7, 21),
      includeAutoPrintScript: false,
    );
    expect(listHtml, contains('빨주노초파남보'));
    expect(listHtml, contains('7/25 순치기'));

    final singleHtml = buildSingleCropPrintHtml(
      item: xssPlot,
      parent: lot,
      children: const [],
      now: DateTime(2026, 7, 21),
      includeAutoPrintScript: false,
    );
    expect(singleHtml, contains('상위 출고 묶음'));
    expect(singleHtml, contains('모종出'));

    // 수확(시작) ~ 수확完(종료) 기간 막대 검증
    final harvestOngoing = plot.copyWith(
      harvestDate: CropDateSpan.exact(DateTime(2026, 9, 1)),
      stage: '수확중',
    );
    final ongoingTl = CropVisualTimeline.build(harvestOngoing, now: DateTime(2026, 9, 15));
    expect(ongoingTl.segments.any((s) => s.label == '수확중' && s.openEnded && s.color == kStageHarvestColor), isTrue);

    final harvestFinished = harvestOngoing.copyWith(
      harvestEndDate: CropDateSpan.exact(DateTime(2026, 10, 5)),
      stage: '수확완료',
    );
    final finishedTl = CropVisualTimeline.build(harvestFinished, now: DateTime(2026, 10, 10));
    expect(finishedTl.points.map((p) => p.stageLabel), containsAll(['수확', '수확完']));
    expect(finishedTl.segments.any((s) => s.label == '수확→수확完' && !s.openEnded && s.color == kStageHarvestColor), isTrue);
    expect(finishedTl.segments.any((s) => s.openEnded), isFalse);

    // 제목 통일: 묶음(lot)·농가(plot) 모두 출고처/농가가 품목·품종보다 먼저 표시
    expect(lot.displayTitle, '평택한국표준육묘');
    expect(lot.rowHeadline(childCount: 1), '평택한국표준육묘 · 방울토마토 · 크런치 (1농가)');
    expect(plot.displayTitle, '부여 백승호');
    expect(plot.rowHeadline(), '부여 백승호 · 방울토마토 · 크런치');

    // 모든 보기 방식 공통 정렬: 품목(crop) -> 품종(variety, 숫자 자연정렬 포함)순
    final unsorted = [
      CropStatusItem(
        id: 's1',
        seasonYear: 2026,
        crop: '오이',
        variety: '410',
        farmName: '김환창',
        transplantDate: CropDateSpan.exact(DateTime(2026, 8, 2)),
      ),
      CropStatusItem(
        id: 's2',
        seasonYear: 2026,
        crop: '방울토마토',
        variety: '크런치',
        farmName: '백승호',
        transplantDate: CropDateSpan.exact(DateTime(2026, 8, 2)),
      ),
      CropStatusItem(
        id: 's3',
        seasonYear: 2026,
        crop: '방울토마토',
        variety: '다이아나',
        sourceName: '조이프러그',
        transplantDate: CropDateSpan.exact(DateTime(2026, 8, 2)),
      ),
      CropStatusItem(
        id: 's4',
        seasonYear: 2026,
        crop: '오이',
        variety: '329',
        farmName: '문유건',
        transplantDate: CropDateSpan.exact(DateTime(2026, 8, 2)),
      ),
    ];
    final sorted = List<CropStatusItem>.from(unsorted)..sort(compareCropStatusByCropVariety);
    expect(sorted.map((i) => '${i.crop}-${i.variety}').toList(), [
      '방울토마토-다이아나',
      '방울토마토-크런치',
      '오이-329',
      '오이-410',
    ]);

    // 캘린더 일간 이벤트도 동일한 품목 -> 품종순으로 정렬됨
    final dayEvents = cropEventsForDay(unsorted, DateTime(2026, 8, 2));
    expect(dayEvents.map((e) => '${e.item.crop}-${e.item.variety}').toList(), [
      '방울토마토-다이아나',
      '방울토마토-크런치',
      '오이-329',
      '오이-410',
    ]);
  });

  testWidgets('CropHubPage switches views with unified calendar scroll, 7 rainbow stages, and printer export', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final printJobs = <({String title, String html, bool landscape})>[];
    final client = _FakeCropClient(_sampleItems(), seedBatchCount: 2)..token = 'a' * 64;
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(
      theme: buildHangyeolTheme(),
      home: Scaffold(
        body: CropHubPage(
          client: client,
          email: 'owner@example.com',
          canCreate: true,
          owner: true,
          canManage: true,
          onAuthError: (_) async {},
          now: DateTime(2026, 7, 21),
          printDispatcher: ({required title, required html, required landscape}) async {
            printJobs.add((title: title, html: html, landscape: landscape));
            return true;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // 기본은 작황현황 시즌전체 타임라인 뷰 + 상단 품목 빠른 필터 + 접이식 필터 토글 + 인쇄 버튼 + 관리자 샘플 삭제 배너 노출
    expect(find.byKey(const Key('crop-hub-tab-status')), findsOneWidget);
    expect(find.byKey(const Key('crop-hub-tab-photos')), findsOneWidget);
    expect(find.byKey(const Key('crop-toggle-filters')), findsOneWidget);
    expect(find.byKey(const Key('crop-print-button')), findsOneWidget);
    expect(find.byKey(const Key('quick-crop-bar')), findsOneWidget);
    expect(find.byKey(const Key('quick-crop-방울토마토')), findsOneWidget);
    expect(find.byKey(const Key('quick-crop-양파')), findsOneWidget);
    expect(find.byKey(const Key('timeline-zoom-season')), findsOneWidget);
    expect(find.byKey(const Key('timeline-label-plot-1')), findsOneWidget);
    expect(find.byKey(const Key('crop-clear-seed-batch')), findsOneWidget);

    // 상단 품목 빠른 필터: '양파' 1탭 -> 양파만 표시, 다시 '전체' 탭 -> 모두 복원
    await tester.tap(find.byKey(const Key('quick-crop-양파')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('timeline-label-plot-1')), findsNothing);
    expect(find.byKey(const Key('timeline-label-plot-2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('quick-crop-all')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('timeline-label-plot-1')), findsOneWidget);

    // 타임라인 7색 무지개 범례가 모바일(390px)에서도 잘림 없이 모두 표시되는지 확인
    expect(find.byKey(const Key('timeline-legend-bar')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('timeline-legend-bar')), matching: find.text('파종')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('timeline-legend-bar')), matching: find.text('모종出')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('timeline-legend-bar')), matching: find.text('수확~完')), findsOneWidget);

    // 인쇄 버튼 -> 타임라인 인쇄 실행 확인
    await tester.tap(find.byKey(const Key('crop-print-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('print-mode-timeline')), findsOneWidget);
    expect(find.byKey(const Key('print-mode-calendar')), findsOneWidget);
    expect(find.byKey(const Key('print-mode-list')), findsOneWidget);
    await tester.tap(find.byKey(const Key('print-mode-timeline')));
    await tester.pumpAndSettle();
    expect(printJobs.length, 1);
    expect(printJobs.last.landscape, isTrue);
    expect(printJobs.last.html, contains('모종出'));

    // 캘린더 뷰 전환 -> 통합 스크롤(calendar-unified-scroll) 안에 달력 + 하단 리스트형 카드가 함께 존재
    await tester.tap(find.byKey(const Key('crop-view-calendar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calendar-unified-scroll')), findsOneWidget);
    expect(find.byKey(const Key('calendar-prev-month')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('calendar-agenda-plot-1-정식')),
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('calendar-unified-scroll')),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(find.byKey(const Key('calendar-agenda-plot-1-정식')), findsOneWidget);

    // 캘린더 하단 카드 탭 -> 상세 시트에서 7색 단계(모종出, 수확完, 기타 포함) 및 단건 인쇄 확인
    await tester.tap(find.byKey(const Key('calendar-agenda-plot-1-정식')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-date-seedlingShip')), findsOneWidget);
    expect(find.byKey(const Key('detail-date-harvestEnd')), findsOneWidget);
    expect(find.byKey(const Key('detail-date-etc')), findsOneWidget);
    expect(find.byKey(const Key('detail-print')), findsOneWidget);

    await tester.tap(find.byKey(const Key('detail-print')));
    await tester.pumpAndSettle();
    expect(printJobs.length, 2);
    expect(printJobs.last.landscape, isFalse);
    expect(printJobs.last.html, contains('백승호'));

    Navigator.of(tester.element(find.byKey(const Key('detail-outcome-재배희망')))).pop();
    await tester.pumpAndSettle();

    // 리스트 뷰 전환 후 상세 열기 & 평가 태그 1탭 저장
    await tester.tap(find.byKey(const Key('crop-view-list')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('list-item-plot-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-outcome-재배희망')), findsOneWidget);

    await tester.tap(find.byKey(const Key('detail-outcome-재배희망')));
    await tester.pumpAndSettle();
    expect(client.calls.any((c) => c['action'] == 'cropStatus.upsert' && c['params']['outcome'] == '재배희망'), isTrue);

    // 시트 닫기 후 샘플 일괄 삭제 테스트
    Navigator.of(tester.element(find.byKey(const Key('detail-outcome-재배희망')))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('crop-clear-seed-batch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-clear-seed-batch')));
    await tester.pumpAndSettle();
    expect(client.calls.any((c) => c['action'] == 'cropStatus.clearSeedBatch'), isTrue);
    expect(find.byKey(const Key('list-item-plot-1')), findsNothing);
    expect(find.byKey(const Key('list-item-plot-2')), findsOneWidget);

    // 작황 사진 탭으로 전환
    await tester.tap(find.byKey(const Key('crop-hub-tab-photos')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photo-search-input')), findsOneWidget);
  });

  testWidgets('Member sees read-only on other user record and edit controls on own record', (tester) async {
    final client = _FakeCropClient(_sampleItems(), seedBatchCount: 2)..token = 'a' * 64;
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(
      theme: buildHangyeolTheme(),
      home: Scaffold(
        body: CropHubPage(
          client: client,
          email: 'member@example.com',
          canCreate: true,
          owner: false,
          canManage: false,
          onAuthError: (_) async {},
          now: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // 일반 직원은 샘플 일괄 삭제 배너를 보지 않음
    expect(find.byKey(const Key('crop-clear-seed-batch')), findsNothing);

    // 타인(owner) 작성 건 열기 -> 열람 전용, 삭제/전체수정 버튼 없음
    await tester.tap(find.byKey(const Key('crop-view-list')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('list-item-plot-1')));
    await tester.pumpAndSettle();
    expect(find.text('열람 전용'), findsOneWidget);
    expect(find.byKey(const Key('detail-full-edit')), findsNothing);
    expect(find.byKey(const Key('detail-delete')), findsNothing);

    Navigator.of(tester.element(find.text('열람 전용'))).pop();
    await tester.pumpAndSettle();

    // 본인(member) 작성 건 열기 -> 수정/삭제 버튼 표시
    await tester.tap(find.byKey(const Key('list-item-plot-2')));
    await tester.pumpAndSettle();
    expect(find.text('열람 전용'), findsNothing);
    expect(find.byKey(const Key('detail-full-edit')), findsOneWidget);
    expect(find.byKey(const Key('detail-delete')), findsOneWidget);
  });
}
