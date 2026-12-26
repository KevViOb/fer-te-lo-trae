import 'package:flutter/material.dart';

/// El título de todas las barras.
class TituloDeBarra extends StatelessWidget {
  const TituloDeBarra(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, child: Text(texto));
}
