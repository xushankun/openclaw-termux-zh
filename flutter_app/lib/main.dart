import 'package:flutter/material.dart';
import 'app.dart';
import 'services/gateway_endpoint.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 网关端口必须在任何页面启动网关之前解析好：共存包（.v4 / .test）
  // 默认走 19089，正式包走 18789。若解析晚于首帧，从"环境恢复"等
  // 非 splash 入口启动网关时会退回硬编码的 18789，撞上正式包。
  await GatewayEndpoint.load();

  runApp(const OpenClawApp());
}
