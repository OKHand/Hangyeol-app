import 'dart:io';
import 'package:flutter/material.dart';
import '../ui/hangyeol_theme.dart';
import 'client.dart';
import 'crop_status_editor.dart';
import 'crop_status_models.dart';
import 'crop_status_print.dart';
import 'crop_status_timeline.dart';
import 'photo_repository.dart';

enum CropViewMode { timeline, calendar, list }

/// 작황현황(시교·주요품종 생육 타임라인/캘린더/메모) 메인 화면.
class CropStatusPage extends StatefulWidget {
  const CropStatusPage({
    super.key,
    required this.client,
    required this.email,
    required this.canCreate,
    required this.canManage,
    required this.photoRepository,
    required this.onAuthError,
    required this.onOpenPhoto,
    required this.onUploadPhotoForItem,
    required this.onOpenAllPhotosForItem,
    this.focusItemId,
    this.onFocusConsumed,
    this.now,
    this.printDispatcher,
  });

  final AppsScriptPlatformClient client;
  final String email;
  final bool canCreate;
  final bool canManage;
  final PhotoRepository photoRepository;
  final Future<void> Function(Object) onAuthError;
  final Future<void> Function(Map<String, dynamic> photo) onOpenPhoto;
  final Future<bool> Function(CropStatusItem item) onUploadPhotoForItem;
  final ValueChanged<CropStatusItem> onOpenAllPhotosForItem;
  final String? focusItemId;
  final VoidCallback? onFocusConsumed;
  final DateTime? now;
  final CropPrintDispatcher? printDispatcher;

  @override
  State<CropStatusPage> createState() => _CropStatusPageState();
}

class _CropStatusPageState extends State<CropStatusPage> {
  final _searchCtrl = TextEditingController();
  bool _loading = false;
  bool _ready = true;
  String _error = '';
  int _selectedYear = 2026;
  late DateTime _calendarMonth;
  String _selectedCrop = '';
  String _query = '';
  CropTodoBucket _bucket = CropTodoBucket.all;
  CropViewMode _viewMode = CropViewMode.timeline;

  List<CropStatusItem> _items = [];
  Map<String, List<String>> _suggestions = {};
  int _seedBatchCount = 0;
  final _collapsedLots = <String>{};
  int _loadVersion = 0;
  bool _filtersExpanded = false;

  bool get _hasActiveFilter => _query.trim().isNotEmpty || _bucket != CropTodoBucket.all;

  DateTime get _today => cropDateOnly(widget.now ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _selectedYear = _today.year;
    _calendarMonth = DateTime(_selectedYear, _today.month, 1);
    _refresh();
  }

