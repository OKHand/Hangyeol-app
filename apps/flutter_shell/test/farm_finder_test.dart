import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hangyeol_platform/src/serverless/client.dart';
import 'package:hangyeol_platform/src/serverless/farm_finder.dart';
import 'package:hangyeol_platform/src/serverless/farm_finder_settings.dart';

class _FakeClient extends AppsScriptPlatformClient {
  _FakeClient() : super(Uri.parse('https://script.google.com/macros/s/ff-test/exec'));

  final List<({String action, Map<String, dynamic>? params})> calls = [];
  bool geminiConfigured = true;
  String geminiModel = 'gemini-2.5-flash';

  @override
  Future<Map<String, dynamic>> call(
    String action, {
    Map<String, dynamic>? params,
    bool authenticated = true,
  }) async {
    calls.add((action: action, params: params));
    switch (action) {
      case 'farmfinder.config':
        return {
          'googleSheetId': '1T26pUoB3u77KnELhB536r8vhsthrhAf1X14igLfGZdA',
          'googleSheetTab': '탐색결과',
          'sheetUrl': 'https://docs.google.com/spreadsheets/d/1T26pUoB3u77KnELhB536r8vhsthrhAf1X14igLfGZdA',
          'geminiModel': geminiModel,
          'webhookConfigured': true,
          'canWrite': true,
          'envStatus': {
            'gemini': geminiConfigured,
            'naver': false,
            'serper': false,
            'gap': true,
            'juso': true,
            'sheets': true,
          },
        };
      case 'farmfinder.discover':
        return {
          'modeUsed': params?['mode'] ?? 'eco',
          'region': params?['region'] ?? '',
          'cropItem': params?['cropItem'] ?? '',
          'overviewSummary': '의성 봉양 사과 대표 조직 1건을 찾았습니다.',
          'leaders': [
            {
              'leaderType': '대표 작목반',
              'cropGroupName': '봉양사과작목반',
              'farmName': '청솔농원',
              'representative': '김철수',
              'cropItem': '사과',
              'subRegion': '경북 의성군 봉양면',
              'scaleOrBadge': 'GAP 인증',
              'summary': '대표 선도 출하 조직',
              'phone': '054-833-0000',
              'sourceTitle': '지역 기사',
              'sourceUrl': 'https://example.com/1',
              'sourceType': '뉴스',
            },
          ],
          'traceSteps': [
            {
              'stepNo': 1,
              'toolName': 'google_rss',
              'toolLabel': 'Google 뉴스 RSS',
              'querySummary': '경북 의성 사과',
              'findingsSummary': '3건 수집',
              'urls': ['https://example.com/1'],
            },
          ],
          'fromCache': false,
          'usageSummary': {'geminiCalls': 1, 'externalCalls': 1, 'localCsvHits': 0, 'cacheHits': 0, 'model': geminiModel},
        };
      case 'farmfinder.trace':
        return {
          'modeUsed': params?['mode'] ?? 'eco',
          'inputSummary': '봉양사과작목반 · 청솔농원',
          'summary': '행안부 검증 주소 1건을 확인했습니다.',
          'candidates': [
            {
              'cropGroupName': '봉양사과작목반',
              'farmName': '청솔농원',
              'representative': '김철수',
              'cropItem': '사과',
              'roadAddress': '경상북도 의성군 봉양면 도리원1길 31',
              'jibunAddress': '경상북도 의성군 봉양면 화전리 100',
              'postalCode': '37337',
              'phone': '054-833-0000',
              'verificationStatus': '확정',
              'confidenceScore': 90,
              'reasoningSummary': '행안부 주소 확인 일치',
              'sourceUrls': ['https://example.com/1'],
            },
          ],
          'verifiedAddresses': [
            {
              'roadAddress': '경상북도 의성군 봉양면 도리원1길 31',
              'jibunAddress': '경상북도 의성군 봉양면 화전리 100',
              'postalCode': '37337',
            },
          ],
          'traceSteps': [],
          'fromCache': false,
          'usageSummary': {'geminiCalls': 1, 'externalCalls': 2, 'localCsvHits': 0, 'cacheHits': 0, 'model': geminiModel},
        };
      case 'farmfinder.verifyAddress':
        return {
          'ok': true,
          'addresses': [
            {
              'roadAddress': '경상북도 의성군 봉양면 도리원1길 31-2',
              'jibunAddress': '경상북도 의성군 봉양면 화전리 100-2',
              'postalCode': '37338',
            },
          ],
        };
      case 'farmfinder.saveSheet':
        return {'ok': true, 'method': 'webhook', 'rowNumber': 15, 'sheetUrl': 'https://docs.google.com/spreadsheets/d/test'};
      case 'farmfinder.configure':
        if (params?['geminiModel'] != null) geminiModel = params!['geminiModel'] as String;
        return await call('farmfinder.config');
      case 'farmfinder.diagnose':
        return {
          'items': [
            {'key': 'gemini', 'label': 'Gemini API', 'ok': true, 'status': '정상', 'detail': '응답 확인'},
          ],
        };
      default:
        return {};
    }
  }
}

