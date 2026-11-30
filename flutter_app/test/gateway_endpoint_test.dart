import 'package:flutter_test/flutter_test.dart';
import 'package:openclaw/constants.dart';
import 'package:openclaw/services/gateway_endpoint.dart';

void main() {
  tearDown(GatewayEndpoint.reset);

  test('默认使用内置端口', () {
    GatewayEndpoint.reset();
    expect(GatewayEndpoint.port, AppConstants.gatewayPort);
    expect(
      GatewayEndpoint.url,
      'http://${AppConstants.gatewayHost}:${AppConstants.gatewayPort}',
    );
  });

  test('改端口后所有派生地址同步更新', () {
    GatewayEndpoint.setPort(19089);
    expect(GatewayEndpoint.port, 19089);
    expect(GatewayEndpoint.url, 'http://${AppConstants.gatewayHost}:19089');
    expect(GatewayEndpoint.baseUri.port, 19089);
    expect(GatewayEndpoint.rootUri.toString(), endsWith(':19089/'));
  });

  test('超出范围的端口被钳制到合法区间', () {
    GatewayEndpoint.setPort(80);
    expect(GatewayEndpoint.port, 1024);

    GatewayEndpoint.setPort(70000);
    expect(GatewayEndpoint.port, 65535);
  });
}
