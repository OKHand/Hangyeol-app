import 'package:flutter/material.dart';
import '../ui/hangyeol_theme.dart';
import 'client.dart';
import 'crop_status_editor.dart';
import 'crop_status_models.dart';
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

  @override
  State<CropStatusPage> createState() => _CropStatusPageState();
}

class _CropStatusPageState extends State<CropStatusPage> {
  final _searchCtrl = TextEditingController();
  bool _loading = false;
  bool _ready = true;
  String _error = '';
  int _selectedYear = 2026;
  String _selectedCrop = '';
  String _query = '';
  CropTodoBucket _bucket = CropTodoBucket.all;
  CropViewMode _viewMode = CropViewMode.timeline;

  List<CropStatusItem> _items = [];
  Map<String, List<String>> _suggestions = {};
  int _seedBatchCount = 0;
  final _collapsedLots = <String>{};
  int _loadVersion = 0;

  DateTime get _today => cropDateOnly(widget.now ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _selectedYear = _today.year;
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

    int compareDates(CropStatusItem a, CropStatusItem b) {
      final da = a.transplantDate?.startDate ?? a.sowDate?.startDate ?? a.shipDate?.startDate ?? a.harvestDate?.startDate;
      final db = b.transplantDate?.startDate ?? b.sowDate?.startDate ?? b.shipDate?.startDate ?? b.harvestDate?.startDate;
      if (da != null && db != null) return da.compareTo(db);
      if (da != null) return -1;
      if (db != null) return 1;
      return a.displayTitle.compareTo(b.displayTitle);
    }

    roots.sort((a, b) {
      final c = a.crop.compareTo(b.crop);
      if (c != 0) return c;
      return compareDates(a, b);
    });

    final rows = <CropDisplayRow>[];
    for (final root in roots) {
      final kids = List<CropStatusItem>.from(childrenByLot[root.id] ?? const <CropStatusItem>[]);
      kids.sort(compareDates);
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
    final children = _items.where((c) => c.parentId == item.id).toList();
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
      ),
    );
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
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 72),
        itemCount: rows.length,
        itemBuilder: (context, index) {
          final row = rows[index];
          final item = row.item;
          final parent = row.parent;
          final tl = CropVisualTimeline.build(item, parent: parent, now: _today);
          return Container(
            key: Key('list-item-${item.id}'),
            margin: EdgeInsets.fromLTRB(row.depth > 0 ? 18 : 0, 3, 0, 3),
            decoration: BoxDecoration(
              color: item.isLot ? const Color(0xfff4f8f5) : kHangyeolCanvas,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: item.isLot ? kHangyeolChipBorder : kHangyeolDivider),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(13),
              onTap: () => _openDetail(item),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (item.isLot && row.childCount > 0)
                          InkWell(
                            onTap: () => setState(() {
                              if (_collapsedLots.contains(item.id)) {
                                _collapsedLots.remove(item.id);
                              } else {
                                _collapsedLots.add(item.id);
                              }
                            }),
                            child: Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Icon(row.expanded ? Icons.expand_more : Icons.chevron_right, size: 18, color: kHangyeolPrimary),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            '${item.displayTitle}  ·  ${item.shortCropVariety}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: outcomeChipBg(item.outcome),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            item.outcome,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: outcomeChipFg(item.outcome)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (tl.points.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final pt in tl.points)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: pt.color.withValues(alpha: pt.inherited ? 0.08 : 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${pt.stageLabel} ${pt.span.displayLabel}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: pt.inherited ? FontWeight.w500 : FontWeight.w700,
                                  color: pt.color,
                                ),
                              ),
                            ),
                        ],
                      ),
                    if (item.quantityText.isNotEmpty || item.cultivationType.isNotEmpty || item.controlVariety.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          [
                            if (item.quantityText.isNotEmpty) item.quantityText,
                            if (item.cultivationType.isNotEmpty) item.cultivationType,
                            if (item.controlVariety.isNotEmpty) '대비종: ${item.controlVariety}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted),
                        ),
                      ),
                    if (item.todoMemo.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '할 일: ${item.todoMemo}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xff92400e)),
                        ),
                      ),
                    if (item.memo.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          item.memo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: kHangyeolMuted, height: 1.35),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredItems;
    final rows = _buildDisplayRows(filtered);
    final crops = _availableCrops;

    return ColoredBox(
      color: kHangyeolCanvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 상단 툴바 1줄: 연도 + 등록/새로고침
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
            child: Row(
              children: [
                DropdownButtonHideUnderline(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(color: kHangyeolSurface, borderRadius: BorderRadius.circular(10)),
                    child: DropdownButton<int>(
                      key: const Key('crop-year-dropdown'),
                      isDense: true,
                      value: _availableYears.contains(_selectedYear) ? _selectedYear : _availableYears.first,
                      items: _availableYears
                          .map((y) => DropdownMenuItem(value: y, child: Text('$y년', style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _selectedYear = v);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${filtered.length}건',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kHangyeolMuted),
                ),
                const Spacer(),
                if (widget.canCreate)
                  FilledButton(
                    key: const Key('crop-add-new'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: const Size(0, 32),
                    ),
                    onPressed: _loading ? null : () => _openCreate(),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add, size: 15),
                        SizedBox(width: 3),
                        Text('작황 등록', style: TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: '작황현황 새로고침',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  onPressed: _loading ? null : () => _refresh(force: true),
                  icon: const Icon(Icons.refresh, size: 19),
                ),
              ],
            ),
          ),
          // 2줄: 타임라인 | 캘린더 | 리스트 1탭 전환 바
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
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
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _viewMode = entry.$1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: _viewMode == entry.$1 ? kHangyeolPrimary : kHangyeolSurface,
                            borderRadius: BorderRadius.circular(10),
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
          if (_loading) const LinearProgressIndicator(minHeight: 2),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12.5)),
            ),
          if (!_ready)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('최초 관리자가 설정에서 사진 저장소를 먼저 연결해 주세요.', style: TextStyle(color: kHangyeolMuted)),
            ),

          // 관리자용 2026 초기 샘플 일괄 삭제 안내 바
          if (widget.canManage && _seedBatchCount > 0)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xfffef3c7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 15, color: Color(0xff92400e)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '2026 초기 샘플 $_seedBatchCount건 등록됨',
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xff92400e)),
                    ),
                  ),
                  TextButton(
                    key: const Key('crop-clear-seed-batch'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                      minimumSize: const Size(0, 26),
                    ),
                    onPressed: _loading ? null : _clearSeedBatch,
                    child: const Text('샘플 일괄 삭제', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xffb45309))),
                  ),
                ],
              ),
            ),

          // 시기별 할 일 필터 칩 + 검색창
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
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
                      padding: const EdgeInsets.only(right: 6),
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

          // 검색 + 작물 칩
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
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
                if (crops.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: SizedBox(
                      height: 36,
                      child: DropdownButtonFormField<String>(
                        key: ValueKey('crop-filter-$_selectedCrop'),
                        initialValue: crops.contains(_selectedCrop) ? _selectedCrop : '',
                        isExpanded: true,
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                        ),
                        items: [
                          const DropdownMenuItem(value: '', child: Text('전체 작물', style: TextStyle(fontSize: 12.5))),
                          for (final c in crops) DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12.5))),
                        ],
                        onChanged: (v) => setState(() => _selectedCrop = v ?? ''),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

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
                ),
              CropViewMode.list => _listView(rows),
            },
          ),
        ],
      ),
    );
  }
}
