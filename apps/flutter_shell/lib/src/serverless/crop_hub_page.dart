import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../ui/hangyeol_theme.dart';
import 'client.dart';
import 'crop_status_models.dart';
import 'crop_status_page.dart';
import 'crop_status_print.dart';
import 'photos.dart';

/// 하단 '작황' 탭 통합 화면: 상단에서 [작황현황 | 작황 사진]을 1탭 전환하며 양방향 연동합니다.
class CropHubPage extends StatefulWidget {
  const CropHubPage({
    super.key,
    required this.client,
    required this.email,
    required this.canCreate,
    required this.owner,
    this.canManage = false,
    required this.onAuthError,
    this.repository,
    this.draftStore,
    this.pickPhotos,
    this.settingsRevision = 0,
    this.useAccountStorage = false,
    this.initialSubTab = 0,
    this.now,
    this.printDispatcher,
  });

  final AppsScriptPlatformClient client;
  final String email;
  final bool canCreate;
  final bool owner;
  final bool canManage;
  final Future<void> Function(Object) onAuthError;
  final PhotoRepository? repository;
  final PhotoDraftStore? draftStore;
  final Future<List<File>> Function(ImageSource)? pickPhotos;
  final int settingsRevision;
  final bool useAccountStorage;
  final int initialSubTab; // 0: 작황현황, 1: 작황 사진
  final DateTime? now;
  final CropPrintDispatcher? printDispatcher;

  @override
  State<CropHubPage> createState() => _CropHubPageState();
}

class _CropHubPageState extends State<CropHubPage> {
  late int _subTab;
  late PhotoRepository _repository;
  final _photosKey = GlobalKey<OnlinePhotosPageState>();
  String? _focusCropStatusId;
  bool _photosVisited = false;

  @override
  void initState() {
    super.initState();
    _subTab = widget.initialSubTab;
    _photosVisited = _subTab == 1;
    _repository = widget.repository ?? PhotoRepository(widget.client, onAuthError: widget.onAuthError);
  }

  @override
  void dispose() {
    if (widget.repository == null) {
      _repository.dispose();
    }
    super.dispose();
  }

  Future<void> _openPhotoDetail(Map<String, dynamic> photo) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoDetailPage(
          photo: photo,
          repository: _repository,
          client: widget.client,
          canEdit: widget.canCreate && (widget.owner || widget.canManage || photo['email'] == widget.email),
          onAuthError: widget.onAuthError,
          onOpenCropStatus: (csId) {
            Navigator.of(context).pop();
            setState(() {
              _focusCropStatusId = csId;
              _subTab = 0;
            });
          },
        ),
      ),
    );
  }

  Future<bool> _uploadPhotoForItem(CropStatusItem item) async {
    if (!widget.canCreate) return false;
    final source = (Platform.isAndroid || Platform.isIOS)
        ? await showModalBottomSheet<ImageSource>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: const Text('갤러리에서 사진 선택'),
                    onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                  ),
                  ListTile(
                    leading: const Icon(Icons.camera_alt_outlined),
                    title: const Text('카메라로 촬영'),
                    onTap: () => Navigator.pop(ctx, ImageSource.camera),
                  ),
                ],
              ),
            ),
          )
        : ImageSource.gallery;
    if (source == null || !mounted) return false;
    // 작황 사진 탭이 초기화되지 않았으면 먼저 마운트
    if (!_photosVisited) {
      setState(() => _photosVisited = true);
      await WidgetsBinding.instance.endOfFrame;
    }
    final state = _photosKey.currentState;
    if (state == null || !mounted) return false;
    return state.registerWithPrefill(
      source,
      prefill: {
        'farm': item.photoTargetFarm,
        'crop': item.crop,
        'variety': item.variety,
        'region': item.region,
        'cropStatusId': item.id,
      },
    );
  }

  void _openAllPhotosForItem(CropStatusItem item) {
    final query = item.photoTargetFarm.isNotEmpty ? item.photoTargetFarm : item.crop;
    setState(() {
      _photosVisited = true;
      _subTab = 1;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _photosKey.currentState?.applyExternalSearch(query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final manage = widget.canManage || widget.owner;
    return Column(
      children: [
        // 상단 슬림 2단 세그먼트 전환 바 (작황현황 | 작황 사진)
        Container(
          color: kHangyeolCanvas,
          padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
          child: Container(
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              color: kHangyeolSurface,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              children: [
                _segmentButton(
                  key: const Key('crop-hub-tab-status'),
                  index: 0,
                  icon: Icons.timeline,
                  label: '작황현황',
                ),
                _segmentButton(
                  key: const Key('crop-hub-tab-photos'),
                  index: 1,
                  icon: Icons.photo_library_outlined,
                  label: '작황 사진',
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: kHangyeolDivider),
        Expanded(
          child: IndexedStack(
            index: _subTab,
            children: [
              CropStatusPage(
                client: widget.client,
                email: widget.email,
                canCreate: widget.canCreate,
                canManage: manage,
                photoRepository: _repository,
                onAuthError: widget.onAuthError,
                onOpenPhoto: _openPhotoDetail,
                onUploadPhotoForItem: _uploadPhotoForItem,
                onOpenAllPhotosForItem: _openAllPhotosForItem,
                focusItemId: _focusCropStatusId,
                onFocusConsumed: () {
                  if (mounted) setState(() => _focusCropStatusId = null);
                },
                now: widget.now,
                printDispatcher: widget.printDispatcher,
              ),
              _photosVisited
                  ? OnlinePhotosPage(
                      key: _photosKey,
                      client: widget.client,
                      email: widget.email,
                      canCreate: widget.canCreate,
                      owner: widget.owner,
                      canManage: widget.canManage,
                      onAuthError: widget.onAuthError,
                      repository: _repository,
                      draftStore: widget.draftStore,
                      pickPhotos: widget.pickPhotos,
                      settingsRevision: widget.settingsRevision,
                      useAccountStorage: widget.useAccountStorage,
                      onOpenCropStatus: (csId) {
                        setState(() {
                          _focusCropStatusId = csId;
                          _subTab = 0;
                        });
                      },
                    )
                  : const SizedBox.shrink(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _segmentButton({
    required Key key,
    required int index,
    required IconData icon,
    required String label,
  }) {
    final selected = _subTab == index;
    return Expanded(
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8.5),
        onTap: () => setState(() {
          _subTab = index;
          if (index == 1) _photosVisited = true;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: selected ? kHangyeolCanvas : Colors.transparent,
            borderRadius: BorderRadius.circular(8.5),
            boxShadow: selected
                ? const [BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1))]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: selected ? kHangyeolPrimary : kHangyeolMuted),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? kHangyeolPrimary : kHangyeolMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
