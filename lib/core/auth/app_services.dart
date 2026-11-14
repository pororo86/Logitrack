import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/shipment_repository.dart';
import '../../services/outbox/outbox_service.dart';
import '../../services/outbox/outbox_storage.dart';
import '../../services/tracking_service.dart';
import '../network/api_client.dart';
import '../network/connection_status.dart';
import '../storage/token_storage.dart';
import 'session.dart';

class AppServices {
  AppServices._(
    this.storage,
    this.connection,
    this.api,
    this.auth,
    this.shipments,
    this.session,
    this.tracking,
    this.outbox,
  );

  final TokenStorage storage;
  final ConnectionStatus connection;
  final ApiClient api;
  final AuthRepository auth;
  final ShipmentRepository shipments;
  final Session session;
  final TrackingService tracking;
  final OutboxService outbox;

  static AppServices? _instance;

  static AppServices get I {
    final instance = _instance;
    if (instance == null) {
      throw StateError(
        'AppServices belum diinisialisasi (panggil AppServices.use di main).',
      );
    }
    return instance;
  }

  static void use(AppServices services) => _instance = services;

  factory AppServices.create({
    TokenStorage? storage,
    Dio? dio,
    LocationSource? locationSource,
    OutboxStorage? outboxStorage,
  }) {
    final store = storage ?? SecureTokenStorage();
    final connection = ConnectionStatus();
    late final Session session;

    final api = ApiClient(
      storage: store,
      dio: dio,
      connection: connection,
      onUnauthorized: () => session.handleUnauthorized(),
    );
    final authRepository = AuthRepository(api, store);
    final shipmentRepository = ShipmentRepository(api);
    session = Session(repository: authRepository, storage: store);

    final tracking = TrackingService(
      source: locationSource ?? DeviceLocationSource(),
      repository: shipmentRepository,
    );

    final outbox = OutboxService(
      storage:
          outboxStorage ??
          (kIsWeb ? MemoryOutboxStorage() : FileOutboxStorage()),
      repository: shipmentRepository,
      userId: () => session.user?.id,
      isOnline: () => connection.online,
    );

    // Server mungkin belum tahu perjalanan sudah dimulai selama antrean belum terkirim.
    tracking.hasPendingWork = () => outbox.hasWork;

    session.addListener(() {
      if (session.status == SessionStatus.signedIn) {
        unawaited(outbox.flush());
      } else {
        unawaited(tracking.stop());
      }
    });

    // Koneksi pulih (permintaan apa pun berhasil): segera kirim antrean.
    connection.addListener(() {
      if (connection.online) unawaited(outbox.flush());
    });

    return AppServices._(
      store,
      connection,
      api,
      authRepository,
      shipmentRepository,
      session,
      tracking,
      outbox,
    );
  }
}
