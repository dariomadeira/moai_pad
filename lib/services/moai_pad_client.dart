import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:moai_pad/protocol/moai_pad_protocol.dart';

enum PadConnectionState {
  disconnected,
  connecting,
  connected,
}

/// Cliente de baja latencia para `moai3`:
/// - WebSocket para estado en vivo, clics y acciones (Saltear / Menú).
/// - UDP directo para deltas de movimiento (con fallback automático a WS).
class MoaiPadClient extends ChangeNotifier {
  WebSocket? _ws;
  MoaiTvEndpoint? _endpoint;
  Timer? _reconnectTimer;
  bool _manualDisconnect = false;

  PadConnectionState _state = PadConnectionState.disconnected;
  int _buttons = 0;
  double _sensitivity = 1.0;

  PadConnectionState get state => _state;
  bool get isConnected => _state == PadConnectionState.connected;
  MoaiTvEndpoint? get endpoint => _endpoint;
  double get sensitivity => _sensitivity;

  set sensitivity(double value) {
    final clamped = value.clamp(0.3, 2.5);
    if ((clamped - _sensitivity).abs() < 0.001) return;
    _sensitivity = clamped;
    notifyListeners();
  }

  Future<void> connect(MoaiTvEndpoint target) async {
    if (_endpoint?.id == target.id &&
        _endpoint?.token == target.token &&
        (_state == PadConnectionState.connected ||
            _state == PadConnectionState.connecting)) {
      return;
    }
    await disconnect(manual: false);
    _manualDisconnect = false;
    _endpoint = target;
    await _openConnection();
  }

  Future<void> _openConnection() async {
    final target = _endpoint;
    if (target == null || _manualDisconnect) return;

    _state = PadConnectionState.connecting;
    notifyListeners();

    try {
      final ws = await WebSocket.connect(target.wsUri.toString())
          .timeout(const Duration(seconds: 4));
      if (_manualDisconnect || _endpoint?.id != target.id) {
        await ws.close();
        return;
      }
      ws.pingInterval = const Duration(seconds: 5);
      _ws = ws;
      _state = PadConnectionState.connected;
      notifyListeners();

      ws.listen(
        (_) {},
        onDone: () => _handleDrop(ws),
        onError: (_) => _handleDrop(ws),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _handleDrop(WebSocket dropped) {
    if (_ws != dropped) return;
    _ws = null;
    _buttons = 0;
    if (_manualDisconnect) {
      _state = PadConnectionState.disconnected;
      notifyListeners();
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manualDisconnect || _endpoint == null) {
      _state = PadConnectionState.disconnected;
      notifyListeners();
      return;
    }
    _state = PadConnectionState.connecting;
    notifyListeners();
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(milliseconds: 1200), () {
      unawaited(_openConnection());
    });
  }

  /// Envía movimiento relativo en píxeles por el WebSocket ya abierto en LAN
  /// (confiable al 100 %, sin riesgo de que el router/TV descarte UDP efímero).
  void sendMove(double dx, double dy) {
    if (!isConnected) return;
    final sx = dx * _sensitivity;
    final sy = dy * _sensitivity;
    if (sx == 0 && sy == 0) return;
    _sendWs(MoaiPadProtocol.moveWs(sx, sy));
  }

  /// Marca un botón como presionado o soltado (`buttonLeft` o `buttonRight`).
  void setButton(int buttonBit, {required bool pressed}) {
    final next = pressed ? (_buttons | buttonBit) : (_buttons & ~buttonBit);
    if (next == _buttons) return;
    _buttons = next;
    _sendWs(MoaiPadProtocol.buttonsWs(_buttons));
  }

  /// Clic breve (presiona y suelta a los 70 ms).
  void click(int buttonBit) {
    if (!isConnected) return;
    setButton(buttonBit, pressed: true);
    Timer(const Duration(milliseconds: 70), () {
      setButton(buttonBit, pressed: false);
    });
  }

  /// Envía una acción de aventura (`skip` o `menu`).
  void sendAction(String action) {
    if (!isConnected) return;
    _sendWs(MoaiPadProtocol.actionWs(action));
  }

  void _sendWs(String msg) {
    final ws = _ws;
    if (ws != null && ws.readyState == WebSocket.open) {
      ws.add(msg);
    }
  }

  Future<void> disconnect({bool manual = true}) async {
    _manualDisconnect = manual;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_buttons != 0) {
      _buttons = 0;
      _sendWs(MoaiPadProtocol.buttonsWs(0));
    }
    final ws = _ws;
    _ws = null;
    if (ws != null) {
      try {
        await ws.close();
      } catch (_) {}
    }
    if (manual) {
      _endpoint = null;
      _state = PadConnectionState.disconnected;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(disconnect(manual: true));
    super.dispose();
  }
}
