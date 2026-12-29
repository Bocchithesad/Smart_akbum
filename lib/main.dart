import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

void main() {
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
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SmartAlbumHomePage(),
    );
  }
}

class SmartAlbumHomePage extends StatefulWidget {
  const SmartAlbumHomePage({super.key});

  @override
  State<SmartAlbumHomePage> createState() => _SmartAlbumHomePageState();
}

// 加入 WidgetsBindingObserver，監聽使用者從系統設定返回 App 的時機
class _SmartAlbumHomePageState extends State<SmartAlbumHomePage>
    with WidgetsBindingObserver {
  // 儲存所有讀取到的相片與影片資源
  List<AssetEntity> _allAssets = [];
  bool _isLoading = true;
  bool _hasPermission = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _requestPermissionAndLoadAssets();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 當使用者前往手機系統設定開啟權限並切回 App 時，自動重新檢查權限
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasPermission) {
      _requestPermissionAndLoadAssets();
    }
  }

  /// 請求相簿權限並載入所有媒體檔案
  Future<void> _requestPermissionAndLoadAssets() async {
    setState(() {
      _isLoading = true;
    });

    // 明確指定請求圖片與影片的讀取權限 (對應 Android 13+ READ_MEDIA_IMAGES / VIDEO)
    final PermissionState ps = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: false,
        ),
      ),
    );

    if (ps.isAuth || ps.hasAccess) {
      setState(() {
        _hasPermission = true;
      });
      await _loadAllMedia();
    } else {
      setState(() {
        _hasPermission = false;
        _isLoading = false;
      });
    }
  }

  /// 從「最近項目 / 全部相片」相簿中讀取媒體
  Future<void> _loadAllMedia() async {
    try {
      // 取得包含所有媒體的虛擬相簿 (isAll: true)
      final List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
        type: RequestType.common,
        onlyAll: true,
      );

      if (albums.isNotEmpty) {
        final AssetPathEntity recentAlbum = albums.first;
        // 取得該相簿總數
        final int totalCount = await recentAlbum.assetCountAsync;
        // 載入所有媒體項目 (若照片極多，可依需求調整分頁大小)
        final List<AssetEntity> media = await recentAlbum.getAssetListRange(
          start: 0,
          end: totalCount > 0 ? totalCount : 1000,
        );

        if (mounted) {
          setState(() {
            _allAssets = media;
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _allAssets = [];
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      debugPrint('載入相簿失敗: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  /// 刪除指定的照片並同步更新列表狀態
  Future<void> _deleteAsset(AssetEntity asset) async {
    try {
      // 呼叫系統原生刪除機制 (Android 11+ 會自動跳出系統確認刪除視窗)
      final List<String> deletedIds = await PhotoManager.editor.deleteWithIds([asset.id]);

      if (deletedIds.isNotEmpty) {
        if (mounted) {
          setState(() {
            _allAssets.removeWhere((item) => item.id == asset.id);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('照片已成功刪除'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('刪除照片發生錯誤: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('刪除失敗: $e')),
        );
      }
    }
  }

  /// 點擊縮圖開啟大圖檢視頁面
  void _openFullScreenViewer(int initialIndex) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => FullScreenImageViewer(
          assets: _allAssets,
          initialIndex: initialIndex,
          onDelete: (AssetEntity targetAsset) async {
            await _deleteAsset(targetAsset);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Smart Album',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
            if (!_isLoading && _hasPermission)
              Text(
                '${_allAssets.length} 個媒體項目',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '重新整理',
            onPressed: _requestPermissionAndLoadAssets,
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  /// 根據載入與權限狀態切換對應畫面
  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (!_hasPermission) {
      return _buildPermissionDeniedView();
    }

    if (_allAssets.isEmpty) {
      return _buildCleanView();
    }

    return _buildMediaGridView();
  }

  /// 無相片時的乾淨空狀態畫面 (補回原本遺失的 _buildCleanView)
  Widget _buildCleanView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.photo_library_outlined,
            size: 72,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 16),
          const Text(
            '目前相簿內沒有照片或影片',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _requestPermissionAndLoadAssets,
            icon: const Icon(Icons.refresh),
            label: const Text('重新掃描'),
          ),
        ],
      ),
    );
  }

  /// 無權限時的提示畫面
  Widget _buildPermissionDeniedView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline, size: 64, color: Colors.amber),
            const SizedBox(height: 16),
            const Text(
              '需要相簿存取權限才能顯示照片',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              '若系統未自動跳出詢問視窗，請點擊下方按鈕前往設定開啟「相片和影片」權限',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _requestPermissionAndLoadAssets,
              icon: const Icon(Icons.verified_user_outlined),
              label: const Text('點擊要求相簿權限'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await PhotoManager.openSetting();
              },
              icon: const Icon(Icons.settings),
              label: const Text('前往手機系統設定開啟'),
            ),
          ],
        ),
      ),
    );
  }

  /// 3 欄式相簿縮圖網格
  Widget _buildMediaGridView() {
    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: _allAssets.length,
      itemBuilder: (context, index) {
        final AssetEntity asset = _allAssets[index];
        return GestureDetector(
          onTap: () => _openFullScreenViewer(index),
          child: AssetThumbnailTile(asset: asset),
        );
      },
    );
  }
}

