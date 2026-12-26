import 'package:flutter/material.dart';

import 'una_sola_vez.dart';

/// El nombre de la ruta del inicio.
const String rutaDeInicio = 'inicio';

/// Vuelve al inicio preguntándole a cada pantalla, de arriba hacia abajo, con su `PopScope`.
class BotonDeInicio extends StatelessWidget {
  const BotonDeInicio({super.key, this.porQueNo});

  /// Por qué no se puede salir ahora de esta pantalla, o nulo si se puede.
  final String? porQueNo;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Ir al inicio',

        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          visualDensity: VisualDensity.standard,
        ),
        icon: const Icon(Icons.home_outlined),

        onPressed: () {
          final String? motivo = porQueNo;
          if (motivo == null) {
            abrirUnaVez(context, () => _irAlInicio(context));
          } else {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(motivo)));
          }
        },
      );

  Future<void> _irAlInicio(BuildContext context) async {
    final NavigatorState navegador = Navigator.of(context);
    while (true) {
      final Route<Object?> pantalla = _deArriba(navegador);
      if (pantalla.isFirst || pantalla.settings.name == rutaDeInicio) {
        return;
      }
      final bool pregunta = pantalla.popDisposition == RoutePopDisposition.doNotPop;
      await navegador.maybePop();
      if (pregunta && pantalla.isActive) {
        final Route<Object?> aviso = _deArriba(navegador);
        if (identical(aviso, pantalla)) {
          return;
        }

        await aviso.popped;
        if (pantalla.isActive) {
          return;
        }
      }

      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// La ruta de arriba, sin sacar nada.
  static Route<Object?> _deArriba(NavigatorState navegador) {
    late Route<Object?> arriba;
    navegador.popUntil((Route<Object?> ruta) {
      arriba = ruta;
      return true;
    });
    return arriba;
  }
}

/// Pregunta antes de perder lo escrito.
Future<bool> confirmarSalida(
  BuildContext context, {
  required String queSePierde,
  String seguir = 'Seguir aquí',
}) async {
  final bool? salir = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogo) => AlertDialog(
      scrollable: true,
      title: const Text('¿Salir sin guardar?'),
      content: Text(queSePierde),
      actions: <Widget>[
        TextButton(
          key: const Key('seguir-corrigiendo'),
          onPressed: () => Navigator.of(dialogo).pop(false),
          child: Text(seguir),
        ),
        FilledButton(
          key: const Key('salir-sin-guardar'),
          onPressed: () => Navigator.of(dialogo).pop(true),
          child: const Text('Salir'),
        ),
      ],
    ),
  );
  return salir ?? false;
}
