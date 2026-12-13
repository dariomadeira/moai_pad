import 'dart:convert';

/// Protocolo compartido entre `moai3` (TV) y `moai_pad` (teléfono).
///
/// - Descubrimiento LAN: UDP en [discoveryPort] (41234). El teléfono manda
///   [discoverPacket] por broadcast y el TV responde (y anuncia cada 1.5 s)
///   con un JSON [MoaiTvEndpoint].
/// - Movimiento de cursor: UDP directo al `udpPort` del TV con formato
///   `<token> m <dx> <dy>` (y fallback por WebSocket `m <dx> <dy>`).
/// - Botones y acciones confiables: WebSocket `ws://<host>:<wsPort>/<token>/ws`
///   con `b <mask>` (1 = clic izq., 2 = clic der.) y `a <skip|menu>`.
class MoaiPadProtocol {
  const MoaiPadProtocol._();

  static const int discoveryPort = 41234;
  static const int protocolVersion = 1;
  static const String discoverPacket = 'MOAI_PAD_DISCOVER';
  static const String beaconType = 'moai_pad_tv';

  static const int buttonLeft = 1;
  static const int buttonRight = 2;

  static const String actionSkip = 'skip';
  static const String actionMenu = 'menu';

  static String moveWs(double dx, double dy) =>
      'm ${dx.toStringAsFixed(1)} ${dy.toStringAsFixed(1)}';

  static String moveUdp(String token, double dx, double dy) =>
      '$token m ${dx.toStringAsFixed(1)} ${dy.toStringAsFixed(1)}';

  static String buttonsWs(int mask) => 'b ${mask & 3}';

  static String actionWs(String action) => 'a $action';
}

/// Un TV con Moai3 corriendo una aventura en la red local.
class MoaiTvEndpoint {
  const MoaiTvEndpoint({
    required this.host,
    required this.wsPort,
    required this.udpPort,
    required this.token,
    required this.gameName,
    required this.tvName,
    required this.lastSeen,
  });

  final String host;
  final int wsPort;
  final int udpPort;
  final String token;
  final String gameName;
  final String tvName;
  final DateTime lastSeen;

  String get id => '$host:$wsPort';

  Uri get wsUri => Uri(
        scheme: 'ws',
        host: host,
        port: wsPort,
        path: '/$token/ws',
      );

  MoaiTvEndpoint copyWith({
    String? gameName,
    String? tvName,
    DateTime? lastSeen,
  }) =>
      MoaiTvEndpoint(
        host: host,
        wsPort: wsPort,
        udpPort: udpPort,
        token: token,
        gameName: gameName ?? this.gameName,
        tvName: tvName ?? this.tvName,
        lastSeen: lastSeen ?? this.lastSeen,
      );

  /// Parsea un beacon JSON recibido por UDP. Devuelve `null` si no es válido.
  static MoaiTvEndpoint? tryParseBeacon(
    String raw, {
    String? fallbackHost,
    DateTime? now,
  }) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['type'] != MoaiPadProtocol.beaconType) return null;

      final host = (decoded['host'] as String?)?.trim();
      final resolvedHost = (host != null && host.isNotEmpty)
          ? host
          : (fallbackHost ?? '');
      final wsPort = (decoded['wsPort'] as num?)?.toInt() ?? 0;
      final udpPort = (decoded['udpPort'] as num?)?.toInt() ?? 0;
      final token = (decoded['token'] as String?)?.trim() ?? '';
      if (resolvedHost.isEmpty || wsPort <= 0 || token.isEmpty) return null;

      final game = (decoded['game'] as String?)?.trim();
      final tvName = (decoded['tvName'] as String?)?.trim();

      return MoaiTvEndpoint(
        host: resolvedHost,
        wsPort: wsPort,
        udpPort: udpPort,
        token: token,
        gameName: (game != null && game.isNotEmpty) ? game : 'Aventura',
        tvName: (tvName != null && tvName.isNotEmpty) ? tvName : 'Moai TV',
        lastSeen: now ?? DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }
}
