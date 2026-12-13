import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moai_pad/protocol/moai_pad_protocol.dart';

void main() {
  group('MoaiPadProtocol', () {
    test('parsea un beacon UDP válido de Moai TV', () {
      final raw = jsonEncode({
        'type': 'moai_pad_tv',
        'version': 1,
        'host': '192.168.1.49',
        'wsPort': 45100,
        'udpPort': 45101,
        'token': 'deadbeef',
        'game': 'Beneath a Steel Sky',
        'tvName': 'Chromecast',
      });

      final ep = MoaiTvEndpoint.tryParseBeacon(raw);
      expect(ep, isNotNull);
      expect(ep!.host, '192.168.1.49');
      expect(ep.wsPort, 45100);
      expect(ep.udpPort, 45101);
      expect(ep.token, 'deadbeef');
      expect(ep.gameName, 'Beneath a Steel Sky');
      expect(ep.wsUri.toString(), 'ws://192.168.1.49:45100/deadbeef/ws');
    });

    test('usa fallbackHost cuando el beacon omite host', () {
      final raw = jsonEncode({
        'type': 'moai_pad_tv',
        'wsPort': 45100,
        'udpPort': 45101,
        'token': 'abcd1234',
      });

      final ep = MoaiTvEndpoint.tryParseBeacon(
        raw,
        fallbackHost: '192.168.1.50',
      );
      expect(ep, isNotNull);
      expect(ep!.host, '192.168.1.50');
      expect(ep.gameName, 'Aventura');
    });

    test('descarta beacons inválidos o de otro tipo', () {
      expect(MoaiTvEndpoint.tryParseBeacon('no es json'), isNull);
      expect(
        MoaiTvEndpoint.tryParseBeacon(jsonEncode({'type': 'otro'})),
        isNull,
      );
      expect(
        MoaiTvEndpoint.tryParseBeacon(
          jsonEncode({'type': 'moai_pad_tv', 'wsPort': 0, 'token': 'abc'}),
        ),
        isNull,
      );
    });

    test('formatea comandos de movimiento, botones y acciones', () {
      expect(MoaiPadProtocol.moveWs(3.25, -1.5), 'm 3.3 -1.5');
      expect(MoaiPadProtocol.moveUdp('tok', 1.0, -2.0), 'tok m 1.0 -2.0');
      expect(MoaiPadProtocol.buttonsWs(1), 'b 1');
      expect(MoaiPadProtocol.buttonsWs(2), 'b 2');
      expect(MoaiPadProtocol.buttonsWs(3), 'b 3');
      expect(MoaiPadProtocol.actionWs(MoaiPadProtocol.actionSkip), 'a skip');
      expect(MoaiPadProtocol.actionWs(MoaiPadProtocol.actionMenu), 'a menu');
    });
  });
}
