import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:intl/intl.dart';

void main() {
  runApp(const SmartAlbumApp());
}

class SmartAlbumApp extends StatelessWidget {
  const SmartAlbumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartAlbum AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4F46E5),
          brightness: Brightness.light,
        ),
        fontFamily: 'Inter',
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6366F1),
          brightness: Brightness.dark,
        ),
        fontFamily: 'Inter',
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

class _SmartAlbumHomePageState extends State<SmartAlbumHomePage> {
  bool _isLoading = true;
  bool _hasPermission = false;
  int _selectedNavIndex = 0;
  String _selectedFilter = 'all';

  List<AssetEntity> _allAssets = [];
  int _photoCount = 0;
  int _videoCount = 0;
  int _screenshotCount = 0;

  @override
  void initState() {
    super.initState();
    _requestPermissionAndLoadMedia();
  }

  void _recalculateCounts() {
    int pCount = 0;
    int vCount = 0;
    int sCount = 0;

    for (final asset in _allAssets) {
      if (asset.type == AssetType.video) {
        vCount++;
      } else {
        pCount++;
        final title = (asset.title ?? '').toLowerCase();
        if (title.contains('screenshot') ||
            title.contains('screen') ||
            title.contains('截圖')) {
          sCount++;
        }
      }
    }

    _photoCount = pCount;
    _videoCount = vCount;
    _screenshotCount = sCount;
  }

  Future<void> _requestPermissionAndLoadMedia() async {
    setState(() => _isLoading = true);

    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend();

      if (ps.isAuth || ps.hasAccess) {
        setState(() => _hasPermission = true);

        final List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
          type: RequestType.common,
          filterOption: FilterOptionGroup(
            orders: [
              const OrderOption(
                type: OrderOptionType.createDate,
                asc: false,
              ),
            ],
          ),
        );

        if (albums.isNotEmpty) {
          final List<AssetEntity> media = await albums[0].getAssetListRange(
            start: 0,
            end: 500,
          );

          setState(() {
            _allAssets = media;
            _recalculateCounts();
          });
        }
      } else {
        setState(() => _hasPermission = false);
      }
    } catch (e) {
      debugPrint('讀取相簿發生錯誤: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<AssetEntity> get _filteredAssets {
    return _allAssets.where((asset) {
      if (_selectedFilter == 'all') return true;
      if (_selectedFilter == 'image') return asset.type == AssetType.image;
      if (_selectedFilter == 'video') return asset.type == AssetType.video;
      if (_selectedFilter == 'screenshot') {
        final title = (asset.title ?? '').toLowerCase();
        return asset.type == AssetType.image &&
            (title.contains('screenshot') ||
                title.contains('screen') ||
                title.contains('截圖'));
      }
      return true;
    }).toList();
  }

  Map<String, List<AssetEntity>> _groupAssetsByMonth(List<AssetEntity> assets) {
    final Map<String, List<AssetEntity>> grouped = {};
    final DateFormat formatter = DateFormat('yyyy年 M月');

    for (final asset in assets) {
      final dateKey = formatter.format(asset.createDateTime);
      grouped.putIfAbsent(dateKey, () => []).add(asset);
    }
    return grouped;
  }

  void _openFullScreenViewer(AssetEntity tappedAsset) {
    final currentList = _filteredAssets;
    final initialIndex = currentList.indexWhere((a) => a.id == tappedAsset.id);
    if (initialIndex == -1) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FullScreenMediaViewer(
          assets: currentList,
          initialIndex: initialIndex,
          onAssetDeleted: (deletedId) {
            setState(() {
              _allAssets.removeWhere((item) => item.id == deletedId);
              _recalculateCounts();
            });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF9333EA)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('SmartAlbum AI',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Text(
                  _hasPermission ? '已自動同步 ${_allAssets.length} 個檔案' : '等待相簿權限授權',
                  style: TextStyle(
                      fontSize: 11, color: colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '重新掃描手機相簿',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _requestPermissionAndLoadMedia,
          ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedNavIndex,
        onDestinationSelected: (idx) => setState(() => _selectedNavIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: '時間軸',
          ),
          NavigationDestination(
            icon: Icon(Icons.collections_outlined),
            selectedIcon: Icon(Icons.collections),
            label: '智慧相簿',
          ),
          NavigationDestination(
            icon: Icon(Icons.cleaning_services_outlined),
            selectedIcon: Icon(Icons.cleaning_services),
            label: '空間健檢',
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('正在自動掃描並整理手機相簿...',
                style: TextStyle(fontWeight: FontWeight.w500)),
          ],
        ),
      );
    }

    if (!_hasPermission) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.photo_library_outlined,
                  size: 72, color: Colors.grey),
              const SizedBox(height: 16),
              const Text(
                '需要相簿存取權限',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                '授權後，App 將會自動在手機本機端掃描您的相片與影片，並依時間與類型智慧分類。',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () async {
                  await PhotoManager.openSetting();
                },
                icon: const Icon(Icons.settings),
                label: const Text('前往系統設定開啟權限'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _requestPermissionAndLoadMedia,
                child: const Text('我已開啟，重新掃描'),
              ),
            ],
          ),
        ),
      );
    }

    switch (_selectedNavIndex) {
      case 0:
        return _buildTimelineView();
      case 1:
        return _buildAlbumsView();
      case 2:
        return _buildCleanView();
      default:
        return _buildTimelineView();
    }
  }

  Widget _buildTimelineView() {
    final grouped = _groupAssetsByMonth(_filteredAssets);
    final monthKeys = grouped.keys.toList();

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF7C3AED), Color(0xFFDB2777)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('本機自動整理完成',
                    style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 4),
                Text(
                  '${_allAssets.length} 個媒體項目',
