import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../ui/hangyeol_theme.dart';
import 'client.dart';
import 'farm_finder_settings.dart';

class FarmFinderPage extends StatefulWidget {
  const FarmFinderPage({
    super.key,
    required this.client,
    required this.onAuthError,
    required this.canWrite,
    required this.canManage,
  });

  final AppsScriptPlatformClient client;
  final Future<void> Function(Object) onAuthError;
  final bool canWrite;
  final bool canManage;

  @override
  State<FarmFinderPage> createState() => _FarmFinderPageState();
}

class _TraceCandidateDraft {
  _TraceCandidateDraft(Map<String, dynamic> raw)
      : cropGroupName = (raw['cropGroupName'] as String?) ?? '',
        farmName = (raw['farmName'] as String?) ?? '',
        representative = (raw['representative'] as String?) ?? '',
        cropItem = (raw['cropItem'] as String?) ?? '',
        roadCtrl = TextEditingController(text: (raw['roadAddress'] as String?) ?? ''),
        jibunCtrl = TextEditingController(text: (raw['jibunAddress'] as String?) ?? ''),
        postalCtrl = TextEditingController(text: (raw['postalCode'] as String?) ?? ''),
        phoneCtrl = TextEditingController(text: (raw['phone'] as String?) ?? ''),
        memoCtrl = TextEditingController(),
        status = (raw['verificationStatus'] as String?) ?? '미확인',
        confidenceScore = (raw['confidenceScore'] as num?)?.toInt() ?? 0,
        reasoningSummary = (raw['reasoningSummary'] as String?) ?? '',
        sourceUrls = List<String>.from((raw['sourceUrls'] as List? ?? []).map((e) => e.toString()));

  final String cropGroupName;
  final String farmName;
  final String representative;
  final String cropItem;
  final TextEditingController roadCtrl;
  final TextEditingController jibunCtrl;
  final TextEditingController postalCtrl;
  final TextEditingController phoneCtrl;
  final TextEditingController memoCtrl;
  String status;
  int confidenceScore;
  String reasoningSummary;
  final List<String> sourceUrls;
  bool saving = false;
  bool verifying = false;
  bool saved = false;

  void dispose() {
    roadCtrl.dispose();
    jibunCtrl.dispose();
    postalCtrl.dispose();
    phoneCtrl.dispose();
    memoCtrl.dispose();
  }
}

class _FarmFinderPageState extends State<FarmFinderPage> {
  // Stage 1 controls
  final _regionCtrl = TextEditingController();
  final _cropCtrl = TextEditingController();
  final _hintCtrl = TextEditingController();
  String _discMode = 'eco';
  bool _discForceRefresh = false;
  bool _discBusy = false;
  Map<String, dynamic>? _discResult;
  String _leaderFilter = '전체';
  final Map<int, TextEditingController> _leaderMemoCtrls = {};
  final Set<int> _savingLeaders = {};
  final Set<int> _savedLeaders = {};

  // Stage 2 controls
  final _traceGroupCtrl = TextEditingController();
  final _traceFarmCtrl = TextEditingController();
  final _traceRepCtrl = TextEditingController();
  final _traceRegionCtrl = TextEditingController();
  final _traceCropCtrl = TextEditingController();
  final _traceCluesCtrl = TextEditingController();
  final _traceUrlCtrl = TextEditingController();
  String _traceMode = 'eco';
  bool _traceForceRefresh = false;
  bool _traceBusy = false;
  Map<String, dynamic>? _traceResult;
  final List<_TraceCandidateDraft> _traceDrafts = [];

  int _stage = 0; // 0: Stage 1 Discovery, 1: Stage 2 Trace
  Map<String, dynamic>? _config;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  @override
  void dispose() {
    _regionCtrl.dispose();
    _cropCtrl.dispose();
    _hintCtrl.dispose();
    _traceGroupCtrl.dispose();
    _traceFarmCtrl.dispose();
    _traceRepCtrl.dispose();
    _traceRegionCtrl.dispose();
    _traceCropCtrl.dispose();
    _traceCluesCtrl.dispose();
    _traceUrlCtrl.dispose();
    for (final c in _leaderMemoCtrls.values) {
      c.dispose();
    }
    for (final d in _traceDrafts) {
      d.dispose();
    }
    super.dispose();
  }

