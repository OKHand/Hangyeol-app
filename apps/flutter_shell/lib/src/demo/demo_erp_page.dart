import 'package:flutter/material.dart';
import 'demo_erp.dart';
import 'erp_report_view.dart';
import '../ui/hangyeol_theme.dart';

const demoGreen = Color(0xff1e6247);
class DemoErpPage extends StatefulWidget {
  const DemoErpPage({super.key,this.loadReport,this.loadSuggestions,this.refreshSuggestions,this.now});
  final Future<DemoReport> Function(DemoQuery)? loadReport;
  final Future<Map<String,List<String>>> Function()? loadSuggestions;
  final Future<Map<String,List<String>>> Function()? refreshSuggestions;
  final DateTime Function()? now;
  bool get online => loadReport != null;
  @override
  State<DemoErpPage> createState() => _DemoErpPageState();
}
class _DemoErpPageState extends State<DemoErpPage> {
  final _fields = {for (final key in ['customer','div','item','sales','origin']) key: TextEditingController()};
  String _mode = '출고', _view = 'A', _stock = '규격별', _group = 'detail';
  DateTime? _start, _end;
  DemoReport? _result;
  String _condition = '', _error = '';
  bool _busy = false, _suggestionsBusy = false;
  Map<String,List<String>> _options = {};
  @override
  void initState() { super.initState(); if (widget.online) { _refreshSuggestions(); } }
  List<String> _suggestions(String field) => widget.online ? (_options[field] ?? []) : _query.suggestions(field);
  Future<void> _refreshSuggestions({bool force=false}) async {
    if (widget.loadSuggestions == null) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('기기에 포함된 최신 샘플 추천어입니다.'))); return; }
    setState(()=>_suggestionsBusy=true);
    try { final loader=force?(widget.refreshSuggestions??widget.loadSuggestions):widget.loadSuggestions; final values=await loader!(); if(mounted){setState(()=>_options=values);} }
    catch(error){if(mounted){setState(()=>_error=error.toString());}}
    finally{if(mounted){setState(()=>_suggestionsBusy=false);}}
  }
  @override
  void dispose() { for (final c in _fields.values) { c.dispose(); } super.dispose(); }
  DemoQuery get _query => DemoQuery(mode: _mode, customer: _fields['customer']!.text, div: _fields['div']!.text, item: _fields['item']!.text, sales: _fields['sales']!.text, origin: _fields['origin']!.text, start: _start, end: _end, view: _mode == '재고' ? _stock : _view, groupBy: _group);
  Future<void> _run() async {
    if(_busy){return;}
    if (_start != null && _end != null && _start!.isAfter(_end!)) {
      setState(() => _error = '시작일이 종료일보다 늦습니다. 날짜를 확인해 주세요.');
      return;
    }
    if (widget.online && const {'입고', '출고', '통합'}.contains(_mode)) {
      final hasCondition = _start != null || _end != null || _fields.values.any((c) => demoTokens(c.text).isNotEmpty);
      if (!hasCondition) {
        setState(() => _error = '최소 하나의 조회 조건을 입력하세요.');
        return;
      }
    }
    final query=_query;
    final requestedMode=_mode;
    final snapshotCondition=_mode == '재고' ? '재고 · $_stock' : '$_mode | ${_fields.entries.where((e)=>e.value.text.trim().isNotEmpty).map((e)=>e.value.text.trim()).join(" · ")} | ${_start==null?"전체":demoDay(_start!)} ~ ${_end==null?"전체":demoDay(_end!)}';
    setState(()=>_busy=true);
    FocusScope.of(context).unfocus();
    try {
      final report = widget.loadReport == null ? query.report() : await widget.loadReport!(query);
      if(!mounted||requestedMode!=_mode){return;}
      setState(() {
        _result = report; _error = '';
        _condition = report.title ?? snapshotCondition;
      });
    } catch (error) { if(mounted){setState(() => _error = error.toString().replaceFirst('Invalid argument(s): ', ''));} }
    finally { if(mounted){setState(()=>_busy=false);} }
  }
  void _reset() { setState(() { for (final c in _fields.values) { c.clear(); } _start = null; _end = null; _view = 'A'; _stock = '규격별'; _group = 'detail'; _error = ''; }); }
  Future<void> _date(bool start) async {
    final minDate = DateTime(2020);
    final maxDate = DateTime(2040);
    final fallback = widget.online
        ? (widget.now?.call() ?? DateTime.now())
        : DateTime(2026, 11, start ? 1 : 10);
    var initial = (start ? _start : _end) ?? fallback;
    if (initial.isBefore(minDate)) { initial = minDate; }
    if (initial.isAfter(maxDate)) { initial = maxDate; }
    final date = await showDatePicker(context: context, firstDate: minDate, lastDate: maxDate, initialDate: initial, helpText: start ? '시작일' : '종료일');
    if (date != null && mounted) { setState(() { if (start) { _start = date; } else { _end = date; } }); }
  }
  @override
  Widget build(BuildContext context) {
    final result = _result;
    if (result != null) { return _results(result); }
    return ColoredBox(
      color: kHangyeolCanvas,
      child: ListView(padding: const EdgeInsets.fromLTRB(12, 10, 12, 180), children: [
        const Text('ERP 조회', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kHangyeolInk, letterSpacing: -0.3)),
        if (!widget.online) ...[const SizedBox(height: 2), const Text('가상 원장 21건 · 체험 기준일 2026-11-10', style: TextStyle(fontSize: 12, color: kHangyeolMuted))],
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 4,
            runSpacing: 6,
            children: demoModes
                .map((mode) => hangyeolChoicePill(
                      label: mode,
                      selected: _mode == mode,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
                      visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                      onSelected: _busy ? null : (_) => setState(() { _mode = mode; _error = ''; }),
                    ))
                .toList(),
          ),
        ),
        const Divider(height: 18, color: kHangyeolDivider),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            if (_mode != '재고') ...[
              TextButton.icon(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
                onPressed: _suggestionsBusy ? null : () => _refreshSuggestions(force: true),
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text('추천어 갱신', style: TextStyle(fontSize: 12)),
              ),
              const SizedBox(width: 6),
            ],
            OutlinedButton(
              key: const Key('demo-reset'),
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
              onPressed: _busy ? null : _reset,
              child: const Text('초기화', style: TextStyle(fontSize: 13)),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FilledButton.icon(
                key: const Key('demo-query'),
                style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                onPressed: _busy ? null : _run,
                icon: const Icon(Icons.search, size: 17),
                label: Text(_busy ? '조회 중…' : '조회 확인', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 10),
          if (_mode != '재고') ...[
            const Text('거래처명', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kHangyeolInk)),
            const SizedBox(height: 4),
            DemoMultiField(fieldKey: 'customer', controller: _fields['customer']!, options: _suggestions('customer'), hint: '예: 가명A종묘, 가명C종묘', label: '거래처명'),
            const SizedBox(height: 10), const Text('날짜 범위', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kHangyeolInk)), const SizedBox(height: 5),
            Row(children: [Expanded(child: OutlinedButton(onPressed: () => _date(true), child: Text(_start == null ? '시작일 전체' : demoDay(_start!), style: const TextStyle(fontSize: 12)))), const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('~', style: TextStyle(color: kHangyeolMuted))), Expanded(child: OutlinedButton(onPressed: () => _date(false), child: Text(_end == null ? '종료일 전체' : demoDay(_end!), style: const TextStyle(fontSize: 12))))]),
            if (_start != null || _end != null) Align(alignment: Alignment.centerRight, child: TextButton(style: TextButton.styleFrom(visualDensity: VisualDensity.compact), onPressed: () => setState(() { _start = null; _end = null; }), child: const Text('기간 해제', style: TextStyle(fontSize: 12)))),
            ...[('div','구분','예: 매출, 반품'),('item','품목','예: 토마토, 고추'),('sales','판매품종명','예: 체험 루비'),('origin','원품종명','예: R-101')].map((f) => Padding(padding: const EdgeInsets.only(top: 8), child: DemoMultiField(fieldKey: f.$1, controller: _fields[f.$1]!, options: _suggestions(f.$1), label: f.$2, hint: f.$3))),
          ],
          if (_mode == '집계') ...[
            const SizedBox(height: 10), DropdownButtonFormField<String>(key: ValueKey('agg-$_view'), initialValue: _view, decoration: const InputDecoration(labelText: '조회 뷰 (표시 형식)'), isExpanded: true, items: const [DropdownMenuItem(value: 'A', child: Text('A. 선택 거래처 품목별 집계', style: TextStyle(fontSize: 13))),DropdownMenuItem(value: 'B', child: Text('B. 품목 중심 거래처별 집계', style: TextStyle(fontSize: 13))),DropdownMenuItem(value: 'C', child: Text('C. 거래처 중심 품목별 집계', style: TextStyle(fontSize: 13)))], onChanged: (v) => setState(() => _view = v!)),
          ],
          if (_mode == '재고') ...[
            DropdownButtonFormField<String>(key: ValueKey('stock-$_stock'), initialValue: _stock, decoration: const InputDecoration(labelText: '재고 조회 방식'), items: const [DropdownMenuItem(value: '규격별', child: Text('규격별 조회')),DropdownMenuItem(value: '총량', child: Text('총량 환산 조회'))], onChanged: (v) => setState(() => _stock = v!)), const SizedBox(height: 10),
            DropdownButtonFormField<String>(key: ValueKey('group-$_group'), initialValue: _group, decoration: const InputDecoration(labelText: '품종 묶음 기준'), items: const [DropdownMenuItem(value: 'detail', child: Text('판매품종 + 원품종')),DropdownMenuItem(value: 'origin', child: Text('원품종 기준 병합'))], onChanged: (v) => setState(() => _group = v!)),
          ],
        ]),
        if(!widget.online)...[const SizedBox(height: 12), const Text('빠른 체험', style: TextStyle(fontWeight: FontWeight.w700, color: kHangyeolInk)), const SizedBox(height: 4),
        Wrap(spacing: 6, runSpacing: 4, children: [ActionChip(label: const Text('가명A종묘 거래', style: TextStyle(color: kHangyeolInk, fontWeight: FontWeight.w600)), onPressed: () { _reset(); setState(() { _mode = '출고'; _fields['customer']!.text = '가명A종묘'; }); _run(); }),ActionChip(label: const Text('입금·반품 내역', style: TextStyle(color: kHangyeolInk, fontWeight: FontWeight.w600)), onPressed: () { _reset(); setState(() { _mode = '출고'; _fields['div']!.text = '입금, 반품'; }); _run(); }),ActionChip(label: const Text('품목별 수량 집계', style: TextStyle(color: kHangyeolInk, fontWeight: FontWeight.w600)), onPressed: () { _reset(); setState(() => _mode = '집계'); _run(); })]),
        ],
      ]),
    );
  }
  Widget _results(DemoReport report) => ErpReportView(
    key: ObjectKey(report), report: report, condition: _condition, online: widget.online,
    onBack: () => setState(() => _result = null),
    onRowTap: (row) => _detail(report, row),
  );
  void _detail(DemoReport report, List<String> row) => showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (context) => SafeArea(child: SizedBox(height: MediaQuery.sizeOf(context).height * .72, child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 48), children: [const Text('조회 내역 상세', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: kHangyeolInk)), const SizedBox(height: 10), ...report.columns.indexed.map((c) => ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(c.$2, style: const TextStyle(fontSize: 12, color: kHangyeolMuted)), subtitle: SelectableText(row[c.$1].isEmpty ? '—' : row[c.$1], style: const TextStyle(color: kHangyeolInk))))]))));
}
class DemoMultiField extends StatefulWidget {
  const DemoMultiField({super.key, required this.controller, required this.options, required this.label, required this.hint, required this.fieldKey});
  final TextEditingController controller;
  final List<String> options;
  final String label, hint, fieldKey;
  @override
  State<DemoMultiField> createState() => _DemoMultiFieldState();
}
class _DemoMultiFieldState extends State<DemoMultiField> {
  static final _commaSplitRe = RegExp('[,，]');
  static final _chosungOnlyRe = RegExp(r'^[ㄱ-ㅎ]+$');
  final _focus = FocusNode();
  String _typed = '';
  List<String>? _lastOptionsRef;
  List<DemoIndexedSuggestion> _indexed = const [];

