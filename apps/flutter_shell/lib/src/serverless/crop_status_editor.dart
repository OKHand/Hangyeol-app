import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../ui/hangyeol_theme.dart';
import 'client.dart';
import 'crop_status_models.dart';
import 'crop_status_print.dart';
import 'photo_repository.dart';

const _uuid = Uuid();

class CropDatePickResult {
  const CropDatePickResult({this.span, this.cleared = false});
  final CropDateSpan? span;
  final bool cleared;
}

/// 정확한 날짜·초/중/하순·기간·예정 문구를 빠르게 고르는 유연 날짜 선택 시트.
Future<CropDatePickResult?> showCropDatePickerSheet(
  BuildContext context, {
  required String title,
  required int defaultYear,
  CropDateSpan? initial,
}) {
  return showModalBottomSheet<CropDatePickResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _CropDatePickerSheet(
      title: title,
      defaultYear: defaultYear,
      initial: initial,
    ),
  );
}

class _CropDatePickerSheet extends StatefulWidget {
  const _CropDatePickerSheet({required this.title, required this.defaultYear, this.initial});
  final String title;
  final int defaultYear;
  final CropDateSpan? initial;

  @override
  State<_CropDatePickerSheet> createState() => _CropDatePickerSheetState();
}

class _CropDatePickerSheetState extends State<_CropDatePickerSheet> {
  // 0: 정확한 날짜, 1: 초/중/하순·월, 2: 기간, 3: 미정/예정 문구
  late int _mode;
  late DateTime _exactDate;
  late DateTime _rangeStart;
  late DateTime _rangeEnd;
  late int _partYear;
  late int _partMonth;
  late String _partType; // early_month | mid_month | late_month | month
  late bool _planned;
  final _labelCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    final now = cropDateOnly(DateTime.now());
    final fallback = now.year == widget.defaultYear ? now : DateTime(widget.defaultYear, now.month, now.day.clamp(1, 28));
    _planned = init?.planned ?? false;
    _exactDate = init?.startDate ?? fallback;
    _rangeStart = init?.startDate ?? fallback;
    _rangeEnd = init?.endDate ?? _rangeStart.add(const Duration(days: 5));
    _partYear = init?.startDate?.year ?? widget.defaultYear;
    _partMonth = init?.startDate?.month ?? now.month;
    _partType = ['early_month', 'mid_month', 'late_month', 'month'].contains(init?.precision)
        ? init!.precision
        : 'early_month';
    _labelCtrl.text = init?.label ?? '';
    if (init == null || init.precision == 'exact') {
      _mode = 0;
    } else if (['early_month', 'mid_month', 'late_month', 'month'].contains(init.precision)) {
      _mode = 1;
    } else if (init.precision == 'range') {
      _mode = 2;
    } else {
      _mode = 3;
    }
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCalendar({required DateTime current, required ValueChanged<DateTime> onPicked}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2035, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => onPicked(cropDateOnly(picked)));
    }
  }

  void _confirm() {
    final customLabel = _labelCtrl.text.trim();
    CropDateSpan span;
    if (_mode == 0) {
      span = CropDateSpan.exact(_exactDate, label: customLabel.isEmpty ? null : customLabel, planned: _planned);
    } else if (_mode == 1) {
      span = CropDateSpan.monthPart(_partYear, _partMonth, _partType, planned: _planned, label: customLabel.isEmpty ? null : customLabel);
    } else if (_mode == 2) {
      span = CropDateSpan.range(_rangeStart, _rangeEnd, label: customLabel.isEmpty ? null : customLabel, planned: _planned);
    } else {
      span = CropDateSpan.tbd(customLabel.isEmpty ? '예정' : customLabel, planned: _planned);
    }
    Navigator.pop(context, CropDatePickResult(span: span));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final sysBottom = mq.viewPadding.bottom > mq.padding.bottom ? mq.viewPadding.bottom : mq.padding.bottom;
    final bottomPad = mq.viewInsets.bottom > 0 ? mq.viewInsets.bottom + 16 : sysBottom + 24;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, bottomPad),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kHangyeolInk)),
                ),
                if (widget.initial != null)
                  TextButton(
                    key: const Key('crop-date-clear'),
                    onPressed: () => Navigator.pop(context, const CropDatePickResult(cleared: true)),
                    child: Text('지우기', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (idx, name) in const ['정확한 날짜', '초·중·하순', '기간(시작~종료)', '미정·예정'].indexed)
                  hangyeolChoicePill(
                    key: Key('crop-date-mode-$idx'),
                    label: name,
                    selected: _mode == idx,
                    onSelected: (_) => setState(() {
                      _mode = idx;
                      if (idx == 3 && !_planned) _planned = true;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_mode == 0) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('crop-date-pick-exact'),
                      onPressed: () => _pickCalendar(
                        current: _exactDate,
                        onPicked: (d) {
                          _exactDate = d;
                          _labelCtrl.clear();
                        },
                      ),
                      icon: const Icon(Icons.calendar_today_outlined, size: 17),
                      label: Text('${_exactDate.year}-${_exactDate.month.toString().padLeft(2, '0')}-${_exactDate.day.toString().padLeft(2, '0')}'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () => setState(() {
                      _exactDate = cropDateOnly(DateTime.now());
                      _labelCtrl.clear();
                    }),
                    child: const Text('오늘'),
                  ),
                ],
              ),
            ] else if (_mode == 1) ...[
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _partYear,
                      decoration: const InputDecoration(labelText: '연도'),
                      items: [for (var y = widget.defaultYear - 1; y <= widget.defaultYear + 2; y++) DropdownMenuItem(value: y, child: Text('$y년'))],
                      onChanged: (v) {
                        if (v != null) setState(() => _partYear = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _partMonth,
                      decoration: const InputDecoration(labelText: '월'),
                      items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text('$m월'))],
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            _partMonth = v;
                            _labelCtrl.clear();
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in const [
                    ('early_month', '초순 (1~10일)'),
                    ('mid_month', '중순 (11~20일)'),
                    ('late_month', '하순 (21~말일)'),
                    ('month', '월 전체'),
                  ])
                    hangyeolChoicePill(
                      label: entry.$2,
                      selected: _partType == entry.$1,
                      onSelected: (_) => setState(() {
                        _partType = entry.$1;
                        _labelCtrl.clear();
                      }),
                    ),
                ],
              ),
            ] else if (_mode == 2) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickCalendar(
                        current: _rangeStart,
                        onPicked: (d) {
                          _rangeStart = d;
                          if (_rangeEnd.isBefore(d)) _rangeEnd = d;
                          _labelCtrl.clear();
                        },
                      ),
                      child: Text('시작: ${formatIsoDate(_rangeStart)}'),
                    ),
                  ),
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('~')),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickCalendar(
                        current: _rangeEnd,
                        onPicked: (d) {
                          _rangeEnd = d.isBefore(_rangeStart) ? _rangeStart : d;
                          _labelCtrl.clear();
                        },
                      ),
                      child: Text('종료: ${formatIsoDate(_rangeEnd)}'),
                    ),
                  ),
                ],
              ),
            ] else ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in const ['출고 예정', '정식 예정', '내년 예정', '정식(일자미상)', '수확 예정'])
                    ActionChip(
                      label: Text(preset),
                      onPressed: () => setState(() {
                        _labelCtrl.text = preset;
                        _planned = preset.contains('예정');
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: _labelCtrl,
              maxLength: 40,
              decoration: const InputDecoration(
                labelText: '표시 문구 (비우면 자동 생성)',
                hintText: '예: 9월초, 8/14 하우스직파, 내년 예정',
                counterText: '',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('예정 일정으로 표시 (타임라인에 점선 표시)', style: TextStyle(fontSize: 13)),
              value: _planned,
              onChanged: (v) => setState(() => _planned = v),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('취소'))),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const Key('crop-date-confirm'),
                    onPressed: _confirm,
                    child: const Text('적용'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 작황현황 상세 바텀시트: 날짜 원터치 수정, 평가 칩 즉시 변경, 메모 편집, 연결 작황사진 조회/업로드.
class CropStatusDetailSheet extends StatefulWidget {
  const CropStatusDetailSheet({
    super.key,
    required this.item,
    this.parent,
    required this.children,
    required this.client,
    required this.photoRepository,
    required this.email,
    required this.canCreate,
    required this.canManage,
    required this.suggestions,
    required this.onAuthError,
    required this.onItemUpdated,
    required this.onItemDeleted,
    required this.onAddChildPlot,
    required this.onOpenPhoto,
    required this.onUploadPhotoForItem,
    required this.onOpenAllPhotosForItem,
    this.onSelectItem,
    this.printDispatcher,
    this.now,
  });

  final CropStatusItem item;
  final CropStatusItem? parent;
  final List<CropStatusItem> children;
  final AppsScriptPlatformClient client;
  final PhotoRepository photoRepository;
  final String email;
  final bool canCreate;
  final bool canManage;
  final Map<String, List<String>> suggestions;
  final Future<void> Function(Object) onAuthError;
  final ValueChanged<CropStatusItem> onItemUpdated;
  final ValueChanged<String> onItemDeleted;
  final ValueChanged<CropStatusItem> onAddChildPlot;
  final Future<void> Function(Map<String, dynamic> photo) onOpenPhoto;
  final Future<bool> Function(CropStatusItem item) onUploadPhotoForItem;
  final ValueChanged<CropStatusItem> onOpenAllPhotosForItem;
  final ValueChanged<CropStatusItem>? onSelectItem;
  final CropPrintDispatcher? printDispatcher;
  final DateTime? now;

  @override
  State<CropStatusDetailSheet> createState() => _CropStatusDetailSheetState();
}

class _CropStatusDetailSheetState extends State<CropStatusDetailSheet> {
  late CropStatusItem _item;
  bool _saving = false;
  String _error = '';
  bool _loadingPhotos = true;
  List<Map<String, dynamic>> _photos = [];

  bool get _canEdit => _item.canEdit(email: widget.email, canCreate: widget.canCreate, canManage: widget.canManage);

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _loadLinkedPhotos();
  }

  Future<void> _loadLinkedPhotos({bool force = false}) async {
    setState(() => _loadingPhotos = true);
    try {
      final result = await widget.client.call('photos.list', params: {
        'cropStatusId': _item.id,
        'cropStatusFallback': {
          'farm': _item.photoTargetFarm,
          'crop': _item.crop,
          'variety': _item.variety,
        },
        if (force) 'refresh': true,
      });
      if (!mounted) return;
      setState(() {
        _photos = List<Map<String, dynamic>>.from(result['photos'] as List? ?? const []);
        _loadingPhotos = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loadingPhotos = false);
      if (e is PlatformAuthFailure && const {'AUTH_REQUIRED', 'SESSION_EXPIRED', 'ACCESS_DENIED', 'IDENTITY_CHANGED'}.contains(e.code)) {
        await widget.onAuthError(e);
      }
    }
  }

  Future<void> _savePatched(CropStatusItem next) async {
    if (_saving || !_canEdit) return;
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final res = await widget.client.call('cropStatus.upsert', params: next.toUpsertParams(operationId: _uuid.v4()));
      final saved = CropStatusItem.fromJson(Map<String, dynamic>.from(res['item'] as Map));
      if (!mounted) return;
      setState(() => _item = saved);
      widget.onItemUpdated(saved);
    } catch (e) {
      await widget.onAuthError(e);
      if (mounted) {
        setState(() => _error = e is PlatformAuthFailure ? e.message : '저장하지 못했습니다. 다시 시도해 주세요.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printSingle() async {
    final now = cropDateOnly(widget.now ?? DateTime.now());
    final html = buildSingleCropPrintHtml(
      item: _item,
      parent: widget.parent,
      children: widget.children,
      now: now,
      includeAutoPrintScript: !Platform.isAndroid,
    );
    try {
      final ok = await printCropStatusHtml(
        title: '작황현황 상세 - ${_item.displayTitle}',
        html: html,
        landscape: false,
        dispatcher: widget.printDispatcher,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _error = '인쇄 창을 열지 못했습니다.');
      } else if (!Platform.isAndroid && widget.printDispatcher == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('브라우저 인쇄 창을 열었습니다. 프린터 또는 PDF 저장을 선택해 주세요.')),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = '인쇄를 실행하지 못했습니다: $e');
    }
  }

  Future<void> _quickEditDate(String slotKey, String title, CropDateSpan? current) async {
    if (!_canEdit || _saving) return;
    final picked = await showCropDatePickerSheet(context, title: title, defaultYear: _item.seasonYear, initial: current);
    if (picked == null || !mounted) return;
    CropStatusItem next;
    switch (slotKey) {
      case 'ship':
        next = picked.cleared ? _item.copyWith(clearShipDate: true) : _item.copyWith(shipDate: picked.span);
        break;
      case 'sow':
        next = picked.cleared ? _item.copyWith(clearSowDate: true) : _item.copyWith(sowDate: picked.span);
        break;
      case 'seedlingShip':
        next = picked.cleared
            ? _item.copyWith(clearSeedlingShipDate: true)
            : _item.copyWith(seedlingShipDate: picked.span);
        break;
      case 'transplant':
        next = picked.cleared ? _item.copyWith(clearTransplantDate: true) : _item.copyWith(transplantDate: picked.span);
        break;
      case 'harvest':
        next = picked.cleared ? _item.copyWith(clearHarvestDate: true) : _item.copyWith(harvestDate: picked.span);
        break;
      case 'harvestEnd':
        next = picked.cleared ? _item.copyWith(clearHarvestEndDate: true) : _item.copyWith(harvestEndDate: picked.span);
        break;
      case 'etc':
        next = picked.cleared ? _item.copyWith(clearEtcDate: true) : _item.copyWith(etcDate: picked.span);
        break;
      default:
        next = picked.cleared ? _item.copyWith(clearNextCheckDate: true) : _item.copyWith(nextCheckDate: picked.span);
        break;
    }
    await _savePatched(next);
  }

  Future<void> _quickEditMemo() async {
    if (!_canEdit || _saving) return;
    final memoCtrl = TextEditingController(text: _item.memo);
    final todoCtrl = TextEditingController(text: _item.todoMemo);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('메모 · 할 일 빠른 수정'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('quick-memo-input'),
                controller: memoCtrl,
                maxLines: 5,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: '작황 메모 (대비종 비교·생육 특징 등)'),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('quick-todo-input'),
                controller: todoCtrl,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(labelText: '다음 할 일 / 확인 사항'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          FilledButton(key: const Key('quick-memo-save'), onPressed: () => Navigator.pop(ctx, true), child: const Text('저장')),
        ],
      ),
    );
    final memoText = memoCtrl.text.trim();
    final todoText = todoCtrl.text.trim();
    memoCtrl.dispose();
    todoCtrl.dispose();
    if (ok == true && mounted) {
      await _savePatched(_item.copyWith(memo: memoText, todoMemo: todoText));
    }
  }

  Future<void> _openFullEdit() async {
    if (!_canEdit || _saving) return;
    final updated = await Navigator.of(context).push<CropStatusItem>(
      MaterialPageRoute(
        builder: (_) => CropStatusFormPage(
          client: widget.client,
          initial: _item,
          suggestions: widget.suggestions,
          onAuthError: widget.onAuthError,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _item = updated);
      widget.onItemUpdated(updated);
    }
  }

  Future<void> _delete() async {
    if (!_canEdit || _saving) return;
    var cascade = false;
    final hasChildren = _item.isLot && widget.children.isNotEmpty;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('작황현황 삭제'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('「${_item.displayTitle}」 기록을 삭제할까요?'),
              if (hasChildren) ...[
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: cascade,
                  onChanged: (v) => setDlg(() => cascade = v ?? false),
                  title: Text('하위 농가 ${widget.children.length}건도 함께 삭제', style: const TextStyle(fontSize: 13)),
                  subtitle: const Text('체크하지 않으면 하위 농가 건은 단독 기록으로 유지됩니다.', style: TextStyle(fontSize: 11.5)),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(
              key: const Key('crop-delete-confirm'),
              style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('삭제'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      await widget.client.call('cropStatus.delete', params: {
        'id': _item.id,
        'expectedVersion': _item.version,
        if (cascade) 'cascade': true,
      });
      if (!mounted) return;
      widget.onItemDeleted(_item.id);
      Navigator.pop(context);
    } catch (e) {
      await widget.onAuthError(e);
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is PlatformAuthFailure ? e.message : '삭제하지 못했습니다.';
        });
      }
    }
  }

  Widget _dateTile({
    required String slotKey,
    required String label,
    required Color color,
    required CropDateSpan? ownSpan,
    CropDateSpan? inheritedSpan,
  }) {
    final active = ownSpan ?? inheritedSpan;
    final isInherited = ownSpan == null && inheritedSpan != null;
    return InkWell(
      key: Key('detail-date-$slotKey'),
      onTap: _canEdit ? () => _quickEditDate(slotKey, '$label 일정 설정', ownSpan) : null,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 106,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active != null ? color.withValues(alpha: isInherited ? 0.06 : 0.12) : kHangyeolSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active != null ? color.withValues(alpha: isInherited ? 0.35 : 0.7) : kHangyeolBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Expanded(child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color))),
                if (_canEdit) Icon(Icons.edit_outlined, size: 12, color: color.withValues(alpha: 0.7)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              active != null ? active.displayLabel : '미입력',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active != null ? FontWeight.w700 : FontWeight.w400,
                color: active != null ? kHangyeolInk : kHangyeolSubtle,
              ),
            ),
            if (isInherited)
              const Text('묶음 일정 참고', style: TextStyle(fontSize: 9.5, color: kHangyeolSubtle))
            else if (active?.planned == true)
              Text('예정', style: TextStyle(fontSize: 9.5, color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).viewPadding.bottom + 36;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.80,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: kHangyeolBorder, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          // 제목 헤더
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _smallBadge(_item.isLot ? '출고 묶음' : _item.category, kHangyeolTint, kHangyeolPrimary),
                        _smallBadge('${_item.seasonYear}년', kHangyeolSurface, kHangyeolMuted),
                        _smallBadge(_item.stage, kHangyeolSurface, kHangyeolInk),
                        if (_item.isSeedSample) _smallBadge('2026 초기 샘플', const Color(0xfffef3c7), const Color(0xff92400e)),
                        if (!_canEdit) _smallBadge('열람 전용', const Color(0xfff1f5f9), const Color(0xff475569)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _item.displayTitle,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: kHangyeolInk),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_item.shortCropVariety}${_item.quantityText.isNotEmpty ? ' · ${_item.quantityText}' : ''}${_item.cultivationType.isNotEmpty ? ' · ${_item.cultivationType}' : ''}',
                      style: const TextStyle(fontSize: 13, color: kHangyeolMuted),
                    ),
                    if (_item.controlVariety.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('대비종: ${_item.controlVariety}', style: const TextStyle(fontSize: 12, color: kHangyeolPrimary, fontWeight: FontWeight.w600)),
                      ),
                    if (widget.parent != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: InkWell(
                          onTap: widget.onSelectItem == null ? null : () => widget.onSelectItem!(widget.parent!),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.subdirectory_arrow_right, size: 14, color: kHangyeolPrimary),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  '상위 묶음: ${widget.parent!.rowHeadline()}',
                                  style: const TextStyle(fontSize: 12, color: kHangyeolPrimary, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('detail-print'),
                tooltip: '이 작황 인쇄',
                onPressed: _saving ? null : _printSingle,
                icon: const Icon(Icons.print_outlined),
              ),
              if (_canEdit) ...[
                IconButton(
                  key: const Key('detail-full-edit'),
                  tooltip: '전체 정보 수정',
                  onPressed: _saving ? null : _openFullEdit,
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  key: const Key('detail-delete'),
                  tooltip: '삭제',
                  onPressed: _saving ? null : _delete,
                  icon: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
          if (_saving) const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator(minHeight: 2)),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12.5)),
            ),
          const SizedBox(height: 14),

          // 1. 생육 단계별 일정 (빨·주·노·초·파·남·보 7색 원터치 수정)
          Row(
            children: [
              const Text('단계별 일정', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk)),
              const SizedBox(width: 6),
              if (_canEdit) const Text('탭하여 바로 수정', style: TextStyle(fontSize: 11.5, color: kHangyeolSubtle)),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _dateTile(slotKey: 'ship', label: '출고', color: kStageShipColor, ownSpan: _item.shipDate, inheritedSpan: widget.parent?.shipDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'sow', label: '파종·직파', color: kStageSowColor, ownSpan: _item.sowDate, inheritedSpan: widget.parent?.sowDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'seedlingShip', label: '모종出', color: kStageSeedlingShipColor, ownSpan: _item.seedlingShipDate, inheritedSpan: widget.parent?.seedlingShipDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'transplant', label: '정식', color: kStageTransplantColor, ownSpan: _item.transplantDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'harvest', label: '수확(시작)', color: kStageHarvestColor, ownSpan: _item.harvestDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'harvestEnd', label: '수확完', color: kStageHarvestEndColor, ownSpan: _item.harvestEndDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'check', label: '다음 확인', color: kStageCheckColor, ownSpan: _item.nextCheckDate),
                const SizedBox(width: 8),
                _dateTile(slotKey: 'etc', label: '기타', color: kStageEtcColor, ownSpan: _item.etcDate),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 2. 평가 태그 (원터치 전환)
          const Text('작황 평가', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final outcome in kCropOutcomes)
                ChoiceChip(
                  key: Key('detail-outcome-$outcome'),
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  selected: _item.outcome == outcome,
                  selectedColor: outcomeChipFg(outcome),
                  backgroundColor: outcomeChipBg(outcome),
                  side: BorderSide(color: outcomeChipFg(outcome).withValues(alpha: 0.3)),
                  label: Text(
                    outcome,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _item.outcome == outcome ? Colors.white : outcomeChipFg(outcome),
                    ),
                  ),
                  onSelected: !_canEdit || _saving
                      ? null
                      : (_) {
                          if (_item.outcome != outcome) {
                            _savePatched(_item.copyWith(outcome: outcome));
                          }
                        },
                ),
            ],
          ),
          const SizedBox(height: 14),

          // 3. 메모 & 할 일 카드
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: kHangyeolSurface, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('작황 메모 · 할 일', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk))),
                    if (_canEdit)
                      TextButton.icon(
                        key: const Key('detail-quick-memo'),
                        onPressed: _saving ? null : _quickEditMemo,
                        icon: const Icon(Icons.edit_note, size: 17),
                        label: const Text('메모 수정'),
                      ),
                  ],
                ),
                if (_item.todoMemo.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xfffef3c7), borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        const Icon(Icons.flag_outlined, size: 15, color: Color(0xff92400e)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _item.todoMemo,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xff92400e)),
                          ),
                        ),
                      ],
                    ),
                  ),
                Text(
                  _item.memo.isEmpty ? '등록된 메모가 없습니다.' : _item.memo,
                  style: TextStyle(fontSize: 13, height: 1.45, color: _item.memo.isEmpty ? kHangyeolSubtle : kHangyeolInk),
                ),
                if (_item.sourceName.isNotEmpty || _item.region.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    [
                      if (_item.sourceName.isNotEmpty) '출고처: ${_item.sourceName}',
                      if (_item.region.isNotEmpty) '지역: ${_item.region}',
                      if (_item.createdBy.isNotEmpty) '작성자: ${_item.createdBy}',
                    ].join(' · '),
                    style: const TextStyle(fontSize: 11, color: kHangyeolSubtle),
                  ),
                ],
              ],
            ),
          ),

          // 4. 상위 묶음일 때 하위 농가 배분 목록 (누르면 농가 상세 바로 이동) & 추가 버튼
          if (_item.isLot) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '배분된 농가 (${widget.children.length}건)',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                  ),
                ),
                if (widget.canCreate)
                  FilledButton.tonalIcon(
                    key: const Key('detail-add-child'),
                    onPressed: () {
                      Navigator.pop(context);
                      widget.onAddChildPlot(_item);
                    },
                    icon: const Icon(Icons.person_add_alt_1, size: 16),
                    label: const Text('농가 배분 추가'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (widget.children.isEmpty)
              const Text('아직 배분된 농가가 없습니다.', style: TextStyle(fontSize: 12.5, color: kHangyeolMuted))
            else
              for (final child in widget.children)
                InkWell(
                  key: Key('detail-child-${child.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: widget.onSelectItem == null ? null : () => widget.onSelectItem!(child),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: kHangyeolCanvas,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kHangyeolDivider),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${child.displayTitle}${child.variety != _item.variety && child.variety.isNotEmpty ? ' · ${child.variety}' : ''}${child.quantityText.isNotEmpty ? ' (${child.quantityText})' : ''}',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                              ),
                            ),
                            if (child.transplantDate != null)
                              Text(
                                '정식 ${child.transplantDate!.displayLabel}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: kStageTransplantColor),
                              ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right, size: 16, color: kHangyeolSubtle),
                          ],
                        ),
                        if (child.memo.isNotEmpty || child.outcome != '진행중')
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              [
                                if (child.outcome != '진행중') '[${child.outcome}]',
                                if (child.memo.isNotEmpty) child.memo.split('\n').first,
                              ].join(' '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: kHangyeolMuted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
          ],

          // 5. 연결된 작황 사진 섹션 (양방향 연동)
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  '연결된 작황 사진 (${_photos.length}장)',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: kHangyeolInk),
                ),
              ),
              if (widget.canCreate)
                FilledButton.icon(
                  key: const Key('detail-upload-photo'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  ),
                  onPressed: () async {
                    final uploaded = await widget.onUploadPhotoForItem(_item);
                    if (uploaded && mounted) {
                      await _loadLinkedPhotos(force: true);
                    }
                  },
                  icon: const Icon(Icons.add_a_photo_outlined, size: 15),
                  label: const Text('사진 올리기', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loadingPhotos)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else if (_photos.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: kHangyeolSurface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.photo_library_outlined, size: 18, color: kHangyeolSubtle),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text('연결된 작황 사진이 없습니다. 위 버튼으로 바로 올려 연동할 수 있습니다.', style: TextStyle(fontSize: 12, color: kHangyeolMuted)),
                  ),
                ],
              ),
            )
          else ...[
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final photo = _photos[index];
                  return InkWell(
                    key: Key('linked-photo-${photo['id']}'),
                    onTap: () => widget.onOpenPhoto(photo),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 86,
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: _LinkedPhotoThumb(repository: widget.photoRepository, photo: photo),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${photo['date'] ?? ''}'.isEmpty ? '촬영일 미상' : '${photo['date']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: kHangyeolMuted),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onOpenAllPhotosForItem(_item);
                },
                child: const Text('작황 사진 탭에서 보기 →'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _smallBadge(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
      );
}

class _LinkedPhotoThumb extends StatefulWidget {
  const _LinkedPhotoThumb({required this.repository, required this.photo});
  final PhotoRepository repository;
  final Map<String, dynamic> photo;

  @override
  State<_LinkedPhotoThumb> createState() => _LinkedPhotoThumbState();
}

class _LinkedPhotoThumbState extends State<_LinkedPhotoThumb> {
  late final Future<Uint8List?> _future = widget.repository.thumbnail(widget.photo);

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.data != null) {
            return Image.memory(snapshot.data!, fit: BoxFit.cover, width: 86, height: 68, cacheWidth: 160);
          }
          return Container(
            width: 86,
            height: 68,
            color: kHangyeolSurface,
            alignment: Alignment.center,
            child: snapshot.connectionState == ConnectionState.waiting
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8))
                : const Icon(Icons.photo_outlined, size: 20, color: kHangyeolSubtle),
          );
        },
      );
}