  void _clearLeaderMemos() {
    for (final c in _leaderMemoCtrls.values) {
      c.dispose();
    }
    _leaderMemoCtrls.clear();
    _savingLeaders.clear();
    _savedLeaders.clear();
  }

  void _clearTraceDrafts() {
    for (final d in _traceDrafts) {
      d.dispose();
    }
    _traceDrafts.clear();
  }

  Future<void> _fail(Object error) async {
    if (error is PlatformAuthFailure &&
        const {'AUTH_REQUIRED', 'SESSION_EXPIRED', 'ACCESS_DENIED', 'IDENTITY_CHANGED'}.contains(error.code)) {
      await widget.onAuthError(error);
    }
    if (mounted) {
      setState(() => _error = error is PlatformAuthFailure ? error.message : '요청을 처리하지 못했습니다.');
    }
  }

  Future<void> _loadConfig() async {
    try {
      final cfg = await widget.client.call('farmfinder.config');
      if (mounted) setState(() => _config = cfg);
    } catch (e) {
      await _fail(e);
    }
  }

  Future<void> _runDiscover() async {
    if (!widget.canWrite || _discBusy) return;
    final region = _regionCtrl.text.trim();
    final crop = _cropCtrl.text.trim();
    if (region.isEmpty || crop.isEmpty) {
      setState(() => _error = '지역과 품목을 모두 입력해 주세요.');
      return;
    }
    setState(() {
      _discBusy = true;
      _error = '';
    });
    try {
      final res = await widget.client.call('farmfinder.discover', params: {
        'region': region,
        'cropItem': crop,
        'focusHint': _hintCtrl.text.trim(),
        'mode': _discMode,
        'forceRefresh': _discForceRefresh,
      });
      if (!mounted) return;
      _clearLeaderMemos();
      setState(() {
        _discResult = res;
        _leaderFilter = '전체';
      });
    } catch (e) {
      await _fail(e);
    } finally {
      if (mounted) setState(() => _discBusy = false);
    }
  }

  Future<void> _runTrace() async {
    if (!widget.canWrite || _traceBusy) return;
    final grp = _traceGroupCtrl.text.trim();
    final farm = _traceFarmCtrl.text.trim();
    final rep = _traceRepCtrl.text.trim();
    if (grp.isEmpty && farm.isEmpty && rep.isEmpty) {
      setState(() => _error = '작목반명, 농가명, 대표자 중 하나 이상 입력해 주세요.');
      return;
    }
    setState(() {
      _traceBusy = true;
      _error = '';
    });
    try {
      final res = await widget.client.call('farmfinder.trace', params: {
        'cropGroupName': grp,
        'farmName': farm,
        'representative': rep,
        'region': _traceRegionCtrl.text.trim(),
        'cropItem': _traceCropCtrl.text.trim(),
        'extraClues': _traceCluesCtrl.text.trim(),
        'sourceUrl': _traceUrlCtrl.text.trim(),
        'mode': _traceMode,
        'forceRefresh': _traceForceRefresh,
      });
      if (!mounted) return;
      _clearTraceDrafts();
      final list = res['candidates'] as List? ?? [];
      for (final raw in list) {
        _traceDrafts.add(_TraceCandidateDraft(Map<String, dynamic>.from(raw as Map)));
      }
      setState(() => _traceResult = res);
    } catch (e) {
      await _fail(e);
    } finally {
      if (mounted) setState(() => _traceBusy = false);
    }
  }

