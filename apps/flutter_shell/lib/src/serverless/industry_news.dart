import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'client.dart';
import '../ui/hangyeol_theme.dart';

/// 매일 오전 7시 30분(KST)을 기준으로 일일 갱신 주기를 식별하는 날짜 키(`YYYY-MM-DD`).
String newsDailyCycleKey(DateTime utcOrLocal) {
  final shifted = utcOrLocal.toUtc().add(const Duration(hours: 9)).subtract(const Duration(hours: 7, minutes: 30));
  final y = shifted.year.toString().padLeft(4, '0');
  final m = shifted.month.toString().padLeft(2, '0');
  final d = shifted.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

class IndustryNewsPage extends StatefulWidget {
  const IndustryNewsPage({
    super.key,
    required this.client,
    required this.onAuthError,
    this.email = '',
    this.cacheFile,
    this.now,
  });
  final AppsScriptPlatformClient client;
  final Future<void> Function(Object) onAuthError;
  final String email;
  final File? cacheFile;
  final DateTime Function()? now;
  @override
  State<IndustryNewsPage> createState()=>_IndustryNewsPageState();
}

class _IndustryNewsPageState extends State<IndustryNewsPage> {
  static const _tracks=['전체','작물·품종','업계·경쟁사','병해충·작황','수입·검역·통관','정책·R&D·수출'];
  final _searchController=TextEditingController();
  Timer? _searchDebounce;
  List<Map<String,dynamic>> _articles=[];
  final Map<String,String> _searchIndex={};
  List<Map<String,dynamic>> _sources=[];
  String _selectedTrack='전체';
  String _query='';
  String _error='';
  bool _busy=false;
  bool _cached=false;
  String _fetchedAt='';
  String _cycleKey='';
  File? _resolvedFile;
  bool _fileResolved=false;
  final _expandedRelated=<String>{};

  void _rebuildSearchIndex(List<Map<String,dynamic>> items){
    _searchIndex.clear();
    for(final a in items){
      final id='${a['id']??''}';
      _searchIndex[id]='${a['title']} ${a['facts']} ${a['source']} ${(a['crops'] as List? ?? []).join(' ')}'.toLowerCase();
    }
  }

  @override
  void initState(){
    super.initState();
    _load();
  }

  @override
  void dispose(){
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleError(Object error) async {
    if(error is PlatformAuthFailure&&const {'AUTH_REQUIRED','SESSION_EXPIRED','ACCESS_DENIED','IDENTITY_CHANGED'}.contains(error.code)){
      await widget.onAuthError(error);
    }
    if(mounted){
      setState(()=>_error=error is PlatformAuthFailure?error.message:'업계 뉴스를 불러오지 못했습니다. 다시 시도해 주세요.');
    }
  }

  DateTime _now() => (widget.now ?? DateTime.now)().toUtc();

  Future<File?> _resolveCacheFile() async {
    if (widget.cacheFile != null) { return widget.cacheFile; }
    if (_fileResolved) { return _resolvedFile; }
    if (widget.email.isEmpty) { _fileResolved = true; return null; }
    try {
      final dir = await getApplicationDocumentsDirectory();
      final key = sha256.convert(utf8.encode('${widget.client.storageKey}:${widget.email}')).toString();
      final newsDir = Directory('${dir.path}${Platform.pathSeparator}hangyeol_news');
      if (!await newsDir.exists()) { await newsDir.create(recursive: true); }
      _resolvedFile = File('${newsDir.path}${Platform.pathSeparator}$key.json');
    } catch (_) {
      _resolvedFile = null;
    }
    _fileResolved = true;
    return _resolvedFile;
  }

  Future<Map<String, dynamic>?> _readDiskCache() async {
    try {
      final file = await _resolveCacheFile();
      if (file == null || !await file.exists()) { return null; }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : Map<String, dynamic>.from(decoded as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeDiskCache(String cycleKey) async {
    try {
      final file = await _resolveCacheFile();
      if (file == null) { return; }
      if (!await file.parent.exists()) { await file.parent.create(recursive: true); }
      await file.writeAsString(jsonEncode({
        'cycleKey': cycleKey,
        'fetchedAt': _fetchedAt,
        'articles': _articles,
        'sources': _sources,
      }), flush: true);
    } catch (_) {}
  }

  Future<void> _load({bool refresh=false}) async {
    if(_busy){return;}
    setState((){_busy=true;_error='';});
    try{
      final currentCycle = newsDailyCycleKey(_now());
      if (!refresh) {
        final disk = await _readDiskCache();
        if (!mounted) { return; }
        if (disk != null && disk['articles'] is List) {
          final diskArticles=List<Map<String,dynamic>>.from((disk['articles'] as List).map((e)=>Map<String,dynamic>.from(e as Map)));
          final diskSources=List<Map<String,dynamic>>.from((disk['sources'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)));
          if (disk['cycleKey'] == currentCycle) {
            _rebuildSearchIndex(diskArticles);
            setState((){
              _articles=diskArticles;
              _sources=diskSources;
              _cached=true;
              _fetchedAt='${disk['fetchedAt']??''}';
              _cycleKey=currentCycle;
            });
            return;
          }
          // Stale-while-revalidate: show previous cycle's cached articles immediately while fetching fresh cycle
          if (_articles.isEmpty && diskArticles.isNotEmpty) {
            _rebuildSearchIndex(diskArticles);
            setState((){
              _articles=diskArticles;
              _sources=diskSources;
              _cached=true;
              _fetchedAt='${disk['fetchedAt']??''}';
            });
          }
        }
      }
      final data=await widget.client.call('news.list',params:refresh?const {'refresh':true}:const {});
      if(!mounted){return;}
      final nextArticles=List<Map<String,dynamic>>.from((data['articles'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)));
      final nextSources=List<Map<String,dynamic>>.from((data['sources'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)));
      final nextFetchedAt='${data['fetchedAt']??_now().toIso8601String()}';
      _rebuildSearchIndex(nextArticles);
      setState((){
        _articles=nextArticles;
        _sources=nextSources;
        _cached=data['cached']==true;
        _fetchedAt=nextFetchedAt;
        _cycleKey=currentCycle;
      });
      unawaited(_writeDiskCache(currentCycle));
    }catch(error){
      await _handleError(error);
    }finally{
      if(mounted){setState(()=>_busy=false);}
    }
  }

  Future<void> _markIrrelevant(Map<String,dynamic> article) async {
    final id='${article['id']??''}';
    if(id.isEmpty){return;}
    try{
      await widget.client.call('news.feedback',params:{'id':id,'title':'${article['title']??''}','reason':'관련 없음'});
      if(!mounted){return;}
      setState((){
        _articles.removeWhere((a)=>'${a['id']}'==id);
        _searchIndex.remove(id);
      });
      await _writeDiskCache(_cycleKey.isNotEmpty?_cycleKey:newsDailyCycleKey(_now()));
      if(!mounted){return;}
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('관련 없는 기사로 기록해 목록에서 제외했습니다.')));
    }catch(error){
      await _handleError(error);
    }
  }

  Future<void> _openUrl(String rawUrl) async {
    final uri=Uri.tryParse(rawUrl.trim());
    if(uri==null||!(uri.scheme=='http'||uri.scheme=='https')){
      if(mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('열 수 없는 기사 링크입니다.')));}
      return;
    }
    final ok=await launchUrl(uri,mode:LaunchMode.externalApplication);
    if(!ok&&mounted){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('브라우저에서 기사 링크를 열지 못했습니다.')));}
  }

  String _formatKst(String iso){
    final dt=DateTime.tryParse(iso)?.toUtc().add(const Duration(hours:9));
    if(dt==null){return '';}
    final mm=dt.month.toString().padLeft(2,'0');
    final dd=dt.day.toString().padLeft(2,'0');
    final hh=dt.hour.toString().padLeft(2,'0');
    final min=dt.minute.toString().padLeft(2,'0');
    return '$mm.$dd $hh:$min';
  }

  void _onSearchChanged(String value){
    _searchDebounce?.cancel();
    if(value.isEmpty){
      setState(()=>_query='');
      return;
    }
    _searchDebounce=Timer(const Duration(milliseconds:120),(){
      if(mounted&&_query!=value){setState(()=>_query=value);}
    });
  }

  @override
  Widget build(BuildContext context){
    final q=_query.trim().toLowerCase();
    final visible=_articles.where((a){
      if(_selectedTrack!='전체'&&'${a['track']}'!=_selectedTrack){return false;}
      if(q.isEmpty){return true;}
      final id='${a['id']??''}';
      final hay=_searchIndex[id]??'${a['title']} ${a['facts']} ${a['source']} ${(a['crops'] as List? ?? []).join(' ')}'.toLowerCase();
      return hay.contains(q);
    }).toList();
    final okSources=_sources.where((s)=>s['enabled']==true&&'${s['lastError']??''}'.isEmpty).length;
    final totalSources=_sources.where((s)=>s['enabled']==true).length;

    return ColoredBox(
      color:kHangyeolCanvas,
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Padding(
          padding:const EdgeInsets.fromLTRB(16,10,12,4),
          child:Row(children:[
            Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('종자·농업 업계 뉴스',style:TextStyle(fontSize:19,fontWeight:FontWeight.w700,color:kHangyeolInk,letterSpacing:-0.3)),
              if(totalSources>0)Text('활성 매체 $okSources/$totalSources곳 · 매일 오전 7시 갱신 · ${_cached?'저장본 표시':'최신 조회'}${_fetchedAt.isNotEmpty?' (${_formatKst(_fetchedAt)})':''}',style:const TextStyle(fontSize:12,color:kHangyeolMuted)),
            ])),
            IconButton(key:const Key('news-refresh'),tooltip:'뉴스 새로고침',onPressed:_busy?null:()=>_load(refresh:true),icon:const Icon(Icons.refresh,color:kHangyeolInk)),
          ]),
        ),
        Padding(
          padding:const EdgeInsets.symmetric(horizontal:14),
          child:TextField(
            key:const Key('news-search'),
            controller:_searchController,
            onChanged:_onSearchChanged,
            decoration:InputDecoration(
              labelText:'제목·작물·매체 검색',
              hintText:'예: 토마토, 바이러스, 품종',
              filled:true,
              fillColor:kHangyeolSurface,
              isDense:true,
              border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none),
              enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide.none),
              focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:kHangyeolPrimary,width:1.4)),
              prefixIcon:const Icon(Icons.search,size:19,color:kHangyeolMuted),
              suffixIcon:_searchController.text.isEmpty&&_query.isEmpty
                ?null
                :IconButton(icon:const Icon(Icons.clear,size:18),onPressed:(){_searchDebounce?.cancel();_searchController.clear();setState(()=>_query='');}),
            ),
          ),
        ),
        const SizedBox(height:8),
        SingleChildScrollView(
          scrollDirection:Axis.horizontal,
          padding:const EdgeInsets.symmetric(horizontal:14),
          child:Row(children:[
            for(final t in _tracks)Padding(
              padding:const EdgeInsets.only(right:6),
              child:hangyeolChoicePill(
                key:ValueKey('news-track-$t'),
                label:t,
                selected:_selectedTrack==t,
                onSelected:(_)=>setState(()=>_selectedTrack=t),
              ),
            ),
          ]),
        ),
        const SizedBox(height:6),
        if(_busy)const LinearProgressIndicator(minHeight:2) else const Divider(height:1,color:kHangyeolDivider),
        if(_error.isNotEmpty)Padding(padding:const EdgeInsets.all(14),child:Text(_error,style:TextStyle(color:Theme.of(context).colorScheme.error))),
        Expanded(
          child:visible.isEmpty&&!_busy
            ?Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(_articles.isEmpty?'수집된 업계 뉴스가 아직 없습니다.\n관리대장 시트에서 수집을 실행하면 여기에 표시됩니다.':'선택한 조건에 맞는 기사가 없습니다.',textAlign:TextAlign.center,style:const TextStyle(color:kHangyeolMuted))))
            :ListView.builder(
              padding:const EdgeInsets.only(bottom:48),
              itemCount:visible.length,
              itemBuilder:(context,index){
                final a=visible[index];
                final id='${a['id']??''}';
                final crops=List<String>.from((a['crops'] as List? ?? []).map((e)=>'$e'));
                final facts='${a['facts']??''}'.trim();
                final aiNote='${a['aiNote']??''}'.trim();
                final related=List<Map<String,dynamic>>.from((a['relatedUrls'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)));
                final relatedExpanded=_expandedRelated.contains(id);
                final timeLabel=_formatKst('${a['publishedAt']??a['scrapedAt']??''}');
                return Container(
                  key:ValueKey('news-card-$id'),
                  decoration:const BoxDecoration(color:kHangyeolCanvas,border:Border(bottom:BorderSide(color:kHangyeolDivider,width:0.8))),
                  padding:const EdgeInsets.symmetric(horizontal:14,vertical:12),
                  child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                    Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                      Expanded(child:Wrap(spacing:5,runSpacing:4,crossAxisAlignment:WrapCrossAlignment.center,children:[
                        Container(
                          padding:const EdgeInsets.symmetric(horizontal:8,vertical:3),
                          decoration:BoxDecoration(color:kHangyeolTint,borderRadius:BorderRadius.circular(999)),
                          child:Text('${a['track']??'기타'}',style:const TextStyle(fontSize:11,fontWeight:FontWeight.w700,color:kHangyeolPrimary)),
                        ),
                        for(final c in crops)Container(
                          padding:const EdgeInsets.symmetric(horizontal:7,vertical:2),
                          decoration:BoxDecoration(color:kHangyeolSurface,borderRadius:BorderRadius.circular(999)),
                          child:Text(c,style:const TextStyle(fontSize:11,color:Color(0xff425249))),
                        ),
                      ])),
                      if(timeLabel.isNotEmpty)...[
                        const SizedBox(width:8),
                        Text(timeLabel,style:const TextStyle(fontSize:11,color:kHangyeolMuted)),
                      ],
                    ]),
                    const SizedBox(height:6),
                    Text('${a['title']??''}',style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700,color:kHangyeolInk,height:1.3)),
                    const SizedBox(height:3),
                    Text('${a['source']??''}${timeLabel.isNotEmpty?' · $timeLabel KST':''}',style:const TextStyle(fontSize:12,color:kHangyeolMuted)),
                    if(facts.isNotEmpty)...[
                      const SizedBox(height:6),
                      Text(facts,style:const TextStyle(fontSize:13,color:Color(0xff2c3831),height:1.45)),
                    ],
                    if(aiNote.isNotEmpty)Container(
                      margin:const EdgeInsets.only(top:8),
                      padding:const EdgeInsets.symmetric(horizontal:10,vertical:8),
                      decoration:BoxDecoration(color:kHangyeolSurface,borderRadius:BorderRadius.circular(10)),
                      child:Text('[AI 추정] $aiNote',style:const TextStyle(fontSize:12,color:Color(0xff385245))),
                    ),
                    if(related.isNotEmpty)...[
                      const SizedBox(height:6),
                      InkWell(
                        onTap:()=>setState((){
                          if(relatedExpanded){_expandedRelated.remove(id);}
                          else{_expandedRelated.add(id);}
                        }),
                        child:Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[
                          Text('유사보도 ${related.length}건',style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600,color:kHangyeolPrimary)),
                          Icon(relatedExpanded?Icons.expand_less:Icons.expand_more,size:16,color:kHangyeolPrimary),
                        ])),
                      ),
                      if(relatedExpanded)for(final r in related)Padding(
                        padding:const EdgeInsets.only(left:8,top:2,bottom:2),
                        child:InkWell(
                          onTap:()=>_openUrl('${r['url']??''}'),
                          child:Text('• [${r['source']??''}] ${r['title']??''}',style:const TextStyle(fontSize:12,color:kHangyeolInk,decoration:TextDecoration.underline)),
                        ),
                      ),
                    ],
                    const SizedBox(height:6),
                    Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[
                      TextButton.icon(
                        key:ValueKey('news-irrelevant-$id'),
                        style:TextButton.styleFrom(foregroundColor:kHangyeolMuted,visualDensity:VisualDensity.compact,padding:const EdgeInsets.symmetric(horizontal:8)),
                        onPressed:()=>_markIrrelevant(a),
                        icon:const Icon(Icons.visibility_off_outlined,size:15),
                        label:const Text('관련 없음',style:TextStyle(fontSize:12)),
                      ),
                      FilledButton.tonalIcon(
                        key:ValueKey('news-open-$id'),
                        style:FilledButton.styleFrom(backgroundColor:kHangyeolTint,foregroundColor:kHangyeolPrimary,shape:const StadiumBorder(),visualDensity:VisualDensity.compact,padding:const EdgeInsets.symmetric(horizontal:12,vertical:4)),
                        onPressed:()=>_openUrl('${a['url']??''}'),
                        icon:const Icon(Icons.open_in_new,size:14),
                        label:const Text('원문 보기',style:TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
                      ),
                    ]),
                  ]),
                );
              },
            ),
        ),
      ]),
    );
  }
}