/// 신규 작황 등록 및 전체 필드 편집 화면.
class CropStatusFormPage extends StatefulWidget {
  const CropStatusFormPage({
    super.key,
    required this.client,
    this.initial,
    this.prefillParent,
    this.defaultYear,
    required this.suggestions,
    required this.onAuthError,
  });

  final AppsScriptPlatformClient client;
  final CropStatusItem? initial;
  final CropStatusItem? prefillParent;
  final int? defaultYear;
  final Map<String, List<String>> suggestions;
  final Future<void> Function(Object) onAuthError;

  @override
  State<CropStatusFormPage> createState() => _CropStatusFormPageState();
}

class _CropStatusFormPageState extends State<CropStatusFormPage> {
  final _form = GlobalKey<FormState>();
  late String _recordType;
  late String _category;
  late int _seasonYear;
  late String _stage;
  late String _outcome;
  late String _parentId;

  final _cropCtrl = TextEditingController();
  final _varietyCtrl = TextEditingController();
  final _controlCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  final _regionCtrl = TextEditingController();
  final _farmCtrl = TextEditingController();
  final _cultivationCtrl = TextEditingController();
  final _quantityCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  final _todoCtrl = TextEditingController();

  CropDateSpan? _shipDate;
  CropDateSpan? _sowDate;
  CropDateSpan? _seedlingShipDate;
  CropDateSpan? _transplantDate;
  CropDateSpan? _harvestDate;
  CropDateSpan? _harvestEndDate;
  CropDateSpan? _nextCheckDate;
  CropDateSpan? _etcDate;

