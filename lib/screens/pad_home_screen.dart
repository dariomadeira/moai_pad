import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moai_pad/protocol/moai_pad_protocol.dart';
import 'package:moai_pad/services/moai_pad_client.dart';
import 'package:moai_pad/services/tv_discovery_service.dart';
import 'package:moai_pad/widgets/touchpad_surface.dart';

class PadHomeScreen extends StatefulWidget {
  const PadHomeScreen({super.key});

  @override
  State<PadHomeScreen> createState() => _PadHomeScreenState();
}

class _PadHomeScreenState extends State<PadHomeScreen>
    with WidgetsBindingObserver {
  final _discovery = TvDiscoveryService();
  final _client = MoaiPadClient();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _discovery.addListener(_onDiscoveryChanged);
    _client.addListener(_onClientChanged);
    unawaited(_discovery.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      unawaited(_discovery.start());
      _discovery.probeNow();
    }
  }

  void _onDiscoveryChanged() {
    final list = _discovery.endpoints;
    if (list.isEmpty) {
      if (mounted) setState(() {});
      return;
    }

    if (_client.state == PadConnectionState.disconnected) {
      unawaited(_client.connect(list.first));
    } else if (_client.endpoint != null) {
      // Si el TV reinició la aventura con otro token/puerto, reconectar.
      final match = list.where((e) => e.host == _client.endpoint!.host);
      if (match.isNotEmpty &&
          (match.first.token != _client.endpoint!.token ||
              match.first.wsPort != _client.endpoint!.wsPort)) {
        unawaited(_client.connect(match.first));
      }
    }
    if (mounted) setState(() {});
  }

  void _onClientChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _exitApp() async {
    HapticFeedback.selectionClick();
    await _client.disconnect(manual: true);
    await SystemNavigator.pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _discovery.removeListener(_onDiscoveryChanged);
    _client.removeListener(_onClientChanged);
    _discovery.dispose();
    _client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connected = _client.isConnected;
    final endpoint = _client.endpoint;

    final statusLabel = connected
        ? 'Conectado'
        : (_client.state == PadConnectionState.connecting
            ? 'Conectando…'
            : 'Desconectado');
    final subtitle = connected
        ? (endpoint?.gameName.isNotEmpty == true ? endpoint!.gameName : null)
        : 'Abrí una aventura en Moai TV';

    return Scaffold(
      backgroundColor: const Color(0xFF0B0E14),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Stack(
            fit: StackFit.expand,
            children: [
              TouchpadSurface(
                connected: connected,
                statusLabel: statusLabel,
                subtitle: subtitle,
                onMove: _client.sendMove,
                onLeftClick: () => _client.click(MoaiPadProtocol.buttonLeft),
                onRightClick: () => _client.click(MoaiPadProtocol.buttonRight),
              ),
              // Botón discreto pero cómodo para salir, en la esquina superior derecha.
              Positioned(
                top: 12,
                right: 12,
                child: Material(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: CircleBorder(
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.16),
                      width: 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _exitApp,
                    child: SizedBox(
                      width: 42,
                      height: 42,
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: Colors.white.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
