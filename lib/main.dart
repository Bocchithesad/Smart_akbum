import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 設定狀態列透明，讓介面具有全螢幕沉浸感
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));
  runApp(const SmartAlbumApp());
}

class SmartAlbumApp extends StatelessWidget {
  const SmartAlbumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Smart Album',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B5CF6), // 優雅的紫羅蘭主色調
          brightness: Brightness.dark,
          surface: const Color(0xFF0B0B0E),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B0B0E),
      ),
      home: const SmartAlbumHomePage(),
    );
  }
}

/// 媒體篩選類型
enum MediaFilterType { all, image, video }

/// 全域記憶體縮圖快取，徹底解決滑動與重整時畫面閃爍的問題
class ThumbnailMemoryCache {
  static final Map<String, Uint8List> _gridCache = {};
  static final Map<String, Uint8List> _hdCache = {};

  static Uint8List? getGrid(String id) => _gridCache[id];
  static void setGrid(String id, Uint8List bytes) {
    if (_gridCache.length > 500) {
      _gridCache.remove(_gridCache.keys.first);
    }
    _gridCache[id] = bytes;
  }

  static Uint8List? getHd(String id) => _hdCache[id];
  static void setHd(String id, Uint8List bytes) {
    if (_hdCache.length > 30) {
      _hdCache.remove(_hdCache.keys.first);
    }
    _hdCache[id] = bytes;
  }

  static void remove(String id) {
    _gridCache.remove(id);
    _hdCache.remove(id);
  }
}

class SmartAlbumHomePage extends StatefulWidget {
  const SmartAlbumHomePage({super.key});

  @override
  State<SmartAlbumHomePage> createState() => _SmartAlbumHomePageState();
}

class _SmartAlbumHomePageState extends State<SmartAlbumHomePage> {
  List<AssetEntity> _allAssets = [];
  List<AssetEntity> _filteredAssets = [];
  List<AssetPathEntity> _albums = [];
  AssetPathEntity? _selectedAlbum;

  MediaFilterType _currentFilter = MediaFilterType.all;
  bool _isInitialLoading = true;
  bool _hasPermission = false;
  int _gridColumns = 3; // 支援切換 3 欄或 4 欄檢視

  @override
  void initState() {
    super.initState();
    _initAlbumData();
  }

