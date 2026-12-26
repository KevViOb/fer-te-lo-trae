import 'package:flutter/material.dart';

import '../../nucleo/aplicacion/casos/activar_soporte.dart';
import 'aviso_de_soporte.dart';
import 'comunes_de_usuarios.dart';
import 'sin_capturas.dart';
import 'titulo_de_barra.dart';

/// El código de soporte, la única vez que se ve.
class PantallaDelCodigoDeSoporte extends StatelessWidget {
  const PantallaDelCodigoDeSoporte({
    required this.activado,
    required this.bloquearCapturas,
    super.key,
  });

  final SoporteActivado activado;

  /// Pide que no se pueda capturar la pantalla, o lo suelta.
  final Future<void> Function(bool bloquear) bloquearCapturas;

  @override
  Widget build(BuildContext context) {
    final TextTheme letras = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const TituloDeBarra('Código de soporte')),
      body: HojaDeFormulario(
        children: <Widget>[
          const Text('Dele este código a quien le da soporte. Se muestra solo esta vez.'),
          const SizedBox(height: 24),
          SinCapturas(
            bloquear: bloquearCapturas,

            builder: (BuildContext context, bool sePuedeMostrar) => FittedBox(
              fit: BoxFit.scaleDown,
              child: sePuedeMostrar
                  ? Text(activado.codigo.presentado,
                      key: const Key('codigo-de-soporte'), style: letras.headlineMedium)
                  : Text('…', style: letras.headlineMedium),
            ),
          ),
          const SizedBox(height: 24),
          Text('Sirve hasta ${hastaCuando(activado.hasta)}.'),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Ya lo anoté'),
          ),
        ],
      ),
    );
  }
}
