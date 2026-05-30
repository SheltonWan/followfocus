import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:go_router/go_router.dart';
import 'package:followfocus/providers/video_provider.dart';
import 'package:followfocus/utils/constants.dart';

/// 首页 — 入口页面
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ImagePicker _picker = ImagePicker();

  Future<void> _pickVideo() async {
    HapticFeedback.mediumImpact();

    // 检查权限
    final status = await Permission.photos.request();
    if (!status.isGranted) {
      if (mounted) {
        if (status.isPermanentlyDenied) {
          _showPermissionDialog();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('需要相册权限才能选择视频')),
          );
        }
      }
      return;
    }

    // 打开系统视频选择器
    final XFile? video = await _picker.pickVideo(source: ImageSource.gallery);
    if (video == null || !mounted) return;

    // 检查格式
    final extension = video.path.split('.').last.toLowerCase();
    if (!AppConstants.supportedVideoExtensions.contains(extension)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('暂不支持此视频格式，请选择 MP4 或 MOV')),
        );
      }
      return;
    }

    // 加载视频并导航到编辑页
    try {
      await ref.read(videoProvider.notifier).loadVideo(video.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('视频加载失败: $e')),
        );
      }
      return;
    }

    final videoState = ref.read(videoProvider);
    debugPrint(
      '[HomeScreen] loadVideo 完成后状态: status=${videoState.status.name}, '
      'hasVideo=${videoState.video != null}, mounted=$mounted',
    );

    if (videoState.status == VideoStateStatus.ready && mounted) {
      debugPrint('[HomeScreen] 准备导航到编辑页: ${AppConstants.editorRoute}');
      GoRouter.of(context).go(AppConstants.editorRoute);
      debugPrint('[HomeScreen] GoRouter.go() 调用完成');
    } else if (videoState.status == VideoStateStatus.error && mounted) {
      debugPrint('[HomeScreen] 视频加载错误: ${videoState.errorMessage}');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(videoState.errorMessage ?? '视频加载失败')),
      );
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('需要相册权限'),
        content: const Text('FollowFocus 需要访问您的相册来选择视频。请在系统设置中开启相册权限。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              openAppSettings();
            },
            child: const Text('前往设置'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final videoState = ref.watch(videoProvider);
    final isLoading = videoState.status == VideoStateStatus.loading;

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(flex: 2),
                    // Logo
                    Icon(
                      Icons.center_focus_strong,
                      size: 80,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      AppConstants.appName,
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppConstants.tagline,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: theme.colorScheme.onSurface.withAlpha(179),
                      ),
                    ),
                    const Spacer(flex: 1),
                    // 选择视频按钮
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: FilledButton.icon(
                        onPressed: isLoading ? null : _pickVideo,
                        icon: const Icon(Icons.video_library_outlined),
                        label: const Text('选择视频'),
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(flex: 1),
                    // 最近项目
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '最近项目',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurface.withAlpha(128),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // 空状态
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: theme.colorScheme.outline.withAlpha(77),
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.movie_creation_outlined,
                            size: 48,
                            color: theme.colorScheme.onSurface.withAlpha(77),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '暂无处理记录',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface.withAlpha(128),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '选择一段视频开始',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface.withAlpha(100),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(flex: 2),
                  ],
                ),
              ),
            ),
          ),
          // Loading 遮罩
          if (isLoading)
            _buildLoadingOverlay(theme),
        ],
      ),
    );
  }

  Widget _buildLoadingOverlay(ThemeData theme) {
    return Container(
      color: Colors.black54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            const Text(
              '正在读取视频信息…',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 20),
            TextButton(
              onPressed: () {
                ref.read(videoProvider.notifier).reset();
              },
              child: const Text('取消', style: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
      ),
    );
  }
}
