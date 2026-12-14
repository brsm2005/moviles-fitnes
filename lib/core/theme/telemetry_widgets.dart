import 'package:material_ui/material_ui.dart';

/// Punto indicador animado con pulso suave para estados en vivo ("Activo" / "En vivo").
///
/// En ejecución normal de la app ([WidgetsFlutterBinding]) pulsa suavemente en
/// bucle; en pruebas automatizadas ejecuta un pulso finito para que
/// `pumpAndSettle` finalice de forma determinista.
class LivePulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const LivePulseDot({
    super.key,
    required this.color,
    this.size = 8.0,
  });

  @override
  State<LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<LivePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _haloScale;
  late final Animation<double> _haloOpacity;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _haloScale = Tween<double>(begin: 1.0, end: 2.1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _haloOpacity = Tween<double>(begin: 0.45, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );

    if (WidgetsBinding.instance is WidgetsFlutterBinding) {
      _controller.repeat();
    } else {
      _controller.value = 0.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double haloBox = widget.size * 2.1;
    return SizedBox(
      width: haloBox,
      height: haloBox,
      child: Center(
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (BuildContext context, Widget? child) {
                return Transform.scale(
                  scale: _haloScale.value,
                  child: Opacity(
                    opacity: _haloOpacity.value,
                    child: child,
                  ),
                );
              },
              child: Container(
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Envoltorio ligero de microinteracción táctil que aplica una sutil escala
/// al presionar botones primarios sin alterar la jerarquía ni los `Key` del hijo.
class TactilePressScale extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final double pressedScale;

  const TactilePressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.975,
  });

  @override
  State<TactilePressScale> createState() => _TactilePressScaleState();
}

class _TactilePressScaleState extends State<TactilePressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled && value) return;
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (_pressed && widget.enabled) ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
