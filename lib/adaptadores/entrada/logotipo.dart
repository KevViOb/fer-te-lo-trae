import 'package:flutter/material.dart';

import '../../tema_de_la_aplicacion.dart';

/// El logotipo recortado en su círculo.
class LogotipoRedondo extends StatelessWidget {
  const LogotipoRedondo(this.diametro, {super.key});

  final double diametro;

  @override
  Widget build(BuildContext context) {
    final double escala = 0.8 * diametro / 530;
    final ThemeData tema = Theme.of(context);
    return SizedBox.square(
      dimension: diametro,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: tema.colorScheme.primary, width: 2),
        ),

        child: ClipOval(
          child: ColoredBox(
            color: tema.extension<ColoresPropios>()?.fondoDelLogotipo ?? tema.colorScheme.surface,
            child: Stack(children: <Widget>[
              Positioned(
                left: diametro / 2 - 514 * escala,
                top: diametro / 2 - 463 * escala,
                width: 1024 * escala,
                height: 1024 * escala,
                child: Image.asset('assets/logotipo/fertelotrae.png', excludeFromSemantics: true),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Lo de arriba del ingreso y de la instalación.
class EncabezadoDeMarca extends StatelessWidget {
  const EncabezadoDeMarca({required this.hayTeclado, super.key});

  /// Lo dice la pantalla.
  final bool hayTeclado;

  @override
  Widget build(BuildContext context) {
    final bool cabe = !hayTeclado &&
        MediaQuery.sizeOf(context).height >= MediaQuery.textScalerOf(context).scale(640);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (cabe) ...const <Widget>[LogotipoRedondo(112), SizedBox(height: 16)],
        Text(
          'Fer Te Lo Trae',
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
