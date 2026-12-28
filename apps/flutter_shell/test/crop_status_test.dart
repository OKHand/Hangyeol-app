import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hangyeol_platform/src/serverless/client.dart';
import 'package:hangyeol_platform/src/serverless/crop_hub_page.dart';
import 'package:hangyeol_platform/src/serverless/crop_status_models.dart';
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
        'shipDate': {'label': '7/20', 'start': '2026-07-20', 'end': '2026-07-20', 'precision': 'exact', 'planned': false},
        'transplantDate': {'label': '7/21', 'start': '2026-07-21', 'end': '2026-07-21', 'precision': 'exact', 'planned': false},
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
  test('CropVisualTimeline connects stages, fits active months, and deduplicates wide calendar spans', () {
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

    final tl = CropVisualTimeline.build(plot, parent: lot, now: DateTime(2026, 8, 10));
    expect(tl.points.map((p) => p.key), ['ship', 'transplant']);
    expect(tl.segments.length, 2);
    expect(tl.segments.last.openEnded, isTrue);

    // 5~9월 데이터만 있을 때 1월이 아닌 5월부터 자동 범위 계산
    final bounds = cropTimelineActiveBounds([lot, plot, onion], 2026, byId: {lot.id: lot}, now: DateTime(2026, 8, 10));
    expect(bounds.start, DateTime(2026, 5, 1));
    expect(bounds.end.month, greaterThanOrEqualTo(9));

    // 단기 구간(9/5~10, 6일 미만)은 일간 달력에 표시되고, '8월' 전체 기간은 일간 셀에서 제외되어 월간 배너에 1회만 표시
    final shortEvents = cropEventsForDay([lot, plot, onion, augustWide], DateTime(2026, 9, 7));
    expect(shortEvents.length, 1);
    expect(shortEvents.single.stageLabel, '파종');

    final augDayEvents = cropEventsForDay([lot, plot, onion, augustWide], DateTime(2026, 8, 15));
    expect(augDayEvents, isEmpty);

    final augWideEvents = cropWidePeriodEventsForMonth([lot, plot, onion, augustWide], 2026, 8);
    expect(augWideEvents.length, 1);
    expect(augWideEvents.single.item.id, 'wide-1');
  });

  testWidgets('CropHubPage switches between 작황현황/작황 사진 and 타임라인/캘린더/리스트 views on mobile', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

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
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // 기본은 작황현황 시즌전체 타임라인 뷰 + 접이식 필터 토글 + 관리자 샘플 삭제 배너 노출
    expect(find.byKey(const Key('crop-hub-tab-status')), findsOneWidget);
    expect(find.byKey(const Key('crop-hub-tab-photos')), findsOneWidget);
    expect(find.byKey(const Key('crop-toggle-filters')), findsOneWidget);
    expect(find.byKey(const Key('timeline-zoom-season')), findsOneWidget);
    expect(find.byKey(const Key('timeline-label-plot-1')), findsOneWidget);
    expect(find.byKey(const Key('crop-clear-seed-batch')), findsOneWidget);

    // 캘린더 뷰 전환 -> 하단 리스트형 카드(calendar-agenda-plot-1-정식)가 바로 보이고 탭하면 상세 시트 열림
    await tester.tap(find.byKey(const Key('crop-view-calendar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calendar-prev-month')), findsOneWidget);
    expect(find.byKey(const Key('calendar-agenda-plot-1-정식')), findsOneWidget);

    await tester.tap(find.byKey(const Key('calendar-agenda-plot-1-정식')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-outcome-재배희망')), findsOneWidget);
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
