import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Superficie táctil de baja latencia (`Listener` raw):
/// - Arrastrar 1 dedo: mueve el cursor con velocidad uniforme X/Y + aceleración
///   suave (nunca se bloquea si la palma roza un borde).
/// - Halo visual suave siguiendo el dedo mediante [ValueNotifier] (sin
///   reconstruir el árbol con `setState` en cada evento táctil).
/// - Toque breve 1 dedo: clic izquierdo.
/// - Toque breve 2 dedos: clic derecho.
class TouchpadSurface extends StatefulWidget {
  const TouchpadSurface({
    super.key,
    required this.connected,
    required this.statusLabel,
    this.subtitle,
    required this.onMove,
    required this.onLeftClick,
    required this.onRightClick,
  });

  final bool connected;
  final String statusLabel;
  final String? subtitle;
  final void Function(double dx, double dy) onMove;
  final VoidCallback onLeftClick;
  final VoidCallback onRightClick;

  @override
  State<TouchpadSurface> createState() => _TouchpadSurfaceState();
}

class _TouchpadSurfaceState extends State<TouchpadSurface> {
  /// Multiplicador base parejo en X/Y (acelera suavemente hasta 3.0x).
  static const double _baseGain = 1.25;
  static const Duration _sendInterval = Duration(milliseconds: 16);

  final Map<int, Offset> _activePointers = {};
  final ValueNotifier<Offset?> _visualTouch = ValueNotifier<Offset?>(null);
  DateTime? _gestureStart;
  DateTime? _lastMoveTime;
  double _totalMove = 0;
  int _maxFingers = 0;

  double _accumDx = 0;
  double _accumDy = 0;
  Timer? _flushTimer;

  @override
  void dispose() {
    _flushTimer?.cancel();
    _visualTouch.dispose();
    super.dispose();
  }

  void _scheduleFlush() {
    if (_flushTimer != null) return;
    _flushTimer = Timer(_sendInterval, _flushMove);
  }

  void _flushMove() {
    _flushTimer?.cancel();
    _flushTimer = null;
    final dx = _accumDx;
    final dy = _accumDy;
    if (dx == 0 && dy == 0) return;
    _accumDx = 0;
    _accumDy = 0;
    widget.onMove(dx, dy);
  }

  void _onPointerDown(PointerDownEvent e) {
    if (!widget.connected) return;
    _activePointers[e.pointer] = e.localPosition;
    if (_activePointers.length == 1) {
      _gestureStart = DateTime.now();
      _lastMoveTime = _gestureStart;
      _totalMove = 0;
      _maxFingers = 1;
    } else if (_activePointers.length > _maxFingers) {
      _maxFingers = _activePointers.length;
    }
    _visualTouch.value = e.localPosition;
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!widget.connected) return;
    final prev = _activePointers[e.pointer];
    _activePointers[e.pointer] = e.localPosition;
    if (prev == null) return;

    _visualTouch.value = e.localPosition;

    final delta = e.localPosition - prev;
    final dist = delta.distance;
    if (dist <= 0) return;

    _totalMove += dist;

    final now = DateTime.now();
    final dtMs = (_lastMoveTime == null
            ? 16
            : now.difference(_lastMoveTime!).inMicroseconds / 1000.0)
        .clamp(2.0, 60.0);
    _lastMoveTime = now;

    // Curva de aceleración tipo trackpad de notebook:
    // - despacio (< 160 dp/s): 1.25x (precisión fina)
    // - rápido (hasta ~1400 dp/s): sube suavemente hasta 3.0x
    final speedDpPerSec = (dist / dtMs) * 1000.0;
    final accelT = ((speedDpPerSec - 160.0) / 1240.0).clamp(0.0, 1.0);
    final gain = _baseGain + accelT * 1.75;

    _accumDx += delta.dx * gain;
    _accumDy += delta.dy * gain;
    _scheduleFlush();
  }

  void _onPointerUpOrCancel(int pointer, {required bool canceled}) {
    _activePointers.remove(pointer);
    if (_activePointers.isNotEmpty) return;

    _flushMove();
    _visualTouch.value = null;

    final start = _gestureStart;
    final maxFingers = _maxFingers;
    final totalMove = _totalMove;

    _gestureStart = null;
    _lastMoveTime = null;
    _totalMove = 0;
    _maxFingers = 0;

    if (canceled || !widget.connected || start == null) return;
    final elapsed = DateTime.now().difference(start).inMilliseconds;
    final maxTapMove = maxFingers >= 2 ? 22.0 : 14.0;
    if (elapsed <= 240 && totalMove < maxTapMove) {
      if (maxFingers >= 2) {
        HapticFeedback.mediumImpact();
        widget.onRightClick();
      } else {
        HapticFeedback.lightImpact();
        widget.onLeftClick();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dotColor =
        widget.connected ? const Color(0xFF4ADE80) : const Color(0xFFFBBF24);

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: (e) => _onPointerUpOrCancel(e.pointer, canceled: false),
      onPointerCancel: (e) => _onPointerUpOrCancel(e.pointer, canceled: true),
      child: ValueListenableBuilder<Offset?>(
        valueListenable: _visualTouch,
        builder: (context, touch, staticCenter) {
          final active = touch != null;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: const Color(0xFF131824),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: active
                    ? scheme.primary.withValues(alpha: 0.55)
                    : const Color(0xFF252D40),
                width: 1.5,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                staticCenter!,
                if (touch != null)
                  Positioned(
                    left: touch.dx - 32,
                    top: touch.dy - 32,
                    child: IgnorePointer(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              scheme.primary.withValues(alpha: 0.34),
                              scheme.primary.withValues(alpha: 0.08),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.55, 1.0],
                          ),
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.65),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
        child: Center(
          child: IgnorePointer(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotColor,
                        boxShadow: [
                          BoxShadow(
                            color: dotColor.withValues(alpha: 0.45),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      widget.statusLabel,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
                if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    widget.subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.30),
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
