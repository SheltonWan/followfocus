import 'package:go_router/go_router.dart';
import 'package:followfocus/screens/home_screen.dart';
import 'package:followfocus/screens/editor_screen.dart';
import 'package:followfocus/screens/export_screen.dart';
import 'package:followfocus/utils/constants.dart';

/// 应用路由配置
final GoRouter appRouter = GoRouter(
  initialLocation: AppConstants.homeRoute,
  routes: [
    GoRoute(
      path: AppConstants.homeRoute,
      name: 'home',
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: AppConstants.editorRoute,
      name: 'editor',
      builder: (context, state) => const EditorScreen(),
    ),
    GoRoute(
      path: AppConstants.exportRoute,
      name: 'export',
      builder: (context, state) => const ExportScreen(),
    ),
  ],
);
