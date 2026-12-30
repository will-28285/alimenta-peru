import 'dart:async';
import 'package:flutter/material.dart';
import 'package:alimentaperu_app/data/services/connectivity_service.dart';

/// Estado de la red para avisar a la usuaria que trabaja sin conexión.
/// La sincronización la hace el SyncEngine al volver la señal.
class ConexionViewModel extends ChangeNotifier {
  ConexionViewModel(this._connectivity) {
    _connectivity.isOnline.then(_actualizar);
    _sub = _connectivity.onStatus.listen(_actualizar);
  }

  final ConnectivityService _connectivity;
  StreamSubscription<bool>? _sub;

  bool _online = true;
  bool get online => _online;

  void _actualizar(bool online) {
    if (online == _online) return;
    _online = online;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
