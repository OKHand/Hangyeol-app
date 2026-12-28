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
  test('CropVisualTimeline connects stages with spans and inherits parent dates', () {
    final lot = CropStatusItem.fromJson(_sampleItems()[0]);
    final plot = CropStatusItem.fromJson(_sampleItems()[1]);
    final tl = CropVisualTimeline.build(plot, parent: lot, now: DateTime(2026, 8, 10));
    expect(tl.points.map((p) => p.key), ['ship', 'transplant']);
    expect(tl.segments.length, 2); // ship->transplant + open-ended transplant->live
    expect(tl.segments.last.openEnded, isTrue);

    final onion = CropStatusItem.fromJson(_sampleItems()[2]);
    final events = cropEventsForDay([lot, plot, onion], DateTime(2026, 9, 7));
    expect(events.length, 1);
    expect(events.single.stageLabel, '파종');
    expect(events.single.isMultiDay, isTrue);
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
          now: DateTime(2026, 8, 1),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // 기본은 작황현황 타임라인 뷰 + 관리자 샘플 삭제 배너 노출
    expect(find.byKey(const Key('crop-hub-tab-status')), findsOneWidget);
    expect(find.byKey(const Key('crop-hub-tab-photos')), findsOneWidget);
    expect(find.byKey(const Key('timeline-label-plot-1')), findsOneWidget);
    expect(find.byKey(const Key('crop-clear-seed-batch')), findsOneWidget);

    // 캘린더 뷰 전환
    await tester.tap(find.byKey(const Key('crop-view-calendar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('calendar-prev-month')), findsOneWidget);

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
