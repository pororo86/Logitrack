import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:gcmrlogistic/core/auth/app_services.dart';
import 'package:gcmrlogistic/core/network/api_client.dart';
import 'package:gcmrlogistic/core/storage/token_storage.dart';
import 'package:gcmrlogistic/data/repositories/shipment_repository.dart';
import 'package:gcmrlogistic/services/outbox/outbox_storage.dart';
import 'package:gcmrlogistic/services/tracking_service.dart';

class Reply {
  const Reply(this.status, this.body);

  final int status;
  final Map<String, dynamic> body;
}

Reply ok(Map<String, dynamic> data) =>
    Reply(200, {'success': true, 'message': 'ok', 'data': data});

class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  /// Boleh melempar DioException untuk meniru jaringan terputus.
  final Reply Function(RequestOptions options) handler;
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // Seperti adapter sungguhan: baca habis isi permintaan supaya berkas foto ditutup.
    // Tanpa ini Windows menahan berkas foto dan test gagal saat menghapusnya.
    if (requestStream != null) {
      await requestStream.drain<void>();
    }

    calls.add(options);
    final reply = handler(options);
    return ResponseBody.fromString(
      jsonEncode(reply.body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(FakeAdapter adapter) => Dio(
  BaseOptions(
    baseUrl: 'http://test/api',
    headers: {'Accept': 'application/json'},
  ),
)..httpClientAdapter = adapter;

AppServices buildServices(
  FakeAdapter adapter, {
  TokenStorage? storage,
  LocationSource? source,
}) {
  return AppServices.create(
    storage: storage ?? MemoryTokenStorage(),
    dio: _dio(adapter),
    locationSource: source,
    outboxStorage: MemoryOutboxStorage(),
  );
}

ShipmentRepository buildRepository(FakeAdapter adapter) => ShipmentRepository(
  ApiClient(storage: MemoryTokenStorage(), dio: _dio(adapter)),
);