  @override
  void didUpdateWidget(covariant CropStatusPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusItemId != null && widget.focusItemId != oldWidget.focusItemId && _items.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openFocusedIfPresent());
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh({bool force = false}) async {
    final ver = ++_loadVersion;
    final token = widget.client.token;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final res = await widget.client.readCached(
        'cropStatus.list',
        params: {if (force) 'refresh': true},
        ttl: const Duration(seconds: 25),
        force: force,
      );
      if (!mounted || ver != _loadVersion || token != widget.client.token) return;
      final ready = res['ready'] != false;
      final parsed = List<Map<String, dynamic>>.from(res['items'] as List? ?? const [])
          .map(CropStatusItem.fromJson)
          .toList();
      final rawSug = Map<String, dynamic>.from(res['suggestions'] as Map? ?? const {});
      final sug = rawSug.map((k, v) => MapEntry(k, List<String>.from(v as List? ?? const [])));
      setState(() {
        _ready = ready;
        _items = parsed;
        _suggestions = sug;
        _seedBatchCount = (res['seedBatchCount'] as num?)?.toInt() ?? 0;
        // 선택 연도에 데이터가 없고 2026년 데이터가 있으면 자동 선택
        if (parsed.isNotEmpty && !parsed.any((i) => i.seasonYear == _selectedYear)) {
          _selectedYear = parsed.first.seasonYear;
          _calendarMonth = DateTime(_selectedYear, _calendarMonth.month, 1);
        }
      });
      _openFocusedIfPresent();
    } catch (e) {
      if (ver == _loadVersion && token == widget.client.token) {
        await widget.onAuthError(e);
        if (mounted) {
          setState(() => _error = e is PlatformAuthFailure ? e.message : '작황현황을 불러오지 못했습니다.');
        }
      }
    } finally {
      if (mounted && ver == _loadVersion) {
        setState(() => _loading = false);
      }
    }
  }

  void _openFocusedIfPresent() {
    final id = widget.focusItemId;
    if (id == null || id.isEmpty) return;
    CropStatusItem? found;
    for (final i in _items) {
      if (i.id == id) {
        found = i;
        break;
      }
    }
    widget.onFocusConsumed?.call();
    if (found != null && mounted) {
      _openDetail(found);
    }
  }

  List<int> get _availableYears {
    final years = <int>{_today.year, 2026};
    for (final i in _items) {
      years.add(i.seasonYear);
    }
    final list = years.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  Map<String, CropStatusItem> get _byId => {for (final i in _items) i.id: i};

  List<CropStatusItem> get _yearItems => _items.where((i) => i.seasonYear == _selectedYear).toList();

  List<String> get _availableCrops {
    final set = <String>{};
    for (final i in _yearItems) {
      if (i.crop.isNotEmpty) set.add(i.crop);
    }
    final list = set.toList()..sort((a, b) => a.compareTo(b));
    return list;
  }

  Map<String, int> get _cropCounts {
    final map = <String, int>{};
    for (final i in _yearItems) {
      if (i.crop.isNotEmpty) {
        map[i.crop] = (map[i.crop] ?? 0) + 1;
      }
    }
    return map;
  }

  bool _matchesSearchAndCrop(CropStatusItem item) {
    if (_selectedCrop.isNotEmpty && item.crop != _selectedCrop) return false;
    final q = _query.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (q.isEmpty) return true;
    final haystack = [
      item.crop,
      item.variety,
      item.controlVariety,
      item.sourceName,
      item.region,
      item.farmName,
      item.quantityText,
      item.cultivationType,
      item.stage,
      item.outcome,
      item.memo,
      item.todoMemo,
    ].join(' ').toLowerCase().replaceAll(RegExp(r'\s+'), '');
    return haystack.contains(q);
  }

  List<CropStatusItem> get _filteredItems {
    final byId = _byId;
    final yearList = _yearItems;
    final directMatches = <String>{};
    for (final i in yearList) {
      if (_matchesSearchAndCrop(i) && cropMatchesBucket(i, _bucket, parent: byId[i.parentId], now: _today)) {
        directMatches.add(i.id);
      }
    }
    // 하위 농가가 매칭되면 상위 묶음도 컨텍스트로 함께 표시
    final withParents = Set<String>.from(directMatches);
    for (final id in directMatches) {
      final item = byId[id];
      if (item != null && item.parentId.isNotEmpty && byId.containsKey(item.parentId)) {
        withParents.add(item.parentId);
      }
    }
    return yearList.where((i) => withParents.contains(i.id)).toList();
  }

  List<CropDisplayRow> _buildDisplayRows(List<CropStatusItem> filtered) {
    final byId = _byId;
    final childrenByLot = <String, List<CropStatusItem>>{};
    final roots = <CropStatusItem>[];

    for (final item in filtered) {
      if (!item.isLot && item.parentId.isNotEmpty && filtered.any((p) => p.id == item.parentId)) {
        childrenByLot.putIfAbsent(item.parentId, () => []).add(item);
      } else {
        roots.add(item);
      }
    }

    roots.sort(compareCropStatusByCropVariety);

    final rows = <CropDisplayRow>[];
    for (final root in roots) {
      final kids = List<CropStatusItem>.from(childrenByLot[root.id] ?? const <CropStatusItem>[]);
      kids.sort(compareCropStatusByCropVariety);
      final expanded = !_collapsedLots.contains(root.id);
      rows.add(CropDisplayRow(
        item: root,
        parent: root.parentId.isNotEmpty ? byId[root.parentId] : null,
        depth: 0,
        childCount: kids.length,
        expanded: expanded,
      ));
      if (expanded) {
        for (final kid in kids) {
          rows.add(CropDisplayRow(item: kid, parent: root, depth: 1));
        }
      }
    }
    return rows;
  }

  Future<void> _openCreate({CropStatusItem? prefillParent}) async {
    if (!widget.canCreate) return;
    final created = await Navigator.of(context).push<CropStatusItem>(
      MaterialPageRoute(
        builder: (_) => CropStatusFormPage(
          client: widget.client,
          prefillParent: prefillParent,
          defaultYear: _selectedYear,
          suggestions: _suggestions,
          onAuthError: widget.onAuthError,
        ),
      ),
    );
    if (created != null && mounted) {
      await _refresh(force: true);
    }
  }

  Future<void> _openDetail(CropStatusItem item) async {
    final byId = _byId;
    final parent = item.parentId.isNotEmpty ? byId[item.parentId] : null;
    final children = _items.where((c) => c.parentId == item.id).toList()..sort(compareCropStatusByCropVariety);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CropStatusDetailSheet(
        item: item,
        parent: parent,
        children: children,
        client: widget.client,
        photoRepository: widget.photoRepository,
        email: widget.email,
        canCreate: widget.canCreate,
        canManage: widget.canManage,
        suggestions: _suggestions,
        onAuthError: widget.onAuthError,
        onItemUpdated: (updated) {
          setState(() {
            final idx = _items.indexWhere((i) => i.id == updated.id);
            if (idx >= 0) _items[idx] = updated;
          });
        },
        onItemDeleted: (_) {
          _refresh(force: true);
        },
        onAddChildPlot: (lot) => _openCreate(prefillParent: lot),
        onOpenPhoto: widget.onOpenPhoto,
        onUploadPhotoForItem: widget.onUploadPhotoForItem,
        onOpenAllPhotosForItem: widget.onOpenAllPhotosForItem,
        onSelectItem: (target) {
          Navigator.of(context).pop();
          _openDetail(target);
        },
        printDispatcher: widget.printDispatcher,
        now: _today,
      ),
    );
  }

  String get _filterSubtitle {
    final parts = <String>[];
    if (_bucket != CropTodoBucket.all) parts.add(_bucketLabel(_bucket));
    if (_selectedCrop.isNotEmpty) parts.add('작물: $_selectedCrop');
    if (_query.trim().isNotEmpty) parts.add('검색: ${_query.trim()}');
    return parts.join(' · ');
  }

  Future<void> _openPrintDialog(List<CropStatusItem> filtered, List<CropDisplayRow> rows) async {
    final defaultMode = switch (_viewMode) {
      CropViewMode.timeline => CropPrintMode.timeline,
      CropViewMode.calendar => CropPrintMode.calendar,
      CropViewMode.list => CropPrintMode.list,
    };
    final calMonth = _calendarMonth.year == _selectedYear
        ? _calendarMonth
        : DateTime(_selectedYear, _calendarMonth.month, 1);

    final picked = await showModalBottomSheet<CropPrintMode>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final bottomInset = mq.viewPadding.bottom > mq.padding.bottom ? mq.viewPadding.bottom : mq.padding.bottom;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 14, 16, bottomInset + 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.print_outlined, size: 20, color: kHangyeolPrimary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('작황현황 프린터 인쇄 / PDF', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kHangyeolInk)),
                  ),
                  Text('$_selectedYear년 · ${filtered.length}건', style: const TextStyle(fontSize: 12, color: kHangyeolMuted)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                Platform.isAndroid
                    ? '안드로이드 기본 인쇄 창이 열립니다. 무선 프린터나 PDF 저장을 선택할 수 있습니다.'
                    : '브라우저 인쇄 창이 열립니다. 연결된 프린터 출력 또는 PDF 저장을 선택해 주세요.',
                style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted),
              ),
              const SizedBox(height: 10),
              for (final opt in [
                (
                  CropPrintMode.timeline,
                  '타임라인 + 일정 요약표 (A4 가로)',
                  '7색 생육 막대와 단계별 일정·메모를 한눈에 인쇄',
                  Icons.view_timeline_outlined,
                ),
                (
                  CropPrintMode.calendar,
                  '월간 캘린더 + 일자별 상세 (${calMonth.year}년 ${calMonth.month}월, A4 세로)',
                  '달력 격자와 해당 월 일자별 농가 상세표를 함께 인쇄',
                  Icons.calendar_month_outlined,
                ),
                (
                  CropPrintMode.list,
                  '전체 상세 리스트표 (A4 가로)',
                  '작물·농가·출고처·7색 일정·평가·메모를 표 형식으로 인쇄',
                  Icons.table_rows_outlined,
                ),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: InkWell(
                    key: Key('print-mode-${opt.$1.name}'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.pop(ctx, opt.$1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: defaultMode == opt.$1 ? kHangyeolTint : kHangyeolSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: defaultMode == opt.$1 ? kHangyeolPrimary : kHangyeolBorder,
                          width: defaultMode == opt.$1 ? 1.3 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(opt.$4, size: 20, color: defaultMode == opt.$1 ? kHangyeolPrimary : kHangyeolMuted),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        opt.$2,
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kHangyeolInk),
                                      ),
                                    ),
                                    if (defaultMode == opt.$1)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                        decoration: BoxDecoration(color: kHangyeolPrimary, borderRadius: BorderRadius.circular(8)),
                                        child: const Text('현재 화면', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white)),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(opt.$3, style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    await _executePrint(picked, filtered, rows, calMonth);
  }

  Future<void> _executePrint(
    CropPrintMode mode,
    List<CropStatusItem> filtered,
    List<CropDisplayRow> rows,
    DateTime calMonth,
  ) async {
    final autoScript = !Platform.isAndroid;
    late final String title;
    late final String html;
    late final bool landscape;

    switch (mode) {
      case CropPrintMode.timeline:
        title = '한결씨드 $_selectedYear년 작황현황 타임라인';
        html = buildCropTimelinePrintHtml(
          rows: rows,
          seasonYear: _selectedYear,
          filterSubtitle: _filterSubtitle,
          now: _today,
          includeAutoPrintScript: autoScript,
        );
        landscape = true;
        break;
      case CropPrintMode.calendar:
        title = '한결씨드 ${calMonth.year}년 ${calMonth.month}월 작황 캘린더';
        html = buildCropCalendarPrintHtml(
          items: filtered,
          byId: _byId,
          year: calMonth.year,
          month: calMonth.month,
          filterSubtitle: _filterSubtitle,
          now: _today,
          includeAutoPrintScript: autoScript,
        );
        landscape = false;
        break;
      case CropPrintMode.list:
        title = '한결씨드 $_selectedYear년 작황현황 상세표';
        html = buildCropListPrintHtml(
          rows: rows,
          seasonYear: _selectedYear,
          filterSubtitle: _filterSubtitle,
          now: _today,
          includeAutoPrintScript: autoScript,
        );
        landscape = true;
        break;
    }

    try {
      final ok = await printCropStatusHtml(
        title: title,
        html: html,
        landscape: landscape,
        dispatcher: widget.printDispatcher,
      );
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('인쇄 창을 열지 못했습니다.')),
        );
      } else if (!Platform.isAndroid && widget.printDispatcher == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('브라우저 인쇄 창을 열었습니다. 프린터 출력 또는 PDF 저장을 선택해 주세요.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('인쇄를 실행하지 못했습니다: $e')),
        );
      }
    }
  }

  Future<void> _clearSeedBatch() async {
    if (!widget.canManage || _seedBatchCount == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('2026 초기 샘플 데이터 일괄 삭제'),
        content: Text(
          '처음에 등록된 2026년 샘플 작황현황 $_seedBatchCount건을 모두 삭제합니다.\n직접 새로 등록하신 작황현황은 그대로 유지됩니다.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(
            key: const Key('confirm-clear-seed-batch'),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('샘플 일괄 삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _loading = true);
    try {
      final res = await widget.client.call('cropStatus.clearSeedBatch', params: {'seedBatch': kCropSeedBatch2026});
      final cleared = (res['cleared'] as num?)?.toInt() ?? 0;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('초기 샘플 $cleared건을 삭제했습니다.')));
      }
      await _refresh(force: true);
    } catch (e) {
      await widget.onAuthError(e);
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e is PlatformAuthFailure ? e.message : '샘플 데이터를 삭제하지 못했습니다.';
        });
      }
    }
  }

  int _bucketCount(CropTodoBucket bucket) {
    final byId = _byId;
    return _yearItems.where((i) => cropMatchesBucket(i, bucket, parent: byId[i.parentId], now: _today)).length;
  }

  Widget _listView(List<CropDisplayRow> rows) {
    if (rows.isEmpty) {
      return const Center(child: Text('조건에 맞는 작황현황이 없습니다.', style: TextStyle(color: kHangyeolMuted)));
    }
    return RefreshIndicator(
      onRefresh: () => _refresh(force: true),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 72),
        itemCount: rows.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 6),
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
                          padding: const EdgeInsets.only(right: 9),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(width: 7, height: 7, decoration: BoxDecoration(color: entry.$2, shape: BoxShape.circle)),
                              const SizedBox(width: 3),
                              Text(entry.$1, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: entry.$2)),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            );
          }
          final row = rows[index - 1];
          final item = row.item;
          return CropStatusRichCard(
            key: Key('list-item-${item.id}'),
            item: item,
            parent: row.parent,
            depth: row.depth,
            childCount: row.childCount,
            expanded: row.expanded,
            now: _today,
            onToggleExpand: item.isLot && row.childCount > 0
                ? () => setState(() {
                      if (_collapsedLots.contains(item.id)) {
                        _collapsedLots.remove(item.id);
                      } else {
                        _collapsedLots.add(item.id);
                      }
                    })
                : null,
            onTap: () => _openDetail(item),
          );
        },
      ),
    );
  }

  String _bucketLabel(CropTodoBucket b) {
    switch (b) {
      case CropTodoBucket.upcoming:
        return '임박 14일';
      case CropTodoBucket.growing:
        return '생육·확인중';
      case CropTodoBucket.needsDate:
        return '일정미정·재확인';
      case CropTodoBucket.planned:
        return '예정';
      case CropTodoBucket.all:
        return '전체';
    }
  }

  Future<void> _openCropPickerSheet(List<String> crops, Map<String, int> counts) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final mq = MediaQuery.of(ctx);
        final bottomInset = mq.viewPadding.bottom > mq.padding.bottom ? mq.viewPadding.bottom : mq.padding.bottom;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 14, 16, bottomInset + 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('품목 빠른 선택', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kHangyeolInk)),
                  ),
                  Text('${crops.length}개 품목 · ${_yearItems.length}건', style: const TextStyle(fontSize: 12, color: kHangyeolMuted)),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  hangyeolChoicePill(
                    key: const Key('crop-picker-all'),
                    label: '전체 (${_yearItems.length})',
                    selected: _selectedCrop.isEmpty,
                    onSelected: (_) => Navigator.pop(ctx, ''),
                  ),
                  for (final c in crops)
                    hangyeolChoicePill(
                      key: Key('crop-picker-$c'),
                      label: '$c (${counts[c] ?? 0})',
                      selected: _selectedCrop == c,
                      onSelected: (_) => Navigator.pop(ctx, c),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _selectedCrop = picked);
    }
  }

  Widget _quickCropChip({
    required Key key,
    required String label,
    required int count,
    required bool selected,
    required VoidCallback onTap,
  }) =>
      Padding(
        padding: const EdgeInsets.only(right: 5),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
            decoration: BoxDecoration(
              color: selected ? kHangyeolPrimary : kHangyeolSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? kHangyeolPrimary : kHangyeolDivider,
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : kHangyeolInk,
                  ),
                ),
                const SizedBox(width: 3),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white.withValues(alpha: 0.85) : kHangyeolMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _quickCropFilterBar(List<String> crops, Map<String, int> counts) {
    if (crops.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      child: Row(
        children: [
          if (crops.length >= 5) ...[
            InkWell(
              key: const Key('quick-crop-picker'),
              borderRadius: BorderRadius.circular(14),
              onTap: () => _openCropPickerSheet(crops, counts),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                decoration: BoxDecoration(
                  color: kHangyeolTint,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: kHangyeolChipBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('품목', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kHangyeolPrimary)),
                    Icon(Icons.arrow_drop_down, size: 15, color: kHangyeolPrimary),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 5),
          ],
          Expanded(
            child: SingleChildScrollView(
              key: const Key('quick-crop-bar'),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _quickCropChip(
                    key: const Key('quick-crop-all'),
                    label: '전체',
                    count: _yearItems.length,
                    selected: _selectedCrop.isEmpty,
                    onTap: () => setState(() => _selectedCrop = ''),
                  ),
                  for (final c in crops)
                    _quickCropChip(
                      key: Key('quick-crop-$c'),
                      label: c,
                      count: counts[c] ?? 0,
                      selected: _selectedCrop == c,
                      onTap: () => setState(() => _selectedCrop = _selectedCrop == c ? '' : c),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredItems;
    final rows = _buildDisplayRows(filtered);
    final crops = _availableCrops;
    final cropCounts = _cropCounts;

    return ColoredBox(
      color: kHangyeolCanvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 초슬림 1줄: 연도 + 건수 + 필터토글 + 등록 + 인쇄 + 새로고침
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 6, 3),
            child: Row(
              children: [
                DropdownButtonHideUnderline(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(color: kHangyeolSurface, borderRadius: BorderRadius.circular(9)),
                    child: DropdownButton<int>(
                      key: const Key('crop-year-dropdown'),
                      isDense: true,
                      value: _availableYears.contains(_selectedYear) ? _selectedYear : _availableYears.first,
                      items: _availableYears
                          .map((y) => DropdownMenuItem(value: y, child: Text('$y년', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            _selectedYear = v;
                            _calendarMonth = DateTime(v, _calendarMonth.month, 1);
                            if (_selectedCrop.isNotEmpty && !_items.any((i) => i.seasonYear == v && i.crop == _selectedCrop)) {
                              _selectedCrop = '';
                            }
                          });
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${filtered.length}건',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kHangyeolMuted),
                ),
                const Spacer(),
                // 검색·필터 접기/펼치기 버튼
                InkWell(
                  key: const Key('crop-toggle-filters'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: _filtersExpanded || _hasActiveFilter ? kHangyeolTint : kHangyeolSurface,
                      borderRadius: BorderRadius.circular(9),
                      border: _hasActiveFilter ? Border.all(color: kHangyeolPrimary, width: 1) : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune,
                          size: 15,
                          color: _filtersExpanded || _hasActiveFilter ? kHangyeolPrimary : kHangyeolMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '검색·필터',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _filtersExpanded || _hasActiveFilter ? kHangyeolPrimary : kHangyeolInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                if (widget.canCreate)
                  FilledButton(
                    key: const Key('crop-add-new'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      minimumSize: const Size(0, 29),
                    ),
                    onPressed: _loading ? null : () => _openCreate(),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 14),
                        SizedBox(width: 2),
                        Text('등록', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                IconButton(
                  key: const Key('crop-print-button'),
                  tooltip: '프린터 인쇄 / PDF',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  onPressed: _loading ? null : () => _openPrintDialog(filtered, rows),
                  icon: const Icon(Icons.print_outlined, size: 18),
                ),
                IconButton(
                  tooltip: '작황현황 새로고침',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  padding: EdgeInsets.zero,
                  onPressed: _loading ? null : () => _refresh(force: true),
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
          ),

          // 2줄: 타임라인 | 캘린더 | 리스트 1탭 전환 바 (슬림)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
            child: Row(
              children: [
                for (final entry in const [
                  (CropViewMode.timeline, '타임라인', Icons.view_timeline_outlined),
                  (CropViewMode.calendar, '캘린더', Icons.calendar_month_outlined),
                  (CropViewMode.list, '리스트', Icons.view_agenda_outlined),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: InkWell(
                        key: Key('crop-view-${entry.$1.name}'),
                        borderRadius: BorderRadius.circular(9),
                        onTap: () => setState(() => _viewMode = entry.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          decoration: BoxDecoration(
                            color: _viewMode == entry.$1 ? kHangyeolPrimary : kHangyeolSurface,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(entry.$3, size: 14, color: _viewMode == entry.$1 ? Colors.white : kHangyeolMuted),
                              const SizedBox(width: 4),
                              Text(
                                entry.$2,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _viewMode == entry.$1 ? Colors.white : kHangyeolInk,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 3줄: 상단 품목 빠른 필터 바 (전체 + 품목별 원터치 칩 / 많을 땐 '품목 ▾' 전체 선택 시트)
          _quickCropFilterBar(crops, cropCounts),

          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
            ),
          if (!_ready)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('최초 관리자가 설정에서 사진 저장소를 먼저 연결해 주세요.', style: TextStyle(color: kHangyeolMuted)),
            ),

          // 관리자용 2026 초기 샘플 초슬림 안내 바
          if (widget.canManage && _seedBatchCount > 0)
            Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 3),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xfffef3c7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 13, color: Color(0xff92400e)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '2026 초기 샘플 $_seedBatchCount건',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xff92400e)),
                    ),
                  ),
                  InkWell(
                    key: const Key('crop-clear-seed-batch'),
                    onTap: _loading ? null : _clearSeedBatch,
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      child: Text('샘플 일괄 삭제', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xffb45309))),
                    ),
                  ),
                ],
              ),
            ),

          // 필터 접힘 상태에서 활성 필터(버킷/검색어)가 있으면 1줄 요약 칩 표시
          if (!_filtersExpanded && _hasActiveFilter)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    if (_bucket != CropTodoBucket.all)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InputChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(_bucketLabel(_bucket), style: const TextStyle(fontSize: 11)),
                          onDeleted: () => setState(() => _bucket = CropTodoBucket.all),
                        ),
                      ),
                    if (_query.trim().isNotEmpty)
                      InputChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('검색: ${_query.trim()}', style: const TextStyle(fontSize: 11)),
                        onDeleted: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      ),
                  ],
                ),
              ),
            ),

          // 접이식 검색·필터 패널 (기본 접힘 -> 타임라인/캘린더 화면 극대화)
          if (_filtersExpanded) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in [
                      (CropTodoBucket.all, '전체 ${_yearItems.length}'),
                      (CropTodoBucket.upcoming, '임박 14일 ${_bucketCount(CropTodoBucket.upcoming)}'),
                      (CropTodoBucket.growing, '생육·확인중 ${_bucketCount(CropTodoBucket.growing)}'),
                      (CropTodoBucket.needsDate, '일정미정·재확인 ${_bucketCount(CropTodoBucket.needsDate)}'),
                      (CropTodoBucket.planned, '예정 ${_bucketCount(CropTodoBucket.planned)}'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 5),
                        child: hangyeolChoicePill(
                          key: Key('crop-bucket-${entry.$1.name}'),
                          label: entry.$2,
                          selected: _bucket == entry.$1,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                          onSelected: (_) => setState(() => _bucket = entry.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
              child: SizedBox(
                height: 36,
                child: TextField(
                  key: const Key('crop-search-input'),
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '품종·농가·지역·육묘장·메모 검색',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  ),
                ),
              ),
            ),
          ],

          const Divider(height: 1, color: kHangyeolDivider),

          // 메인 뷰 영역 (타임라인 / 캘린더 / 리스트)
          Expanded(
            child: switch (_viewMode) {
              CropViewMode.timeline => CropTimelineView(
                  rows: rows,
                  seasonYear: _selectedYear,
                  now: _today,
                  onToggleLot: (lotId) => setState(() {
                    if (_collapsedLots.contains(lotId)) {
                      _collapsedLots.remove(lotId);
                    } else {
                      _collapsedLots.add(lotId);
                    }
                  }),
                  onTapItem: _openDetail,
                ),
              CropViewMode.calendar => CropCalendarView(
                  items: filtered,
                  byId: _byId,
                  seasonYear: _selectedYear,
                  now: _today,
                  onTapItem: _openDetail,
                  onMonthChanged: (m) => _calendarMonth = m,
                ),
              CropViewMode.list => _listView(rows),
            },
          ),
        ],
      ),
    );
  }
}
