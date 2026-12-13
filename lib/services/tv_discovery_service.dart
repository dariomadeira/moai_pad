import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:moai_pad/protocol/moai_pad_protocol.dart';

/// Descubre TVs con Moai3 en la red local usando UDP broadcast (sin permisos
/// especiales ni mDNS nativo).
class TvDiscoveryService extends ChangeNotifier {
  RawDatagramSocket? _listenSocket;
  RawDatagramSocket? _probeSocket;
  Timer? _probeTimer;
  Timer? _pruneTimer;

  final Map<String, MoaiTvEndpoint> _endpoints = {};
  bool _running = false;
  String? lastError;

  List<MoaiTvEndpoint> get endpoints => _endpoints.values.toList()
    ..sort((a, b) => b.lastSeen.compareTo(a.lastSeen));

  bool get isRunning => _running;

  Future<void> start() async {
    if (_running) return;
    _running = true;
    lastError = null;
    notifyListeners();

    try {
      // Socket de envío/recepción efímero: siempre funciona incluso si otro
      // proceso ya ocupa el puerto 41234.
      _probeSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0)
        ..broadcastEnabled = true;
      _probeSocket!.listen(_onDatagram(_probeSocket!));

      // También escuchamos beacons pasivos en el puerto fijo 41234.
      try {
        _listenSocket = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          MoaiPadProtocol.discoveryPort,
          reuseAddress: true,
        )..broadcastEnabled = true;
        _listenSocket!.listen(_onDatagram(_listenSocket!));
      } catch (_) {
        // Si el puerto 41234 ya estaba en uso, las respuestas al probe alcanzan.
      }

      _sendProbe();
      _probeTimer = Timer.periodic(
        const Duration(milliseconds: 1200),
        (_) => _sendProbe(),
      );
      _pruneTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => _pruneStale(),
      );
    } catch (e) {
      lastError = 'No se pudo abrir la red local: $e';
      notifyListeners();
    }
  }

  /// Fuerza un sondeo inmediato (opcionalmente dirigido a una IP puntual).
  void probeNow({String? directHost}) {
    _sendProbe(directHost: directHost);
  }

  void _sendProbe({String? directHost}) {
    final sock = _probeSocket;
    if (sock == null) return;
    final payload = utf8.encode(MoaiPadProtocol.discoverPacket);
    try {
      sock.send(
        payload,
        InternetAddress('255.255.255.255'),
        MoaiPadProtocol.discoveryPort,
      );
    } catch (_) {}
    if (directHost != null && directHost.trim().isNotEmpty) {
      final addr = InternetAddress.tryParse(directHost.trim());
      if (addr != null) {
        try {
          sock.send(payload, addr, MoaiPadProtocol.discoveryPort);
        } catch (_) {}
      }
    }
  }

  void Function(RawSocketEvent) _onDatagram(RawDatagramSocket sock) {
    return (RawSocketEvent event) {
      if (event != RawSocketEvent.read) return;
      final dg = sock.receive();
      if (dg == null) return;
      final raw = utf8.decode(dg.data, allowMalformed: true).trim();
      final ep = MoaiTvEndpoint.tryParseBeacon(
        raw,
        fallbackHost: dg.address.address,
      );
      if (ep == null) return;
      final prev = _endpoints[ep.id];
      _endpoints[ep.id] = ep;
      if (prev == null ||
          prev.gameName != ep.gameName ||
          prev.token != ep.token) {
        notifyListeners();
      }
    };
  }

  void _pruneStale() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 7));
    final before = _endpoints.length;
    _endpoints.removeWhere((_, ep) => ep.lastSeen.isBefore(cutoff));
    if (_endpoints.length != before) {
      notifyListeners();
    }
  }

  Future<void> stop() async {
    _running = false;
    _probeTimer?.cancel();
    _probeTimer = null;
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _probeSocket?.close();
    _probeSocket = null;
    _listenSocket?.close();
    _listenSocket = null;
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }
}