  Future<void> _verifyDraftAddress(_TraceCandidateDraft draft) async {
    if (!widget.canWrite || draft.verifying) return;
    final keyword = draft.roadCtrl.text.trim().isNotEmpty ? draft.roadCtrl.text.trim() : draft.jibunCtrl.text.trim();
    if (keyword.isEmpty) {
      setState(() => _error = '검증할 도로명 또는 지번 주소를 입력해 주세요.');
      return;
    }
    setState(() {
      draft.verifying = true;
      _error = '';
    });
    try {
      final res = await widget.client.call('farmfinder.verifyAddress', params: {'keyword': keyword});
      if (!mounted) return;
      final addresses = List<Map<String, dynamic>>.from(
        (res['addresses'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
      );
      if (res['ok'] == true && addresses.isNotEmpty) {
        final top = addresses.first;
        setState(() {
          draft.roadCtrl.text = (top['roadAddress'] as String?) ?? draft.roadCtrl.text;
          draft.jibunCtrl.text = (top['jibunAddress'] as String?) ?? draft.jibunCtrl.text;
          draft.postalCtrl.text = (top['postalCode'] as String?) ?? draft.postalCtrl.text;
          draft.status = '확정';
          draft.confidenceScore = 95;
          draft.reasoningSummary = '행안부 도로명주소 API 수동 검증 일치';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('도로명 주소 확인 완료: ${top['roadAddress']}')),
        );
      } else {
        setState(() {
          _error = (res['error'] as String?) ?? '일치하는 도로명주소를 찾지 못했습니다.';
        });
      }
    } catch (e) {
      await _fail(e);
    } finally {
      if (mounted) setState(() => draft.verifying = false);
    }
  }

  Future<void> _saveToSheet({
    required Map<String, dynamic> payload,
    required VoidCallback onStart,
    required VoidCallback onDone,
    required VoidCallback onSuccess,
  }) async {
    if (!widget.canWrite) return;
    onStart();
    setState(() => _error = '');
    try {
      final res = await widget.client.call('farmfinder.saveSheet', params: payload);
      if (!mounted) return;
      if (res['ok'] == true) {
        onSuccess();
        final rowNo = res['rowNumber'];
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(rowNo != null ? '구글 시트 $rowNo행에 저장했습니다.' : '구글 시트에 저장했습니다.')),
        );
      } else {
        setState(() => _error = (res['error'] as String?) ?? '시트 저장에 실패했습니다.');
      }
    } catch (e) {
      await _fail(e);
    } finally {
      if (mounted) onDone();
    }
  }

  void _transferToTrace(Map<String, dynamic> leader) {
    setState(() {
      _traceGroupCtrl.text = (leader['cropGroupName'] as String?) ?? '';
      _traceFarmCtrl.text = (leader['farmName'] as String?) ?? '';
      _traceRepCtrl.text = (leader['representative'] as String?) ?? '';
      _traceRegionCtrl.text = (leader['subRegion'] as String?) ?? _regionCtrl.text.trim();
      _traceCropCtrl.text = (leader['cropItem'] as String?) ?? _cropCtrl.text.trim();
      _traceCluesCtrl.text = [leader['summary'], leader['phone']]
          .where((v) => v != null && v.toString().trim().isNotEmpty)
          .join(' / ');
      _traceUrlCtrl.text = (leader['sourceUrl'] as String?) ?? '';
      _traceMode = 'eco'; // 1->2단계 전달 시 절약 모드 기본 적용
      _stage = 1;
      _error = '';
    });
  }