  /// 初始化權限與相簿資料（僅在初次載入或手動點擊重整時執行，防止無故閃爍）
  Future<void> _initAlbumData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isInitialLoading = true;
      });
    }

    final PermissionState ps = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: false,
        ),
      ),
    );

    if (ps.isAuth || ps.hasAccess) {
      _hasPermission = true;
      await _loadAlbumsAndAssets();
    } else {
      if (mounted) {
        setState(() {
          _hasPermission = false;
          _isInitialLoading = false;
        });
      }
    }
  }

  /// 讀取所有相簿資料夾與預設相簿內容
  Future<void> _loadAlbumsAndAssets() async {
    try {
      final List<AssetPathEntity> paths = await PhotoManager.getAssetPathList(
        type: RequestType.common,
      );

      if (paths.isNotEmpty) {
        _albums = paths;
        _selectedAlbum ??= paths.first;
        await _loadAssetsFromAlbum(_selectedAlbum!);
      } else {
        if (mounted) {
          setState(() {
            _allAssets = [];
            _filteredAssets = [];
            _isInitialLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('載入相簿失敗: $e');
      if (mounted) {
        setState(() {
          _isInitialLoading = false;
        });
      }
    }
  }

  /// 從指定相簿資料夾讀取媒體清單
  Future<void> _loadAssetsFromAlbum(AssetPathEntity album) async {
    final int count = await album.assetCountAsync;
    final List<AssetEntity> media = await album.getAssetListRange(
      start: 0,
      end: count > 0 ? count : 1000,
    );

    if (mounted) {
      setState(() {
        _selectedAlbum = album;
        _allAssets = media;
        _applyFilter(_currentFilter, updateState: false);
        _isInitialLoading = false;
      });
    }
  }

  void _applyFilter(MediaFilterType filter, {bool updateState = true}) {
    _currentFilter = filter;
    List<AssetEntity> result;
    switch (filter) {
      case MediaFilterType.all:
        result = List.from(_allAssets);
        break;
      case MediaFilterType.image:
        result = _allAssets.where((e) => e.type == AssetType.image).toList();
        break;
      case MediaFilterType.video:
        result = _allAssets.where((e) => e.type == AssetType.video).toList();
        break;
    }

    if (updateState && mounted) {
      setState(() {
        _filteredAssets = result;
      });
    } else {
      _filteredAssets = result;
    }
  }

  /// 刪除媒體並無縫更新畫面（不觸發整頁重整閃爍）
  Future<bool> _deleteAsset(AssetEntity asset) async {
    try {
      final List<String> deletedIds =
          await PhotoManager.editor.deleteWithIds([asset.id]);

      if (deletedIds.isNotEmpty) {
        ThumbnailMemoryCache.remove(asset.id);
        if (mounted) {
          setState(() {
            _allAssets.removeWhere((item) => item.id == asset.id);
            _filteredAssets.removeWhere((item) => item.id == asset.id);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.greenAccent, size: 20),
                  SizedBox(width: 10),
                  Text('照片已從裝置中刪除'),
                ],
              ),
              backgroundColor: const Color(0xFF1E1E26),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return true;
      }
    } catch (e) {
      debugPrint('刪除失敗: $e');
    }
    return false;
  }

  /// 開啟相簿資料夾選擇底部抽屜
  void _showAlbumPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16161D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  '選擇相簿資料夾',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _albums.length,
                  itemBuilder: (context, index) {
                    final album = _albums[index];
                    final isSelected = album.id == _selectedAlbum?.id;
                    return ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF8B5CF6).withOpacity(0.2)
                              : Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.folder_rounded,
                          color: isSelected
                              ? const Color(0xFFA78BFA)
                              : Colors.white70,
                        ),
                      ),
                      title: Text(
                        album.isAll ? '所有相片與影片' : album.name,
                        style: TextStyle(
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          color: isSelected
                              ? const Color(0xFFA78BFA)
                              : Colors.white,
                        ),
                      ),
                      trailing: FutureBuilder<int>(
                        future: album.assetCountAsync,
                        builder: (context, snap) => Text(
                          '${snap.data ?? ''}',
                          style: const TextStyle(color: Colors.white54),
                        ),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        _loadAssetsFromAlbum(album);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openViewer(int index) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (_, __, ___) => FullScreenMediaViewer(
          assets: _filteredAssets,
          initialIndex: index,
          onDelete: _deleteAsset,
        ),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int imageCount =
        _allAssets.where((e) => e.type == AssetType.image).length;
    final int videoCount =
        _allAssets.where((e) => e.type == AssetType.video).length;

    return Scaffold(
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 現代漸層懸浮頂部標題列
          SliverAppBar(
            floating: true,
            snap: true,
            pinned: true,
            expandedHeight: 118,
            backgroundColor: const Color(0xFF0B0B0E).withOpacity(0.92),
            title: GestureDetector(
              onTap: _albums.isNotEmpty ? _showAlbumPicker : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.auto_awesome_mosaic_rounded,
                        size: 18, color: Colors.white),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      _selectedAlbum == null || _selectedAlbum!.isAll
                          ? 'Smart Album'
                          : _selectedAlbum!.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                  if (_albums.isNotEmpty) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_down_rounded,
                        color: Colors.white70),
                  ],
                ],
              ),
            ),
            actions: [
              // 切換網格密度按鈕（3欄 / 4欄）
              IconButton(
                icon: Icon(
                  _gridColumns == 3
                      ? Icons.grid_view_rounded
                      : Icons.apps_rounded,
                  color: Colors.white70,
                ),
                tooltip: '切換檢視密度',
                onPressed: () {
                  setState(() {
                    _gridColumns = _gridColumns == 3 ? 4 : 3;
                  });
                },
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
                tooltip: '重新整理',
                onPressed: () => _initAlbumData(silent: false),
              ),
              const SizedBox(width: 4),
            ],
            bottom: _hasPermission && !_isInitialLoading
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(54),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildModernTab(
                              label: '全部',
                              count: _allAssets.length,
                              type: MediaFilterType.all,
                            ),
                            const SizedBox(width: 8),
                            _buildModernTab(
                              label: '照片',
                              count: imageCount,
                              type: MediaFilterType.image,
                            ),
                            const SizedBox(width: 8),
                            _buildModernTab(
                              label: '影片',
                              count: videoCount,
                              type: MediaFilterType.video,
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : null,
          ),

          // 內容區域
          ..._buildBodySlivers(),
        ],
      ),
    );
  }

  Widget _buildModernTab({
    required String label,
    required int count,
    required MediaFilterType type,
  }) {
    final bool selected = _currentFilter == type;
    return GestureDetector(
      onTap: () => _applyFilter(type),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(
                  colors: [Color(0xFF8B5CF6), Color(0xFF6D28D9)],
                )
              : null,
          color: selected ? null : const Color(0xFF181820),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFFA78BFA).withOpacity(0.5)
                : Colors.white.withOpacity(0.08),
          ),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.white70,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: selected
                    ? Colors.black.withOpacity(0.25)
                    : Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBodySlivers() {
    if (_isInitialLoading) {
      return [
        const SliverFillRemaining(
          child: Center(
            child: CircularProgressIndicator(color: Color(0xFF8B5CF6)),
          ),
        ),
      ];
    }

    if (!_hasPermission) {
      return [
        SliverFillRemaining(
          child: _buildPermissionGuideView(),
        ),
      ];
    }

    if (_filteredAssets.isEmpty) {
      return [
        SliverFillRemaining(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.photo_album_outlined,
                    size: 64, color: Colors.white.withOpacity(0.2)),
                const SizedBox(height: 16),
                const Text(
                  '此分類目前沒有媒體項目',
                  style: TextStyle(color: Colors.white54, fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
        sliver: SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _gridColumns,
            crossAxisSpacing: 4,
            mainAxisSpacing: 4,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final asset = _filteredAssets[index];
              return GestureDetector(
                onTap: () => _openViewer(index),
                child: MediaGridTile(
                  key: ValueKey(asset.id),
                  asset: asset,
                ),
              );
            },
            childCount: _filteredAssets.length,
          ),
        ),
      ),
    ];
  }

  Widget _buildPermissionGuideView() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF8B5CF6).withOpacity(0.25),
                  const Color(0xFFEC4899).withOpacity(0.15),
                ],
              ),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.perm_media_rounded,
              size: 52,
              color: Color(0xFFA78BFA),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            '開啟您的智慧相簿',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          const Text(
            '請授予相片與影片存取權限，即可開始瀏覽與管理您的照片。',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60, height: 1.5),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF8B5CF6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () => _initAlbumData(silent: false),
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('授權存取相簿',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => PhotoManager.openSetting(),
            icon: const Icon(Icons.set