/// 單張縮圖元件 (包含非同步縮圖載入與影片標示)
class AssetThumbnailTile extends StatelessWidget {
  final AssetEntity asset;

  const AssetThumbnailTile({super.key, required this.asset});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: asset.thumbnailDataWithSize(const ThumbnailSize(250, 250)),
      builder: (context, snapshot) {
        final Uint8List? bytes = snapshot.data;
        if (bytes == null) {
          return Container(
            color: Colors.grey.shade900,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              bytes,
              fit: BoxFit.cover,
            ),
            // 若為影片則顯示右下角播放圖示與時長
            if (asset.type == AssetType.video)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_arrow, color: Colors.white, size: 14),
                      const SizedBox(width: 2),
                      Text(
                        _formatDuration(asset.duration),
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  String _formatDuration(int seconds) {
    final int min = seconds ~/ 60;
    final int sec = seconds % 60;
    return '$min:${sec.toString().padLeft(2, '0')}';
  }
}

/// 全螢幕大圖檢視器 (支援左右滑動切換、雙指縮放、直接刪除)
class FullScreenImageViewer extends StatefulWidget {
  final List<AssetEntity> assets;
  final int initialIndex;
  final Future<void> Function(AssetEntity asset) onDelete;

  const FullScreenImageViewer({
    super.key,
    required this.assets,
    required this.initialIndex,
    required this.onDelete,
  });

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  late PageController _pageController;
  late int _currentIndex;
  late List<AssetEntity> _localAssets;

  @override
  void initState() {
    super.initState();
    _localAssets = List<AssetEntity>.from(widget.assets);
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _handleDeleteCurrent() async {
    if (_localAssets.isEmpty) return;
    final AssetEntity currentAsset = _localAssets[_currentIndex];

    // 執行外部傳入的刪除邏輯
    await widget.onDelete(currentAsset);

    // 檢查該檔案是否已從系統成功移除
    final bool exists = await currentAsset.exists;
    if (!exists && mounted) {
      setState(() {
        _localAssets.removeAt(_currentIndex);
        if (_localAssets.isEmpty) {
          // 若相簿已無照片，直接返回主畫面
          Navigator.of(context).pop();
        } else if (_currentIndex >= _localAssets.length) {
          // 若刪除的是最後一張，索引往前移一位
          _currentIndex = _localAssets.length - 1;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_localAssets.isEmpty) {
      return const Scaffold(backgroundColor: Colors.black);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withOpacity(0.6),
        foregroundColor: Colors.white,
        title: Text('${_currentIndex + 1} / ${_localAssets.length}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
            tooltip: '刪除此項目',
            onPressed: _handleDeleteCurrent,
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: _localAssets.length,
        onPageChanged: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        itemBuilder: (context, index) {
          final AssetEntity asset = _localAssets[index];
          return FutureBuilder<Uint8List?>(
            // 載入高解析度原圖供大圖檢視
            future: asset.originBytes,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting ||
                  snapshot.data == null) {
                return const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                );
              }

              return InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Center(
                  child: Image.memory(
                    snapshot.data!,
                    fit: BoxFit.contain,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
