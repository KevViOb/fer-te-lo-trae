import 'package:flutter/widgets.dart';

import '../../nucleo/aplicacion/casos/estado_de_soporte.dart';

/// Si la sesión de soporte abierta sigue valiendo.
class VigilanciaDeSoporte {
  VigilanciaDeSoporte({
    required EstadoDeSoporte estado,
    required this.hasta,
    required VoidCallback alTerminar,
  })  : _estado = estado,
        _alTerminar = alTerminar;

  final EstadoDeSoporte _estado;

  /// El vencimiento del código con que se entró.
  final DateTime hasta;

  final VoidCallback _alTerminar;
  bool _terminada = false;

  /// Verdadero si todavía se puede mostrar.
  Future<bool> sigue() async {
    if (_terminada) {
      return false;
    }
    if (await _estado.ejecutar() == hasta) {
      return true;
    }
    terminar();
    return false;
  }

  void terminar() {
    if (_terminada) {
      return;
    }
    _terminada = true;
    _alTerminar();
  }
}
