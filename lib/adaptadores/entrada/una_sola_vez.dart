import 'package:flutter/widgets.dart';

/// Las rutas que están abriendo algo.
final Expando<bool> _abriendo = Expando<bool>();

/// Corre [abrir] solo si la pantalla de [context] está al frente y no está abriendo ya otra cosa.
Future<void> abrirUnaVez(BuildContext context, Future<void> Function() abrir) async {
  final ModalRoute<Object?>? ruta = ModalRoute.of(context);
  if (ruta == null || !ruta.isCurrent || (_abriendo[ruta] ?? false)) {
    return;
  }
  _abriendo[ruta] = true;
  try {
    await abrir();
  } finally {
    _abriendo[ruta] = false;
  }
}
