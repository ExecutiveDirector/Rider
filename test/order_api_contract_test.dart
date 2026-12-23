import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final repository = File('lib/data/repositories/order_repository.dart').readAsStringSync();
  final constants = File('lib/core/constants/api_constants.dart').readAsStringSync();

  test('rider order collection paths stay aligned with the API base', () {
    expect(constants, contains("static const String activeOrders = '/riders/orders/active';"));
    expect(constants, contains("static const String completedOrders = '/riders/orders/completed';"));
    expect(constants, contains("static const String ordersBase = '/riders/orders';"));
  });

  test('accept and decline use the backend POST actions and decline payload', () {
    expect(repository, contains(r"_api.post('${ApiConstants.ordersBase}/$orderId/accept')"));
    expect(repository, contains("_api.post("));
    expect(repository, contains(r"'${ApiConstants.ordersBase}/$orderId/decline'"));
    expect(repository, contains("'reason': reason ?? 'Rider unavailable'"));
  });

  test('pickup, delivery and COD actions use their expected HTTP methods', () {
    expect(repository, contains(r"_api.post('${ApiConstants.ordersBase}/$orderId/pickup')"));
    expect(repository, contains(r"_api.patch('${ApiConstants.ordersBase}/$orderId/deliver')"));
    expect(repository, contains(r"_api.post('${ApiConstants.ordersBase}/$orderId/request-mpesa')"));
    expect(repository, contains(r"_api.get('${ApiConstants.ordersBase}/$orderId/cod-payment')"));
  });

  test('proof delivery retains multipart upload and the delivery endpoint', () {
    expect(repository, contains(r"final path = '${ApiConstants.ordersBase}/$orderId/deliver';"));
    expect(repository, contains("MultipartFile.fromFile("));
    expect(repository, contains("_api.patch(path, data: body)"));
  });
}
