import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:followfocus/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // 锁定竖屏方向
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // 设置状态栏样式
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const FollowFocusApp());
}
