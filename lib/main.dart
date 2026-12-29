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

          int pCount = 0;
          int vCount = 0;
          int sCount = 0;

          for (final asset in media) {
            if (asset.type == AssetType.video) {
              vCount++;
            } else {
              pCount++;
              final title = (asset.title ?? '').toLowerCase();
              if (title.contains('screenshot') || title.contains('screen') || title.contains('截圖')) {
                sCount++;
              }
            }
          }

          setState(() {
            _allAssets = media;
            _photoCount = pCount;
            _videoCount = vCount;
            _screenshotCount = sCount;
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
            (title.contains('screenshot') || title.contains('screen') || title.contains('截圖'));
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
                const Text('SmartAlbum AI', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Text(
                  _hasPermission ? '已自動同步 ${_allAssets.length} 個檔案' : '等待相簿權限授權',
                  style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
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
            Text('正在自動掃描並整理手機相簿...', style: TextStyle(fontWeight: FontWeight.w500)),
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
              const Icon(Icons.photo_library_outlined, size: 72, color: Colors.grey),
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
                const Text('本機自動整理完成', style: TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 4),
                Text(
                  '${_allAssets.length} 個媒體項目',
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const Divider(color: Colors.white24, height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('📷 $_photoCount 張照片', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Text('🎬 $_videoCount 部影片', style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Text('📱 $_screenshotCount 張截圖', style: const TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _buildFilterChip('all', '全部'),
                _buildFilterChip('image', '照片'),
                _buildFilterChip('video', '影片'),
                _buildFilterChip('screenshot', '螢幕截圖'),
              ],
            ),
          ),
        ),
        for (final month in monthKeys) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(month, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Text('${grouped[month]!.length} 項', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final asset = grouped[month]![index];
                  return _MediaThumbnailTile(asset: asset);
                },
                childCount: grouped[month]!.length,
              ),
            ),
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }

  Widget _buildFilterChip(String key, String label) {
    final isSelected = _selectedFilter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) => setState(() => _selectedFilter = key),
      ),
    );
  }

  Widget _buildAlbumsView() {
    final categories = [
      {'title': '精選照片', 'count': _photoCount, 'icon': Icons.camera_alt, 'color': Colors.blue, 'filter': 'image'},
      {'title': '影片庫', 'count': _videoCount, 'icon': Icons.videocam, 'color': Colors.pink, 'filter': 'video'},
      {'title': '螢幕截圖', 'count': _screenshotCount, 'icon': Icons.screenshot, 'color': Colors.teal, 'filter': 'screenshot'},
      {'title': '所有項目', 'count': _allAssets.length, 'icon': Icons.folder_copy, 'color': Colors.indigo, 'filter': 'all'},
    ];

    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.15,
      ),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final item = categories[index];
        final color = item['color'] as Color;
        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            setState(() {
              _selectedFilter = item['filter'] as String;
              _selectedNavIndex = 0;
            });
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withOpacity(0.25)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                CircleAvatar(
                  backgroundColor: color,
                  child: Icon(item['icon'] as IconData, color: Colors.white),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item['title'] as String, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    Text('${item['count']} 個檔案', style: TextStyle(fontSize: 12, color: color)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCleanView() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Icon(Icons.verified_user, size: 52, color: Colors.green),
                const SizedBox(height: 12),
                const Text('本機端隱私安全掃描', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(
                  '所有相片與影片分析皆在您的手機內直接完成，不會上傳任何檔案到雲端。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          tileColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.4),
          leading: const Icon(Icons.video_file, color: Colors.blue),
          title: const Text('影片檔案清單'),
          subtitle: Text('共有 $_videoCount 部影片可檢查是否佔用過多空間'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            setState(() {
              _selectedFilter = 'video';
              _selectedNavIndex = 0;
            });
          },
        ),
        const SizedBox(height: 8),
        ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          tileColor: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.4),
          leading: const Icon(Icons.screenshot, color: Colors.teal),
          title: const Text('螢幕截圖清理'),
          subtitle: Text('共有 $_screenshotCount 張截圖，建議定期整理'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            setState(() {
              _selectedFilter = 'screenshot';
              _selectedNavIndex = 0;
            });
          },
        ),
      ],
    );
  }
}

class _MediaThumbnailTile extends StatelessWidget {
  final AssetEntity asset;

  const _MediaThumbnailTile({required this.asset});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: asset.thumbnailDataWithSize(const ThumbnailSize(250, 250)),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done && snapshot.data != null) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(snapshot.data!, fit: BoxFit.cover),
                if (asset.type == AssetType.video)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.play_arrow, color: Colors.white, size: 12),
                          Text(
                            _formatDuration(asset.duration),
                            style: const TextStyle(color: Colors.white, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        }
        return Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
          ),
        );
      },
    );
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString();
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