void main() {
  testWidgets('Stage 1 discovery transfers clue to Stage 2, edits downgrade 확정, manual verify restores, and sheet save works', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final client = _FakeClient()..token = 'a' * 64;
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FarmFinderPage(
          client: client,
          onAuthError: (_) async {},
          canWrite: true,
          canManage: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('농가 찾기'), findsOneWidget);
    expect(find.text('농가 찾기 (FarmFinder)'), findsNothing);
    expect(find.text('4회'), findsOneWidget);
    expect(find.text('6회'), findsOneWidget);
    expect(find.text('8회'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('ff-region')), '경북 의성');
    await tester.enterText(find.byKey(const Key('ff-crop')), '사과');
    await tester.tap(find.text('6회'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ff-discover-btn')));
    await tester.pumpAndSettle();

    final discCall = client.calls.lastWhere((c) => c.action == 'farmfinder.discover');
    expect(discCall.params?['searchCount'], 6);
    expect(find.textContaining('봉양사과작목반'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('ff-transfer-0')));
    await tester.tap(find.byKey(const Key('ff-transfer-0')));
    await tester.pumpAndSettle();

    // Prefilled Stage 2 form uses 4 searches (eco) by default
    expect(find.byKey(const Key('ff-trace-btn')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('ff-trace-btn')));
    await tester.tap(find.byKey(const Key('ff-trace-btn')));
    await tester.pumpAndSettle();

    final traceCall = client.calls.lastWhere((c) => c.action == 'farmfinder.trace');
    expect(traceCall.params?['cropGroupName'], '봉양사과작목반');
    expect(traceCall.params?['searchCount'], 4);
    expect(traceCall.params?['mode'], 'eco');
    expect(find.text('확정 · 90점'), findsOneWidget);

    // Editing road address manually downgrades 확정 -> 추정
    await tester.enterText(find.byKey(const Key('ff-cand-road-0')), '경상북도 의성군 봉양면 도리원1길 99');
    await tester.pumpAndSettle();
    expect(find.textContaining('추정 · 90점'), findsOneWidget);

    // Manual re-verification promotes back to 확정
    await tester.ensureVisible(find.byKey(const Key('ff-verify-addr-0')));
    await tester.tap(find.byKey(const Key('ff-verify-addr-0')));
    await tester.pumpAndSettle();
    expect(find.text('확정 · 95점'), findsOneWidget);

    // Save to Google Sheet
    await tester.ensureVisible(find.byKey(const Key('ff-save-trace-0')));
    await tester.tap(find.byKey(const Key('ff-save-trace-0')));
    await tester.pumpAndSettle();

    final saveCall = client.calls.lastWhere((c) => c.action == 'farmfinder.saveSheet');
    expect(saveCall.params?['roadAddress'], '경상북도 의성군 봉양면 도리원1길 31-2');
    expect(saveCall.params?['verificationStatus'], '확정');
    expect(find.text('저장됨'), findsOneWidget);
  });

  testWidgets('Viewer sees read-only notice and cannot trigger quota-consuming actions', (tester) async {
    final client = _FakeClient()..token = 'a' * 64;
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FarmFinderPage(
          client: client,
          onAuthError: (_) async {},
          canWrite: false,
          canManage: false,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('열람 전용 계정'), findsOneWidget);
    expect(find.byKey(const Key('farmfinder-open-settings')), findsNothing);
    await tester.tap(find.byKey(const Key('ff-discover-btn')));
    await tester.pumpAndSettle();
    expect(client.calls.where((c) => c.action == 'farmfinder.discover'), isEmpty);
  });

  testWidgets('Admin settings page saves configuration and runs manual diagnostics', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final client = _FakeClient()..token = 'a' * 64;
    addTearDown(client.close);

    await tester.pumpWidget(MaterialApp(
      home: FarmFinderSettingsPage(client: client, onAuthError: (_) async {}),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Gemini 연결됨'), findsOneWidget);
    expect(find.text('Groq 보조 미설정'), findsOneWidget);
    expect(find.text('Tavily 미설정'), findsOneWidget);
    expect(find.text('DuckDuckGo 연결됨'), findsOneWidget);
    expect(find.text('SearXNG 미설정'), findsOneWidget);

    final groqModelField = find.byKey(const Key('ff-setting-groq-model'));
    await tester.scrollUntilVisible(groqModelField, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(groqModelField, 'meta-llama/llama-4-scout-17b-16e-instruct');

    final discKwField = find.byKey(const Key('ff-setting-discover-keywords'));
    await tester.scrollUntilVisible(discKwField, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(discKwField, '선도농가 연구회');

    final groqField = find.widgetWithText(TextField, 'Groq API 키 (Gemini 한도 초과 시 보조 · 선택)');
    await tester.scrollUntilVisible(groqField, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(groqField, 'gsk_test_key_1234');

    final tavilyField = find.widgetWithText(TextField, 'Tavily 웹 검색 API 키 (우선 사용 · 선택)');
    await tester.scrollUntilVisible(tavilyField, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(tavilyField, 'tvly-test-key-1234');
    final searxField = find.widgetWithText(TextField, 'SearXNG 인스턴스 URL (선택 · 비워두면 공개 서버 사용)');
    await tester.scrollUntilVisible(searxField, 200, scrollable: find.byType(Scrollable).first);
    await tester.enterText(searxField, 'https://searx.example.org');
    await tester.scrollUntilVisible(find.byKey(const Key('ff-settings-save')), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byKey(const Key('ff-settings-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ff-settings-save')));
    await tester.pumpAndSettle();
    final cfgCall = client.calls.lastWhere((c) => c.action == 'farmfinder.configure');
    expect(cfgCall.params?['groqModel'], 'meta-llama/llama-4-scout-17b-16e-instruct');
    expect(cfgCall.params?['groqApiKey'], 'gsk_test_key_1234');
    expect(cfgCall.params?['discoverKeywords'], '선도농가 연구회');
    expect(cfgCall.params?['tavilyApiKey'], 'tvly-test-key-1234');
    expect(cfgCall.params?['searxngUrl'], 'https://searx.example.org');

    await tester.scrollUntilVisible(find.byKey(const Key('ff-settings-diagnose')), 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.byKey(const Key('ff-settings-diagnose')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ff-settings-diagnose')));
    await tester.pumpAndSettle();
    final diagCall = client.calls.lastWhere((c) => c.action == 'farmfinder.diagnose');
    expect((diagCall.params?['keys'] as List), containsAll(['groq', 'tavily', 'duckduckgo', 'searxng']));
    await tester.scrollUntilVisible(find.text('Gemini API · 정상'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Gemini API · 정상'), findsOneWidget);
  });
}