  void _syncIndex() {
    if (identical(_lastOptionsRef, widget.options)) return;
    _lastOptionsRef = widget.options;
    _indexed = widget.options.map(DemoIndexedSuggestion.new).toList(growable: false);
  }

  @override
  void initState() {
    super.initState();
    _syncIndex();
  }

  @override
  void didUpdateWidget(covariant DemoMultiField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncIndex();
  }

  @override
  void dispose() { _focus.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => RawAutocomplete<String>(textEditingController: widget.controller, focusNode: _focus,
    optionsBuilder: (value) {
      _syncIndex();
      final normQuery = demoNormalize(value.text.split(_commaSplitRe).last);
      final isChosung = normQuery.isNotEmpty && _chosungOnlyRe.hasMatch(normQuery);
      final selected = demoTokens(value.text).toSet();
      final out = <String>[];
      for (final item in _indexed) {
        if (!selected.contains(item.raw) && item.matchesNormalized(normQuery, isChosung)) {
          out.add(item.raw);
          if (out.length >= 15) break;
        }
      }
      return out;
    },
    onSelected: (name) { final previous = _typed.split(_commaSplitRe)..removeLast(); widget.controller.text = "${[...previous.map((s) => s.trim()).where((s) => s.isNotEmpty), name].join(', ')}, "; widget.controller.selection = TextSelection.collapsed(offset: widget.controller.text.length); _typed = widget.controller.text; },
    fieldViewBuilder: (context, controller, focus, submit) => TextField(key: Key('demo-${widget.fieldKey}'), controller: controller, focusNode: focus, onTapOutside: (_) => focus.unfocus(), onChanged: (value) => _typed = value, onTap: () => _typed = controller.text, onSubmitted: (_) { _typed = controller.text; submit(); }, style: const TextStyle(fontSize: 14, color: kHangyeolInk), decoration: InputDecoration(labelText: widget.label, hintText: widget.hint, filled: true, fillColor: kHangyeolSurface, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kHangyeolPrimary, width: 1.4)), suffixIcon: IconButton(tooltip: '${widget.label} 지우기', onPressed: () { controller.clear(); _typed = ''; }, icon: const Icon(Icons.clear, size: 16)))),
    optionsViewBuilder: (context, select, options) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Material(color: kHangyeolCanvas, elevation: 4, borderRadius: BorderRadius.circular(12), child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 160), child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 8), children: options.map((name) => ListTile(dense: true, title: Text(name, style: const TextStyle(fontSize: 14)), onTap: () => select(name))).toList())))),
  );
}
