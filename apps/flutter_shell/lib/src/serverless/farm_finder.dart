import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../ui/hangyeol_theme.dart';
import 'client.dart';
import 'farm_finder_settings.dart';

class _LiveSearchStep {
  _LiveSearchStep({required this.title, required this.detail});
  final String title;
  final String detail;
  int durationMs = 0;
  bool expanded = false;
}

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

class _FarmFinderPageState extends State<FarmFinderPage> with WidgetsBindingObserver {
  // Stage 1 controls
  final _regionCtrl = TextEditingController();
  final _cropCtrl = TextEditingController();
  final _hintCtrl = TextEditingController();
  int _discSearchCount = 4;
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
  int _traceSearchCount = 4;
  bool _traceForceRefresh = false;
  bool _traceBusy = false;
  Map<String, dynamic>? _traceResult;
  final List<_TraceCandidateDraft> _traceDrafts = [];

  int _stage = 0; // 0: Stage 1 Discovery, 1: Stage 2 Trace
  Map<String, dynamic>? _config;
  String _error = '';

  Timer? _discTimer;
  Timer? _discPollTimer;
  bool _discPolling = false;
  bool _discUseServerProgress = false;
  int _discRequestId = 0;
  DateTime? _discStartedAt;
  List<_LiveSearchStep> _discLiveSteps = [];
  int _discActiveStep = 0;
  int _discElapsedMs = 0;
  int _discStepStartMs = 0;

  Timer? _traceTimer;
  Timer? _tracePollTimer;
  bool _tracePolling = false;
  bool _traceUseServerProgress = false;
  int _traceRequestId = 0;
  DateTime? _traceStartedAt;
  List<_LiveSearchStep> _traceLiveSteps = [];
  int _traceActiveStep = 0;
  int _traceElapsedMs = 0;
  int _traceStepStartMs = 0;

