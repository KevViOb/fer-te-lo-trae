import 'package:flutter/material.dart';

import 'rastro_de_fallo.dart';

/// Pide que no se pueda capturar la pantalla mientras se muestra algo que no debe quedar en una
/// foto.
class SinCapturas extends StatefulWidget {
  const SinCapturas({
    required this.bloquear,
    required this.builder,
    this.activo = true,
    this.siFallaSeMuestra = true,
    super.key,
  });

  /// Cada `true` se compensa con un `false`.
  final Future<void> Function(bool bloquear) bloquear;

  final bool activo;

  /// Si se muestra igual cuando el bloqueo falla.
  final bool siFallaSeMuestra;

  final Widget Function(BuildContext context, bool sePuedeMostrar) builder;

  @override
  State<SinCapturas> createState() => _SinCapturasState();
}

class _SinCapturasState extends State<SinCapturas> {
  bool _pedido = false;
  bool _listo = false;

  @override
  void initState() {
    super.initState();
    _ajustar();
  }

  @override
  void didUpdateWidget(SinCapturas anterior) {
    super.didUpdateWidget(anterior);
    _ajustar();
  }

  @override
  void dispose() {
    if (_pedido) {
      _pedir(false);
    }
    super.dispose();
  }

  void _ajustar() {
    if (widget.activo == _pedido) {
      return;
    }
    _pedido = widget.activo;
    _listo = false;
    final Future<bool> contestado = _pedir(_pedido);
    if (_pedido) {
      contestado.then((bool bloqueadas) {
        if (mounted && _pedido && (bloqueadas || widget.siFallaSeMuestra)) {
          setState(() => _listo = true);
        }
      });
    }
  }

  Future<bool> _pedir(bool bloquear) async {
    try {
      await widget.bloquear(bloquear);
      return true;
    } catch (error) {
      dejarRastro('No se pudo ${bloquear ? 'poner' : 'quitar'} el bloqueo de capturas', error);
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _listo);
}

/// Con qué impedir las capturas, para lo que va suelto en muchas pantallas.
class CapturasDePantalla extends InheritedWidget {
  const CapturasDePantalla({required this.bloquear, required super.child, super.key});

  final Future<void> Function(bool bloquear) bloquear;

  static Future<void> Function(bool bloquear)? de(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CapturasDePantalla>()?.bloquear;

  @override
  bool updateShouldNotify(CapturasDePantalla anterior) => bloquear != anterior.bloquear;
}