  bool _saving = false;
  String _error = '';

  bool get _isEdit => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    final parent = widget.prefillParent;
    _recordType = init?.recordType ?? 'plot';
    _category = init?.category ?? parent?.category ?? '시교';
    _seasonYear = init?.seasonYear ?? parent?.seasonYear ?? widget.defaultYear ?? DateTime.now().year;
    _stage = init?.stage ?? '예정';
    _outcome = init?.outcome ?? '진행중';
    _parentId = init?.parentId ?? parent?.id ?? '';

    _cropCtrl.text = init?.crop ?? parent?.crop ?? '';
    _varietyCtrl.text = init?.variety ?? parent?.variety ?? '';
    _controlCtrl.text = init?.controlVariety ?? '';
    _sourceCtrl.text = init?.sourceName ?? parent?.sourceName ?? '';
    _regionCtrl.text = init?.region ?? parent?.region ?? '';
    _farmCtrl.text = init?.farmName ?? '';
    _cultivationCtrl.text = init?.cultivationType ?? '';
    _quantityCtrl.text = init?.quantityText ?? '';
    _memoCtrl.text = init?.memo ?? '';
    _todoCtrl.text = init?.todoMemo ?? '';

    _shipDate = init?.shipDate;
    _sowDate = init?.sowDate;
    _seedlingShipDate = init?.seedlingShipDate;
    _transplantDate = init?.transplantDate;
    _harvestDate = init?.harvestDate;
    _harvestEndDate = init?.harvestEndDate;
    _nextCheckDate = init?.nextCheckDate;
    _etcDate = init?.etcDate;
  }

  @override
  void dispose() {
    for (final c in [
      _cropCtrl,
      _varietyCtrl,
      _controlCtrl,
      _sourceCtrl,
      _regionCtrl,
      _farmCtrl,
      _cultivationCtrl,
      _quantityCtrl,
      _memoCtrl,
      _todoCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickSlot(String title, CropDateSpan? current, ValueChanged<CropDateSpan?> apply) async {
    final res = await showCropDatePickerSheet(context, title: title, defaultYear: _seasonYear, initial: current);
    if (res == null || !mounted) return;
    setState(() {
      apply(res.cleared ? null : res.span);
      // 일정에 맞춰 단계 자동 추론
      if (_harvestEndDate != null && !_harvestEndDate!.planned) {
        _stage = '수확완료';
      } else if (_harvestDate != null && !_harvestDate!.planned) {
        _stage = '수확중';
      } else if (_transplantDate != null && !_transplantDate!.planned) {
        _stage = '재배중';
      } else if ((_seedlingShipDate != null && !_seedlingShipDate!.planned) || (_sowDate != null && !_sowDate!.planned)) {
        _stage = '육묘중';
      } else if (_shipDate != null && !_shipDate!.planned) {
        _stage = '출고';
      }
    });
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final draft = CropStatusItem(
        id: widget.initial?.id ?? '',
        parentId: _recordType == 'lot' ? '' : _parentId,
        recordType: _recordType,
        seasonYear: _seasonYear,
        category: _category,
        crop: _cropCtrl.text.trim(),
        variety: _varietyCtrl.text.trim(),
        controlVariety: _controlCtrl.text.trim(),
        sourceName: _sourceCtrl.text.trim(),
        region: _regionCtrl.text.trim(),
        farmName: _farmCtrl.text.trim(),
        cultivationType: _cultivationCtrl.text.trim(),
        quantityText: _quantityCtrl.text.trim(),
        shipDate: _shipDate,
        sowDate: _sowDate,
        seedlingShipDate: _seedlingShipDate,
        transplantDate: _transplantDate,
        harvestDate: _harvestDate,
        harvestEndDate: _harvestEndDate,
        nextCheckDate: _nextCheckDate,
        etcDate: _etcDate,
        stage: _stage,
        outcome: _outcome,
        memo: _memoCtrl.text.trim(),
        todoMemo: _todoCtrl.text.trim(),
        version: widget.initial?.version ?? '',
      );
      final res = await widget.client.call('cropStatus.upsert', params: draft.toUpsertParams(operationId: _uuid.v4()));
      final saved = CropStatusItem.fromJson(Map<String, dynamic>.from(res['item'] as Map));
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      await widget.onAuthError(e);
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e is PlatformAuthFailure ? e.message : '저장하지 못했습니다. 다시 시도해 주세요.';
        });
      }
    }
  }

  Widget _dateButton(String keyName, String label, Color color, CropDateSpan? span, ValueChanged<CropDateSpan?> apply) =>
      OutlinedButton(
        key: Key('form-date-$keyName'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          side: BorderSide(color: span != null ? color : kHangyeolBorder),
          backgroundColor: span != null ? color.withValues(alpha: 0.08) : kHangyeolCanvas,
        ),
        onPressed: _saving ? null : () => _pickSlot('$label 일정', span, apply),
        child: Row(
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
            const Spacer(),
            Text(
              span?.displayLabel ?? '날짜 선택',
              style: TextStyle(fontSize: 13, color: span != null ? kHangyeolInk : kHangyeolSubtle),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.calendar_month_outlined, size: 16, color: kHangyeolMuted),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit
            ? '작황현황 수정'
            : widget.prefillParent != null
                ? '농가 배분 추가'
                : '새 작황현황 등록'),
        actions: [
          TextButton(
            key: const Key('crop-form-save'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '저장 중…' : '저장'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
            children: [
              if (_saving) const LinearProgressIndicator(minHeight: 2),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              if (widget.prefillParent != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kHangyeolTint, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    '상위 묶음: ${widget.prefillParent!.rowHeadline()}${widget.prefillParent!.quantityText.isNotEmpty ? ' (${widget.prefillParent!.quantityText})' : ''}',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: kHangyeolPrimary),
                  ),
                ),
              // 유형 + 구분 + 연도
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (widget.prefillParent == null) ...[
                    hangyeolChoicePill(
                      key: const Key('form-type-plot'),
                      label: '개별 농가',
                      selected: _recordType == 'plot',
                      onSelected: (_) => setState(() => _recordType = 'plot'),
                    ),
                    hangyeolChoicePill(
                      key: const Key('form-type-lot'),
                      label: '육묘·대리점 출고 묶음',
                      selected: _recordType == 'lot',
                      onSelected: (_) => setState(() => _recordType = 'lot'),
                    ),
                  ],
                  for (final cat in kCropCategories)
                    hangyeolChoicePill(
                      label: cat,
                      selected: _category == cat,
                      onSelected: (_) => setState(() => _category = cat),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('form-crop'),
                      controller: _cropCtrl,
                      decoration: const InputDecoration(labelText: '작물 *', hintText: '예: 방울토마토, 오이, 양파'),
                      validator: (v) => (v ?? '').trim().isEmpty ? '작물을 입력해 주세요.' : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      key: const Key('form-variety'),
                      controller: _varietyCtrl,
                      decoration: const InputDecoration(labelText: '품종', hintText: '예: 크런치, 410, 맘모스킹'),
                    ),
                  ),
                ],
              ),
              if ((widget.suggestions['crop'] ?? const []).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final c in widget.suggestions['crop']!.take(8))
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(c, style: const TextStyle(fontSize: 11.5)),
                          onPressed: () => setState(() => _cropCtrl.text = c),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('form-farm'),
                      controller: _farmCtrl,
                      decoration: InputDecoration(
                        labelText: _recordType == 'lot' ? '대표 농가 (선택)' : '농가명',
                        hintText: '예: 백승호',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      key: const Key('form-region'),
                      controller: _regionCtrl,
                      decoration: const InputDecoration(labelText: '지역', hintText: '예: 부여, 정읍, 서산'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('form-source'),
                      controller: _sourceCtrl,
                      decoration: const InputDecoration(labelText: '출고처 · 육묘장', hintText: '예: 평택한국표준육묘, 서산아그로'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      key: const Key('form-quantity'),
                      controller: _quantityCtrl,
                      decoration: const InputDecoration(labelText: '수량 · 규격', hintText: '예: 50주, 250립, 7캔, 200g'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _controlCtrl,
                      decoration: const InputDecoration(labelText: '대비종 (선택)', hintText: '예: 흑미, 오토킹'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _cultivationCtrl,
                      decoration: const InputDecoration(labelText: '작형 (선택)', hintText: '예: 노지, 하우스, 테이프직파'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('단계별 일정 (빨·주·노·초·파·남·보 / 정확한 날짜·초중하순·예정)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kHangyeolInk)),
              const SizedBox(height: 8),
              _dateButton('ship', '출고 / 종자공급', kStageShipColor, _shipDate, (v) => _shipDate = v),
              const SizedBox(height: 6),
              _dateButton('sow', '파종 / 직파', kStageSowColor, _sowDate, (v) => _sowDate = v),
              const SizedBox(height: 6),
              _dateButton('seedlingShip', '모종出', kStageSeedlingShipColor, _seedlingShipDate, (v) => _seedlingShipDate = v),
              const SizedBox(height: 6),
              _dateButton('transplant', '정식', kStageTransplantColor, _transplantDate, (v) => _transplantDate = v),
              const SizedBox(height: 6),
              _dateButton('harvest', '수확 (시작 · 기간)', kStageHarvestColor, _harvestDate, (v) => _harvestDate = v),
              const SizedBox(height: 6),
              _dateButton('harvestEnd', '수확完 (수확 종료)', kStageHarvestEndColor, _harvestEndDate, (v) => _harvestEndDate = v),
              const SizedBox(height: 6),
              _dateButton('check', '다음 방문·확인일', kStageCheckColor, _nextCheckDate, (v) => _nextCheckDate = v),
              const SizedBox(height: 6),
              _dateButton('etc', '기타 일정', kStageEtcColor, _etcDate, (v) => _etcDate = v),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _stage,
                      decoration: const InputDecoration(labelText: '현재 단계'),
                      items: kCropStages.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _stage = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _outcome,
                      decoration: const InputDecoration(labelText: '평가 상태'),
                      items: kCropOutcomes.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _outcome = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _todoCtrl,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(labelText: '다음 할 일 / 체크 메모', hintText: '예: 정식 일자 확인 필요, 차년 작황 재확인'),
              ),
              const SizedBox(height: 6),
              TextFormField(
                key: const Key('form-memo'),
                controller: _memoCtrl,
                maxLines: 4,
                maxLength: 2000,
                decoration: const InputDecoration(labelText: '작황 메모', hintText: '생육 상태, 대비종 비교, 병해, 농가 의견 등'),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('crop-form-submit'),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_isEdit ? '수정 내용 저장' : '작황현황 등록'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
