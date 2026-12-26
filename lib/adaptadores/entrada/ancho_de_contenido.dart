import 'dart:math' as math;

import 'package:flutter/widgets.dart';

const double anchoDeContenido = 880;

/// Desde acá la pantalla deja de ser «de teléfono».
const double anchoDeEscritorio = 720;

/// En la ventana ancha, todo el cuerpo comparte columna y borde.
class AnchoDeContenido extends StatelessWidget {
  const AnchoDeContenido({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints limites) => Padding(
          padding: EdgeInsets.symmetric(
              horizontal: math.max(0, (limites.maxWidth - anchoDeContenido) / 2)),
          child: child,
        ),
      );
}
