import 'package:flutter/foundation.dart';

/// Apakah server terjangkau. Diperbarui dari hasil setiap permintaan API:
/// jawaban apa pun dari server (termasuk galat 4xx) berarti terjangkau.
class ConnectionStatus extends ChangeNotifier {
  bool _online = true;
  DateTime? _lastOnlineAt;

  bool get online => _online;
  DateTime? get lastOnlineAt => _lastOnlineAt;

  void report({required bool reachable}) {
    if (reachable) _lastOnlineAt = DateTime.now();
    if (_online == reachable) return;

    _online = reachable;
    notifyListeners();
  }
}