  Future<void> _openExternalUrl(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _badge(String text, {Color bg = kHangyeolTint, Color fg = kHangyeolPrimary}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _buildTraceStepsSection(List<dynamic> steps) {
    if (steps.isEmpty) return const SizedBox.shrink();
    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text('탐색 · 검증 과정 (${steps.length}단계)', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        children: [
          for (final raw in steps)
            Builder(builder: (context) {
              final s = Map<String, dynamic>.from(raw as Map);
              return ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 12,
                  backgroundColor: kHangyeolTint,
                  child: Text('${s['stepNo'] ?? ''}', style: const TextStyle(fontSize: 11, color: kHangyeolPrimary, fontWeight: FontWeight.bold)),
                ),
                title: Text('${s['toolLabel'] ?? s['toolName'] ?? ''} · ${s['querySummary'] ?? ''}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                subtitle: Text('${s['findingsSummary'] ?? ''}', style: const TextStyle(fontSize: 11)),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStage1() {
    final res = _discResult;
    final leaders = List<Map<String, dynamic>>.from(
      (res?['leaders'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
    );
    final types = <String>{'전체'};
    for (final l in leaders) {
      final t = (l['leaderType'] as String? ?? '').trim();
      if (t.isNotEmpty) types.add(t);
    }
    final filtered = leaders.asMap().entries.where((e) {
      if (_leaderFilter == '전체') return true;
      return (e.value['leaderType'] as String? ?? '').trim() == _leaderFilter;
    }).toList();
    final usage = Map<String, dynamic>.from(res?['usageSummary'] as Map? ?? {});

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('ff-region'),
                        controller: _regionCtrl,
                        decoration: const InputDecoration(labelText: '지역 (예: 경북 의성)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('ff-crop'),
                        controller: _cropCtrl,
                        decoration: const InputDecoration(labelText: '품목 (예: 사과)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('ff-hint'),
                  controller: _hintCtrl,
                  decoration: const InputDecoration(labelText: '보조 키워드 (선택, 예: 봉양면 · 명인)'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    hangyeolChoicePill(
                      label: '절약(eco)',
                      selected: _discMode == 'eco',
                      onSelected: (_) => setState(() => _discMode = 'eco'),
                    ),
                    hangyeolChoicePill(
                      label: '심층(deep)',
                      selected: _discMode == 'deep',
                      onSelected: (_) => setState(() => _discMode = 'deep'),
                    ),
                    FilterChip(
                      label: const Text('새로 조회'),
                      selected: _discForceRefresh,
                      onSelected: (v) => setState(() => _discForceRefresh = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('ff-discover-btn'),
                  onPressed: !widget.canWrite || _discBusy ? null : _runDiscover,
                  icon: const Icon(Icons.search),
                  label: Text(_discBusy ? '주산지 발굴 중…' : '대표 조직 발굴'),
                ),
              ],
            ),
          ),
        ),
        if (res != null) ...[
          const SizedBox(height: 8),
          if ((res['notice'] as String? ?? '').isNotEmpty)
            Card(
              color: const Color(0xfffff8e1),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text('${res['notice']}', style: const TextStyle(fontSize: 12, color: Color(0xff7a4f01))),
              ),
            ),
          Card(
            color: kHangyeolTint,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _badge(res['fromCache'] == true ? '캐시 재사용(0토큰)' : '신규 탐색'),
                      _badge('Gemini ${usage['geminiCalls'] ?? 0}회 · 외부 ${usage['externalCalls'] ?? 0}회', bg: Colors.white, fg: kHangyeolInk),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('${res['overviewSummary'] ?? ''}', style: const TextStyle(fontSize: 13, color: kHangyeolInk)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final t in types)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: hangyeolChoicePill(
                      label: t,
                      selected: _leaderFilter == t,
                      onSelected: (_) => setState(() => _leaderFilter = t),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          if (filtered.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('조건에 맞는 대표 조직·농가가 없습니다.', textAlign: TextAlign.center),
              ),
            ),
          for (final entry in filtered)
            Builder(builder: (context) {
              final idx = entry.key;
              final l = entry.value;
              final memoCtrl = _leaderMemoCtrls.putIfAbsent(idx, () => TextEditingController());
              final sourceUrl = (l['sourceUrl'] as String?) ?? '';
              final title = [l['cropGroupName'], l['farmName']].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · ');
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _badge('${l['leaderType'] ?? '조직'}'),
                          const SizedBox(width: 6),
                          if ((l['scaleOrBadge'] as String? ?? '').isNotEmpty)
                            _badge('${l['scaleOrBadge']}', bg: Colors.white, fg: kHangyeolMuted),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(title.isEmpty ? '${l['sourceTitle'] ?? '검색 결과'}' : title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: kHangyeolInk)),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if ((l['representative'] as String? ?? '').isNotEmpty) '대표: ${l['representative']}',
                          if ((l['cropItem'] as String? ?? '').isNotEmpty) '품목: ${l['cropItem']}',
                          if ((l['subRegion'] as String? ?? '').isNotEmpty) '권역: ${l['subRegion']}',
                          if ((l['phone'] as String? ?? '').isNotEmpty) '전화: ${l['phone']}',
                        ].join('  |  '),
                        style: const TextStyle(fontSize: 12, color: kHangyeolMuted),
                      ),
                      if ((l['summary'] as String? ?? '').isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('${l['summary']}', style: const TextStyle(fontSize: 13)),
                      ],
                      const SizedBox(height: 8),
                      TextField(
                        controller: memoCtrl,
                        decoration: const InputDecoration(labelText: '시트 저장용 메모 (선택)'),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            key: Key('ff-transfer-$idx'),
                            onPressed: () => _transferToTrace(l),
                            icon: const Icon(Icons.pin_drop_outlined, size: 16),
                            label: const Text('2단계 주소 추적'),
                          ),
                          FilledButton.tonalIcon(
                            key: Key('ff-save-leader-$idx'),
                            onPressed: !widget.canWrite || _savingLeaders.contains(idx)
                                ? null
                                : () => _saveToSheet(
                                      payload: {
                                        'inputSummary': '${res['region']} · ${res['cropItem']}',
                                        'cropGroupName': (l['cropGroupName'] as String?) ?? '',
                                        'farmName': (l['farmName'] as String?) ?? '',
                                        'representative': (l['representative'] as String?) ?? '',
                                        'cropItem': (l['cropItem'] as String?) ?? '',
                                        'roadAddress': (l['subRegion'] as String?) ?? '',
                                        'phone': (l['phone'] as String?) ?? '',
                                        'verificationStatus': '1단계 요약',
                                        'reasoningSummary': (l['summary'] as String?) ?? '',
                                        'sourceUrls': sourceUrl,
                                        'memo': memoCtrl.text.trim(),
                                      },
                                      onStart: () => setState(() => _savingLeaders.add(idx)),
                                      onDone: () => setState(() => _savingLeaders.remove(idx)),
                                      onSuccess: () => setState(() => _savedLeaders.add(idx)),
                                    ),
                            icon: Icon(_savedLeaders.contains(idx) ? Icons.check : Icons.table_chart_outlined, size: 16),
                            label: Text(_savedLeaders.contains(idx) ? '저장됨' : '시트 저장'),
                          ),
                          if (sourceUrl.isNotEmpty)
                            TextButton.icon(
                              onPressed: () => _openExternalUrl(sourceUrl),
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: const Text('출처'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          _buildTraceStepsSection(res['traceSteps'] as List? ?? []),
        ],
      ],
    );
  }

  Widget _buildStage2() {
    final res = _traceResult;
    final usage = Map<String, dynamic>.from(res?['usageSummary'] as Map? ?? {});
    final verified = List<Map<String, dynamic>>.from(
      (res?['verifiedAddresses'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const Key('ff-trace-group'),
                  controller: _traceGroupCtrl,
                  decoration: const InputDecoration(labelText: '작목반 / 단체명'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('ff-trace-farm'),
                        controller: _traceFarmCtrl,
                        decoration: const InputDecoration(labelText: '농가명'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('ff-trace-rep'),
                        controller: _traceRepCtrl,
                        decoration: const InputDecoration(labelText: '대표자'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('ff-trace-region'),
                        controller: _traceRegionCtrl,
                        decoration: const InputDecoration(labelText: '지역 (예: 경북 의성)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('ff-trace-crop'),
                        controller: _traceCropCtrl,
                        decoration: const InputDecoration(labelText: '품목'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('ff-trace-clues'),
                  controller: _traceCluesCtrl,
                  decoration: const InputDecoration(labelText: '추가 단서 (선택)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('ff-trace-url'),
                  controller: _traceUrlCtrl,
                  decoration: const InputDecoration(labelText: '참고 URL (선택)'),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    hangyeolChoicePill(
                      label: '절약(eco)',
                      selected: _traceMode == 'eco',
                      onSelected: (_) => setState(() => _traceMode = 'eco'),
                    ),
                    hangyeolChoicePill(
                      label: '심층(deep)',
                      selected: _traceMode == 'deep',
                      onSelected: (_) => setState(() => _traceMode = 'deep'),
                    ),
                    FilterChip(
                      label: const Text('새로 추적'),
                      selected: _traceForceRefresh,
                      onSelected: (v) => setState(() => _traceForceRefresh = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  key: const Key('ff-trace-btn'),
                  onPressed: !widget.canWrite || _traceBusy ? null : _runTrace,
                  icon: const Icon(Icons.location_searching),
                  label: Text(_traceBusy ? '세부 주소 추적 중…' : '주소·연락처 추적'),
                ),
              ],
            ),
          ),
        ),
        if (res != null) ...[
          const SizedBox(height: 8),
          if ((res['notice'] as String? ?? '').isNotEmpty)
            Card(
              color: const Color(0xfffff8e1),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text('${res['notice']}', style: const TextStyle(fontSize: 12, color: Color(0xff7a4f01))),
              ),
            ),
          Card(
            color: kHangyeolTint,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _badge(res['fromCache'] == true ? '캐시 재사용(0토큰)' : '신규 추적'),
                      _badge('Gemini ${usage['geminiCalls'] ?? 0}회 · 외부 ${usage['externalCalls'] ?? 0}회', bg: Colors.white, fg: kHangyeolInk),
                      if (verified.isNotEmpty) _badge('행안부 확인 ${verified.length}건'),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('${res['summary'] ?? ''}', style: const TextStyle(fontSize: 13, color: kHangyeolInk)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < _traceDrafts.length; i++)
            Builder(builder: (context) {
              final d = _traceDrafts[i];
              final statusColor = d.status == '확정'
                  ? kHangyeolPrimary
                  : d.status == '추정'
                      ? const Color(0xff8a5a00)
                      : kHangyeolMuted;
              final statusBg = d.status == '확정'
                  ? kHangyeolTint
                  : d.status == '추정'
                      ? const Color(0xfffff3cd)
                      : kHangyeolSurface;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _badge('${d.status} · ${d.confidenceScore}점', bg: statusBg, fg: statusColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              [d.cropGroupName, d.farmName, d.representative].where((v) => v.isNotEmpty).join(' · '),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        key: Key('ff-cand-road-$i'),
                        controller: d.roadCtrl,
                        onChanged: (_) {
                          if (d.status == '확정') setState(() => d.status = '추정');
                        },
                        decoration: const InputDecoration(labelText: '도로명 주소 (직접 수정 시 재검증 권장)'),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        key: Key('ff-cand-jibun-$i'),
                        controller: d.jibunCtrl,
                        onChanged: (_) {
                          if (d.status == '확정') setState(() => d.status = '추정');
                        },
                        decoration: const InputDecoration(labelText: '지번 주소'),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: d.postalCtrl,
                              decoration: const InputDecoration(labelText: '우편번호'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: d.phoneCtrl,
                              decoration: const InputDecoration(labelText: '전화번호'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: d.memoCtrl,
                        decoration: const InputDecoration(labelText: '메모'),
                      ),
                      if (d.reasoningSummary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('근거: ${d.reasoningSummary}', style: const TextStyle(fontSize: 12, color: kHangyeolMuted)),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            key: Key('ff-verify-addr-$i'),
                            onPressed: !widget.canWrite || d.verifying ? null : () => _verifyDraftAddress(d),
                            icon: const Icon(Icons.verified_outlined, size: 16),
                            label: Text(d.verifying ? '검증 중…' : '도로명 재검증'),
                          ),
                          FilledButton.tonalIcon(
                            key: Key('ff-save-trace-$i'),
                            onPressed: !widget.canWrite || d.saving
                                ? null
                                : () => _saveToSheet(
                                      payload: {
                                        'inputSummary': '${res['inputSummary'] ?? ''}',
                                        'cropGroupName': d.cropGroupName,
                                        'farmName': d.farmName,
                                        'representative': d.representative,
                                        'cropItem': d.cropItem,
                                        'roadAddress': d.roadCtrl.text.trim(),
                                        'jibunAddress': d.jibunCtrl.text.trim(),
                                        'postalCode': d.postalCtrl.text.trim(),
                                        'phone': d.phoneCtrl.text.trim(),
                                        'verificationStatus': d.status,
                                        'reasoningSummary': d.reasoningSummary,
                                        'sourceUrls': d.sourceUrls.join('\n'),
                                        'memo': d.memoCtrl.text.trim(),
                                      },
                                      onStart: () => setState(() => d.saving = true),
                                      onDone: () => setState(() => d.saving = false),
                                      onSuccess: () => setState(() => d.saved = true),
                                    ),
                            icon: Icon(d.saved ? Icons.check : Icons.table_chart_outlined, size: 16),
                            label: Text(d.saved ? '저장됨' : '시트 저장'),
                          ),
                          for (final u in d.sourceUrls.take(2))
                            TextButton.icon(
                              onPressed: () => _openExternalUrl(u),
                              icon: const Icon(Icons.open_in_new, size: 15),
                              label: const Text('출처'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          _buildTraceStepsSection(res['traceSteps'] as List? ?? []),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final envStatus = Map<String, dynamic>.from(_config?['envStatus'] as Map? ?? {});
    return ColoredBox(
      color: kHangyeolCanvas,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 48),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('농가 찾기 (FarmFinder)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kHangyeolInk)),
                  ),
                  if (widget.canManage)
                    IconButton(
                      key: const Key('farmfinder-open-settings'),
                      tooltip: 'API·시트 설정',
                      onPressed: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => FarmFinderSettingsPage(client: widget.client, onAuthError: widget.onAuthError),
                          ),
                        );
                        _loadConfig();
                      },
                      icon: const Icon(Icons.tune),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  hangyeolChoicePill(
                    key: const Key('farmfinder-stage-discover'),
                    label: '1단계 · 주산지 발굴',
                    selected: _stage == 0,
                    onSelected: (_) => setState(() => _stage = 0),
                  ),
                  hangyeolChoicePill(
                    key: const Key('farmfinder-stage-trace'),
                    label: '2단계 · 주소·연락처 추적',
                    selected: _stage == 1,
                    onSelected: (_) => setState(() => _stage = 1),
                  ),
                ],
              ),
              if (!widget.canWrite) ...[
                const SizedBox(height: 8),
                Card(
                  color: kHangyeolSurface,
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                      '열람 전용 계정(조회자)은 외부 API를 사용하는 농가 발굴·주소 추적·시트 저장을 실행할 수 없습니다.',
                      style: TextStyle(fontSize: 12, color: kHangyeolMuted),
                    ),
                  ),
                ),
              ],
              if (_config != null && envStatus['gemini'] != true) ...[
                const SizedBox(height: 8),
                Card(
                  color: const Color(0xfffff8e1),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                      'Gemini API 키가 아직 설정되지 않아 검색 원문/GAP 수집 정보 위주로 동작합니다. 설정 탭에서 키를 등록해 주세요.',
                      style: TextStyle(fontSize: 12, color: Color(0xff7a4f01)),
                    ),
                  ),
                ),
              ],
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 13)),
              ],
              if (_discBusy || _traceBusy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 8),
              _stage == 0 ? _buildStage1() : _buildStage2(),
            ],
          ),
        ),
      ),
    );
  }
}