  bool _pausedWhileBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadConfig();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      if (_discBusy || _traceBusy) _pausedWhileBusy = true;
    } else if (state == AppLifecycleState.resumed) {
      if (_discBusy) _syncDiscElapsed();
      if (_traceBusy) _syncTraceElapsed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _discTimer?.cancel();
    _discPollTimer?.cancel();
    _traceTimer?.cancel();
    _tracePollTimer?.cancel();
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

  String _formatDuration(int ms) {
    if (ms < 1000) {
      final tenths = (ms / 100).floor().clamp(1, 9);
      return '0.$tenths초';
    }
    return '${ms ~/ 1000}초';
  }

  static const _discThresholds = [0, 700, 2800, 4800];
  static const _traceThresholds = [0, 800, 2400, 4200, 6500];

  List<_LiveSearchStep> _buildServerSteps(
    Map<String, dynamic> prog,
    int totalElapsedMs, {
    List<_LiveSearchStep> previous = const [],
  }) {
    final rawSteps = prog['steps'] as List? ?? const [];
    final out = <_LiveSearchStep>[];
    var usedMs = 0;
    for (final raw in rawSteps) {
      if (raw is! Map) continue;
      final title = '${raw['toolLabel'] ?? raw['toolName'] ?? ''}'.trim();
      final q = '${raw['querySummary'] ?? ''}'.trim();
      final f = '${raw['findingsSummary'] ?? ''}'.trim();
      final dMs = raw['durationMs'] is num ? (raw['durationMs'] as num).toInt() : 0;
      usedMs += dMs;
      final detail = [
        if (q.isNotEmpty) '질의: $q',
        if (f.isNotEmpty) '결과: $f',
      ].join('\n');
      final resolvedTitle = title.isEmpty ? '단계 ${out.length + 1}' : title;
      final st = _LiveSearchStep(title: resolvedTitle, detail: detail);
      st.durationMs = dMs;
      final idx = out.length;
      st.expanded = (idx < previous.length && previous[idx].title == resolvedTitle)
          ? previous[idx].expanded
          : false;
      out.add(st);
    }
    final activeLabel = '${prog['activeLabel'] ?? ''}'.trim();
    final activeDetail = '${prog['activeDetail'] ?? ''}'.trim();
    if (activeLabel.isNotEmpty) {
      final active = _LiveSearchStep(title: activeLabel, detail: activeDetail.isEmpty ? '진행 중…' : activeDetail);
      active.durationMs = (totalElapsedMs - usedMs).clamp(0, 600000);
      final idx = out.length;
      active.expanded = (idx < previous.length && previous[idx].title == activeLabel)
          ? previous[idx].expanded
          : true;
      out.add(active);
    }
    return out;
  }

  Future<void> _pollServerProgress({
    required String jobId,
    required bool isDiscover,
    required int reqId,
  }) async {
    if (!mounted) return;
    if (isDiscover) {
      if (!_discBusy || reqId != _discRequestId || _discPolling) return;
      _discPolling = true;
    } else {
      if (!_traceBusy || reqId != _traceRequestId || _tracePolling) return;
      _tracePolling = true;
    }
    try {
      final prog = await widget.client.call('farmfinder.progress', params: {'jobId': jobId});
      if (!mounted) return;
      if (isDiscover && (!_discBusy || reqId != _discRequestId)) return;
      if (!isDiscover && (!_traceBusy || reqId != _traceRequestId)) return;
      final status = '${prog['status'] ?? ''}';
      if (status != 'running' && status != 'done') return;
      final elapsed = isDiscover ? _discElapsedMs : _traceElapsedMs;
      final prevSteps = isDiscover ? _discLiveSteps : _traceLiveSteps;
      final steps = _buildServerSteps(prog, elapsed, previous: prevSteps);
      if (steps.isEmpty) return;
      setState(() {
        if (isDiscover) {
          _discUseServerProgress = true;
          _discLiveSteps = steps;
          _discActiveStep = steps.length - 1;
        } else {
          _traceUseServerProgress = true;
          _traceLiveSteps = steps;
          _traceActiveStep = steps.length - 1;
        }
      });
    } catch (_) {
      // 폴링 실패 시 기존 추정 타이머 표시를 유지
    } finally {
      if (isDiscover) {
        _discPolling = false;
      } else {
        _tracePolling = false;
      }
    }
  }

  void _syncDiscElapsed() {
    if (!mounted || !_discBusy || _discStartedAt == null || _discLiveSteps.isEmpty) return;
    final prevTotal = _formatDuration(_discElapsedMs);
    final prevStep = _formatDuration(_discLiveSteps[_discActiveStep].durationMs);
    final prevActive = _discActiveStep;
    _discElapsedMs = DateTime.now().difference(_discStartedAt!).inMilliseconds.clamp(0, 600000);
    if (_discUseServerProgress) {
      var doneMs = 0;
      for (var i = 0; i < _discActiveStep; i++) {
        doneMs += _discLiveSteps[i].durationMs;
      }
      _discLiveSteps[_discActiveStep].durationMs = (_discElapsedMs - doneMs).clamp(0, 600000);
      if (_formatDuration(_discElapsedMs) != prevTotal ||
          _formatDuration(_discLiveSteps[_discActiveStep].durationMs) != prevStep) {
        setState(() {});
      }
      return;
    }
    var nextActive = _discActiveStep;
    while (nextActive + 1 < _discThresholds.length && _discElapsedMs >= _discThresholds[nextActive + 1]) {
      _discLiveSteps[nextActive].durationMs = (_discThresholds[nextActive + 1] - _discStepStartMs).clamp(0, 600000);
      _discLiveSteps[nextActive].expanded = false;
      nextActive++;
      _discStepStartMs = _discThresholds[nextActive];
      _discLiveSteps[nextActive].expanded = true;
    }
    _discActiveStep = nextActive;
    _discLiveSteps[_discActiveStep].durationMs = (_discElapsedMs - _discStepStartMs).clamp(0, 600000);
    if (nextActive != prevActive ||
        _formatDuration(_discElapsedMs) != prevTotal ||
        _formatDuration(_discLiveSteps[_discActiveStep].durationMs) != prevStep) {
      setState(() {});
    }
  }

  void _startDiscProgress(String region, String crop, String jobId, int reqId) {
    _discTimer?.cancel();
    _discPollTimer?.cancel();
    _discPolling = false;
    _discUseServerProgress = false;
    final steps = [
      _LiveSearchStep(title: '검색 조건 · 키워드 준비', detail: '$region · $crop · 최대 $_discSearchCount회 검색'),
      _LiveSearchStep(title: '웹 · 뉴스 검색', detail: 'Google 뉴스 RSS · Tavily · 네이버 등 최대 $_discSearchCount회 탐색 중'),
      _LiveSearchStep(title: 'GAP 공식 인증 대조', detail: '국립농산물품질관리원 GAP 인증 조직·품목 조회 중'),
      _LiveSearchStep(title: 'AI 분석 · 대표 조직 정리', detail: '수집된 근거를 중복 없이 대표 조직·농가로 정리 중'),
    ];
    steps[0].expanded = true;
    _discLiveSteps = steps;
    _discActiveStep = 0;
    _discElapsedMs = 0;
    _discStepStartMs = 0;
    _discStartedAt = DateTime.now();
    _discTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _syncDiscElapsed());
    _discPollTimer = Timer.periodic(
      const Duration(milliseconds: 1200),
      (_) => _pollServerProgress(jobId: jobId, isDiscover: true, reqId: reqId),
    );
  }

  void _stopDiscProgress() {
    _discTimer?.cancel();
    _discTimer = null;
    _discPollTimer?.cancel();
    _discPollTimer = null;
    _discPolling = false;
    _discStartedAt = null;
  }

  void _syncTraceElapsed() {
    if (!mounted || !_traceBusy || _traceStartedAt == null || _traceLiveSteps.isEmpty) return;
    final prevTotal = _formatDuration(_traceElapsedMs);
    final prevStep = _formatDuration(_traceLiveSteps[_traceActiveStep].durationMs);
    final prevActive = _traceActiveStep;
    _traceElapsedMs = DateTime.now().difference(_traceStartedAt!).inMilliseconds.clamp(0, 600000);
    if (_traceUseServerProgress) {
      var doneMs = 0;
      for (var i = 0; i < _traceActiveStep; i++) {
        doneMs += _traceLiveSteps[i].durationMs;
      }
      _traceLiveSteps[_traceActiveStep].durationMs = (_traceElapsedMs - doneMs).clamp(0, 600000);
      if (_formatDuration(_traceElapsedMs) != prevTotal ||
          _formatDuration(_traceLiveSteps[_traceActiveStep].durationMs) != prevStep) {
        setState(() {});
      }
      return;
    }
    var nextActive = _traceActiveStep;
    while (nextActive + 1 < _traceThresholds.length && _traceElapsedMs >= _traceThresholds[nextActive + 1]) {
      _traceLiveSteps[nextActive].durationMs = (_traceThresholds[nextActive + 1] - _traceStepStartMs).clamp(0, 600000);
      _traceLiveSteps[nextActive].expanded = false;
      nextActive++;
      _traceStepStartMs = _traceThresholds[nextActive];
      _traceLiveSteps[nextActive].expanded = true;
    }
    _traceActiveStep = nextActive;
    _traceLiveSteps[_traceActiveStep].durationMs = (_traceElapsedMs - _traceStepStartMs).clamp(0, 600000);
    if (nextActive != prevActive ||
        _formatDuration(_traceElapsedMs) != prevTotal ||
        _formatDuration(_traceLiveSteps[_traceActiveStep].durationMs) != prevStep) {
      setState(() {});
    }
  }

  void _startTraceProgress(String target, String jobId, int reqId) {
    _traceTimer?.cancel();
    _tracePollTimer?.cancel();
    _tracePolling = false;
    _traceUseServerProgress = false;
    final steps = [
      _LiveSearchStep(title: '추적 대상 · GAP 공식 대조', detail: '$target · 최대 $_traceSearchCount회 검색'),
      _LiveSearchStep(title: '웹 · 뉴스 · 네이버 추적', detail: '주소·연락처 단서가 포함된 기사 및 웹 문서 수집 중'),
      _LiveSearchStep(title: '웹페이지 본문 추출 · 단서 수집', detail: '수집된 URL 본문에서 대표자·법인·주소 단서 추출 중'),
      _LiveSearchStep(title: '꼬리물기 재검색 · 주소 검증', detail: '부족한 주소·연락처를 새 단서로 재검색 및 도로명 API 검증 중'),
      _LiveSearchStep(title: 'AI 교차 검증 · 후보 정리', detail: '공공기관 주소 제외 및 최종 후보 정리 중'),
    ];
    steps[0].expanded = true;
    _traceLiveSteps = steps;
    _traceActiveStep = 0;
    _traceElapsedMs = 0;
    _traceStepStartMs = 0;
    _traceStartedAt = DateTime.now();
    _traceTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _syncTraceElapsed());
    _tracePollTimer = Timer.periodic(
      const Duration(milliseconds: 1200),
      (_) => _pollServerProgress(jobId: jobId, isDiscover: false, reqId: reqId),
    );
  }

  void _stopTraceProgress() {
    _traceTimer?.cancel();
    _traceTimer = null;
    _tracePollTimer?.cancel();
    _tracePollTimer = null;
    _tracePolling = false;
    _traceStartedAt = null;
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

  void _cancelDiscover() {
    if (!_discBusy) return;
    _discRequestId++;
    _stopDiscProgress();
    setState(() {
      _discBusy = false;
      _error = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('대표 조직 탐색을 중단했습니다.')));
  }

  void _cancelTrace() {
    if (!_traceBusy) return;
    _traceRequestId++;
    _stopTraceProgress();
    setState(() {
      _traceBusy = false;
      _error = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('주소·연락처 추적을 중단했습니다.')));
  }

  Future<Map<String, dynamic>> _callWithResumeRetry(
    String action,
    Map<String, dynamic> params,
    int Function() currentReqId,
    int myReqId,
  ) async {
    _pausedWhileBusy = false;
    try {
      return await widget.client.call(action, params: params);
    } on PlatformAuthFailure catch (e) {
      if (e.code == 'CONNECTION_FAILED' && mounted && myReqId == currentReqId()) {
        final jobId = '${params['jobId'] ?? ''}'.trim();
        if (jobId.isNotEmpty) {
          Map<String, dynamic>? partial;
          for (var attempt = 0; attempt < 2; attempt++) {
            try {
              final prog = await widget.client.call(
                'farmfinder.progress',
                params: {'jobId': jobId, 'includeResult': true},
              );
              if (!mounted || myReqId != currentReqId()) rethrow;
              if (prog['finalResult'] is Map) {
                return Map<String, dynamic>.from(prog['finalResult'] as Map);
              }
              if (prog['partialResult'] is Map) {
                partial = Map<String, dynamic>.from(prog['partialResult'] as Map);
              }
              if (prog['status'] == 'running' && attempt == 0) {
                await Future<void>.delayed(const Duration(seconds: 2));
                continue;
              }
            } catch (_) {
              break;
            }
          }
          if (partial != null) return partial;
        }
        if (_pausedWhileBusy) {
          _pausedWhileBusy = false;
          await Future<void>.delayed(const Duration(milliseconds: 500));
          if (!mounted || myReqId != currentReqId()) rethrow;
          // 백그라운드 전환 중 소켓이 끊겨도 서버에서 이미 완료·캐시된 결과를 안전하게 회수
          final retryParams = Map<String, dynamic>.from(params)..['forceRefresh'] = false;
          return await widget.client.call(action, params: retryParams);
        }
      }
      rethrow;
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
    final reqId = ++_discRequestId;
    final jobId = 'd_${DateTime.now().millisecondsSinceEpoch}_$reqId';
    setState(() {
      _discBusy = true;
      _discResult = null;
      _error = '';
      _startDiscProgress(region, crop, jobId, reqId);
    });
    try {
      final res = await _callWithResumeRetry(
        'farmfinder.discover',
        {
          'region': region,
          'cropItem': crop,
          'focusHint': _hintCtrl.text.trim(),
          'searchCount': _discSearchCount,
          'mode': _discSearchCount >= 6 ? 'deep' : 'eco',
          'forceRefresh': _discForceRefresh,
          'jobId': jobId,
        },
        () => _discRequestId,
        reqId,
      );
      if (!mounted || reqId != _discRequestId) return;
      _clearLeaderMemos();
      setState(() {
        _discResult = res;
        _leaderFilter = '전체';
      });
    } catch (e) {
      if (reqId == _discRequestId) await _fail(e);
    } finally {
      if (reqId == _discRequestId) {
        _stopDiscProgress();
        if (mounted) setState(() => _discBusy = false);
      }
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
    final targetLabel = [grp, farm, rep].where((s) => s.isNotEmpty).join(' · ');
    final reqId = ++_traceRequestId;
    final jobId = 't_${DateTime.now().millisecondsSinceEpoch}_$reqId';
    setState(() {
      _traceBusy = true;
      _traceResult = null;
      _error = '';
      _startTraceProgress(targetLabel, jobId, reqId);
    });
    try {
      final res = await _callWithResumeRetry(
        'farmfinder.trace',
        {
          'cropGroupName': grp,
          'farmName': farm,
          'representative': rep,
          'region': _traceRegionCtrl.text.trim(),
          'cropItem': _traceCropCtrl.text.trim(),
          'extraClues': _traceCluesCtrl.text.trim(),
          'sourceUrl': _traceUrlCtrl.text.trim(),
          'searchCount': _traceSearchCount,
          'mode': _traceSearchCount >= 6 ? 'deep' : 'eco',
          'forceRefresh': _traceForceRefresh,
          'jobId': jobId,
        },
        () => _traceRequestId,
        reqId,
      );
      if (!mounted || reqId != _traceRequestId) return;
      _clearTraceDrafts();
      final list = res['candidates'] as List? ?? [];
      for (final raw in list) {
        _traceDrafts.add(_TraceCandidateDraft(Map<String, dynamic>.from(raw as Map)));
      }
      setState(() => _traceResult = res);
    } catch (e) {
      if (reqId == _traceRequestId) await _fail(e);
    } finally {
      if (reqId == _traceRequestId) {
        _stopTraceProgress();
        if (mounted) setState(() => _traceBusy = false);
      }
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
        Map<String, dynamic>? chosen = addresses.first;
        if (addresses.length > 1) {
          chosen = await showDialog<Map<String, dynamic>>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('검증된 주소 선택'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final addr in addresses)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            (addr['roadAddress'] as String?)?.isNotEmpty == true
                                ? (addr['roadAddress'] as String)
                                : ((addr['jibunAddress'] as String?) ?? ''),
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                          subtitle: Text(
                            [
                              if ((addr['buildingName'] as String?)?.isNotEmpty == true) addr['buildingName'],
                              if ((addr['postalCode'] as String?)?.isNotEmpty == true) '우편 ${addr['postalCode']}',
                              if (addr['matchType'] == 'place') '장소명 추정' else '주소 일치',
                            ].join(' · '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onTap: () => Navigator.of(ctx).pop(addr),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('취소')),
              ],
            ),
          );
          if (!mounted || chosen == null) return;
        }
        final top = chosen;
        final isPlace = top['matchType'] == 'place';
        setState(() {
          draft.roadCtrl.text = (top['roadAddress'] as String?) ?? draft.roadCtrl.text;
          draft.jibunCtrl.text = (top['jibunAddress'] as String?) ?? draft.jibunCtrl.text;
          draft.postalCtrl.text = (top['postalCode'] as String?) ?? draft.postalCtrl.text;
          draft.status = isPlace ? '추정' : '확정';
          draft.confidenceScore = isPlace ? 75 : 95;
          draft.reasoningSummary = isPlace ? 'VWorld 장소명 수동 확인 (직접 검증 권장)' : '도로명주소 API 수동 검증 일치';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('주소 확인 완료: ${top['roadAddress'] ?? top['jibunAddress']}')),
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
        final dupWarn = res['duplicateWarning'] == true;
        final existRow = res['existingRowNumber'];
        final baseMsg = rowNo != null ? '구글 시트 $rowNo행에 저장했습니다.' : '구글 시트에 저장했습니다.';
        final msg = dupWarn && existRow != null ? '$baseMsg (기존 $existRow행과 유사 항목 있음)' : baseMsg;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
      _traceSearchCount = 4; // 1->2단계 전달 시 기본 4회 검색 적용
      _stage = 1;
      _error = '';
    });
  }

  Future<void> _openExternalUrl(String raw) async {
    final uri = Uri.tryParse(raw);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _copyText(String raw, String label) async {
    final value = raw.trim();
    if (value.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('복사할 $label 없습니다.')),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label 복사했습니다.')),
    );
  }

  Future<void> _openMap(String rawAddress) async {
    final addr = rawAddress.trim();
    if (addr.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('지도에서 열 주소를 입력해 주세요.')),
      );
      return;
    }
    final q = Uri.encodeComponent(addr);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final geoUri = Uri.parse('geo:0,0?q=$q');
      try {
        if (await launchUrl(geoUri, mode: LaunchMode.externalApplication)) return;
      } catch (_) {}
    }
    final webMapUri = Uri.parse('https://map.naver.com/p/search/$q');
    try {
      final launched = await launchUrl(webMapUri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('지도 앱을 열 수 없습니다.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('지도 앱을 열 수 없습니다.')),
        );
      }
    }
  }

  Future<void> _callPhone(String rawPhone) async {
    final cleaned = rawPhone.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('걸 수 있는 전화번호가 없습니다.')),
      );
      return;
    }
    final telUri = Uri(scheme: 'tel', path: cleaned);
    try {
      final launched = await launchUrl(telUri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('전화 앱을 열 수 없습니다.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('전화 앱을 열 수 없습니다.')),
        );
      }
    }
  }

  Widget _badge(String text, {Color bg = kHangyeolTint, Color fg = kHangyeolPrimary}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
    );
  }

  Widget _buildLiveProgressSection(
    List<_LiveSearchStep> steps,
    int activeStep,
    int totalElapsedMs, {
    String headerTitle = '탐색 진행 중…',
    VoidCallback? onCancel,
  }) {
    if (steps.isEmpty) return const SizedBox.shrink();
    final visibleCount = (activeStep + 1).clamp(1, steps.length);
    return Card(
      key: const Key('ff-live-progress'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(headerTitle, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kHangyeolInk)),
                ),
                Text(
                  _formatDuration(totalElapsedMs),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kHangyeolPrimary),
                ),
                if (onCancel != null) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onCancel,
                    icon: const Icon(Icons.stop_circle_outlined, size: 15),
                    label: const Text('중단', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < visibleCount; i++)
              Builder(builder: (context) {
                final step = steps[i];
                final isDone = i < activeStep;
                final isExpanded = step.expanded;
                return InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => step.expanded = !step.expanded),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (isDone)
                              const Icon(Icons.check_circle, size: 16, color: kHangyeolPrimary)
                            else
                              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${i + 1}. ${step.title}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: isDone ? FontWeight.w500 : FontWeight.w700,
                                  color: isDone ? Colors.black87 : kHangyeolInk,
                                ),
                              ),
                            ),
                            Text(
                              _formatDuration(step.durationMs),
                              style: const TextStyle(fontSize: 11.5, color: Colors.black54, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              isExpanded ? Icons.expand_less : Icons.expand_more,
                              size: 16,
                              color: Colors.black45,
                            ),
                          ],
                        ),
                        if (isExpanded) ...[
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.only(left: 24, right: 8, bottom: 2),
                            child: Text(
                              step.detail,
                              style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildTraceStepsSection(List<dynamic> steps, {int? totalDurationMs}) {
    if (steps.isEmpty) return const SizedBox.shrink();
    var sumMs = 0;
    for (final raw in steps) {
      final m = raw is Map ? raw : const {};
      final d = m['durationMs'];
      if (d is num) sumMs += d.toInt();
    }
    final totalMs = (totalDurationMs != null && totalDurationMs > 0) ? totalDurationMs : sumMs;
    final totalText = totalMs > 0 ? ' · ${_formatDuration(totalMs)}' : '';
    return Card(
      key: const Key('ff-trace-steps-card'),
      child: ExpansionTile(
        initiallyExpanded: false,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        leading: const Icon(Icons.check_circle, size: 18, color: kHangyeolPrimary),
        title: Text(
          '탐색 · 검증 과정 완료 (${steps.length}단계$totalText)',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        children: [
          for (final raw in steps)
            Builder(builder: (context) {
              final s = Map<String, dynamic>.from(raw as Map);
              final dMs = s['durationMs'] is num ? (s['durationMs'] as num).toInt() : null;
              final querySummary = '${s['querySummary'] ?? ''}'.trim();
              final findingsSummary = '${s['findingsSummary'] ?? ''}'.trim();
              final urls = (s['urls'] as List? ?? []).map((u) => '$u').where((u) => u.isNotEmpty).toList();
              return ExpansionTile(
                dense: true,
                tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                childrenPadding: const EdgeInsets.fromLTRB(44, 0, 14, 8),
                leading: CircleAvatar(
                  radius: 11,
                  backgroundColor: kHangyeolTint,
                  child: Text('${s['stepNo'] ?? ''}', style: const TextStyle(fontSize: 10.5, color: kHangyeolPrimary, fontWeight: FontWeight.bold)),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${s['toolLabel'] ?? s['toolName'] ?? ''}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (dMs != null)
                      Text(
                        _formatDuration(dMs),
                        style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
                subtitle: findingsSummary.isNotEmpty
                    ? Text(findingsSummary, style: const TextStyle(fontSize: 11, color: Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis)
                    : null,
                children: [
                  if (querySummary.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('질의: $querySummary', style: const TextStyle(fontSize: 11, color: Colors.black87)),
                    ),
                  if (findingsSummary.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('결과: $findingsSummary', style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      ),
                    ),
                  for (final u in urls.take(3))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 24), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                        onPressed: () => _openExternalUrl(u),
                        child: Text(u, style: const TextStyle(fontSize: 10.5), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                ],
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
                    const Text('검색 횟수:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    for (final cnt in const [4, 6, 8])
                      hangyeolChoicePill(
                        label: '$cnt회',
                        selected: _discSearchCount == cnt,
                        onSelected: (_) => setState(() => _discSearchCount = cnt),
                      ),
                    FilterChip(
                      label: const Text('새로 조회'),
                      selected: _discForceRefresh,
                      onSelected: (v) => setState(() => _discForceRefresh = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('ff-discover-btn'),
                        onPressed: !widget.canWrite || _discBusy ? null : _runDiscover,
                        icon: const Icon(Icons.search),
                        label: Text(_discBusy ? '주산지 발굴 중…' : '대표 조직 발굴'),
                      ),
                    ),
                    if (_discBusy) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const Key('ff-discover-cancel-btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                        ),
                        onPressed: _cancelDiscover,
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: const Text('중단'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_discBusy) ...[
          const SizedBox(height: 8),
          _buildLiveProgressSection(
            _discLiveSteps,
            _discActiveStep,
            _discElapsedMs,
            headerTitle: _discForceRefresh ? '1단계 재탐색 진행 중…' : '1단계 대표 조직 탐색 중…',
            onCancel: _cancelDiscover,
          ),
        ],
        if (res != null) ...[
          const SizedBox(height: 8),
          _buildTraceStepsSection(
            res['traceSteps'] as List? ?? [],
            totalDurationMs: usage['totalDurationMs'] is num ? (usage['totalDurationMs'] as num).toInt() : null,
          ),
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
                          if ((l['phone'] as String? ?? '').trim().isNotEmpty) ...[
                            IconButton(
                              tooltip: '전화번호 복사',
                              icon: const Icon(Icons.content_copy, size: 18),
                              onPressed: () => _copyText(l['phone'] as String, '전화번호를'),
                            ),
                            IconButton(
                              tooltip: '전화 걸기',
                              icon: const Icon(Icons.call_outlined, size: 18),
                              onPressed: () => _callPhone(l['phone'] as String),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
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
                    const Text('검색 횟수:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    for (final cnt in const [4, 6, 8])
                      hangyeolChoicePill(
                        label: '$cnt회',
                        selected: _traceSearchCount == cnt,
                        onSelected: (_) => setState(() => _traceSearchCount = cnt),
                      ),
                    FilterChip(
                      label: const Text('새로 추적'),
                      selected: _traceForceRefresh,
                      onSelected: (v) => setState(() => _traceForceRefresh = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('ff-trace-btn'),
                        onPressed: !widget.canWrite || _traceBusy ? null : _runTrace,
                        icon: const Icon(Icons.location_searching),
                        label: Text(_traceBusy ? '세부 주소 추적 중…' : '주소·연락처 추적'),
                      ),
                    ),
                    if (_traceBusy) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const Key('ff-trace-cancel-btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade300),
                        ),
                        onPressed: _cancelTrace,
                        icon: const Icon(Icons.stop_circle_outlined, size: 18),
                        label: const Text('중단'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_traceBusy) ...[
          const SizedBox(height: 8),
          _buildLiveProgressSection(
            _traceLiveSteps,
            _traceActiveStep,
            _traceElapsedMs,
            headerTitle: _traceForceRefresh ? '2단계 재추적 진행 중…' : '2단계 주소·연락처 추적 중…',
            onCancel: _cancelTrace,
          ),
        ],
        if (res != null) ...[
          const SizedBox(height: 8),
          _buildTraceStepsSection(
            res['traceSteps'] as List? ?? [],
            totalDurationMs: (res['usageSummary'] as Map?)?['totalDurationMs'] is num
                ? ((res['usageSummary'] as Map)['totalDurationMs'] as num).toInt()
                : null,
          ),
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
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: Key('ff-cand-road-$i'),
                              controller: d.roadCtrl,
                              onChanged: (_) {
                                if (d.status == '확정') setState(() => d.status = '추정');
                              },
                              decoration: const InputDecoration(labelText: '도로명 주소 (직접 수정 시 재검증 권장)'),
                            ),
                          ),
                          IconButton(
                            key: Key('ff-copy-road-$i'),
                            tooltip: '도로명 주소 복사',
                            icon: const Icon(Icons.content_copy, size: 18),
                            onPressed: () => _copyText(d.roadCtrl.text, '도로명 주소를'),
                          ),
                          IconButton(
                            key: Key('ff-map-road-$i'),
                            tooltip: '지도 앱으로 열기',
                            icon: const Icon(Icons.map_outlined, size: 20),
                            onPressed: () => _openMap(
                              d.roadCtrl.text.trim().isNotEmpty ? d.roadCtrl.text : d.jibunCtrl.text,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: Key('ff-cand-jibun-$i'),
                              controller: d.jibunCtrl,
                              onChanged: (_) {
                                if (d.status == '확정') setState(() => d.status = '추정');
                              },
                              decoration: const InputDecoration(labelText: '지번 주소'),
                            ),
                          ),
                          IconButton(
                            key: Key('ff-copy-jibun-$i'),
                            tooltip: '지번 주소 복사',
                            icon: const Icon(Icons.content_copy, size: 18),
                            onPressed: () => _copyText(d.jibunCtrl.text, '지번 주소를'),
                          ),
                          IconButton(
                            key: Key('ff-map-jibun-$i'),
                            tooltip: '지도 앱으로 열기',
                            icon: const Icon(Icons.map_outlined, size: 20),
                            onPressed: () => _openMap(
                              d.jibunCtrl.text.trim().isNotEmpty ? d.jibunCtrl.text : d.roadCtrl.text,
                            ),
                          ),
                        ],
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
                          IconButton(
                            key: Key('ff-copy-phone-$i'),
                            tooltip: '전화번호 복사',
                            icon: const Icon(Icons.content_copy, size: 18),
                            onPressed: () => _copyText(d.phoneCtrl.text, '전화번호를'),
                          ),
                          IconButton(
                            key: Key('ff-call-phone-$i'),
                            tooltip: '전화 걸기',
                            icon: const Icon(Icons.call_outlined, size: 20),
                            onPressed: () => _callPhone(d.phoneCtrl.text),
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
                    child: Text('농가 찾기', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kHangyeolInk)),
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
