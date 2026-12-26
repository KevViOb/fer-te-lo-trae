import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// La esquina del bloque que mira al logotipo.
enum Esquina { arribaIzquierda, arribaDerecha, abajoIzquierda, abajoDerecha }

/// Un bloque redondeado, con una esquina recortada en curva alrededor del logotipo.
class FormaDeBloque extends ShapeBorder {
  const FormaDeBloque({
    this.recorte,
    this.radio = 0,
    this.separacion = 0,
    this.punteado = BorderSide.none,
  });

  final Esquina? recorte;

  final double radio;

  /// Del borde del bloque al centro del logotipo, en los dos sentidos.
  final double separacion;

  /// El borde de rayas de lo que está cerrado.
  final BorderSide punteado;

  static const double _esquina = 18;
  static const double _empalme = 14;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final Esquina? corte = recorte;
    if (corte == null) {
      return Path()
        ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(_esquina)));
    }
    final bool aLaIzquierda =
        corte == Esquina.arribaIzquierda || corte == Esquina.abajoIzquierda;
    final bool arriba = corte == Esquina.arribaIzquierda || corte == Esquina.arribaDerecha;

    final Float64List reflejo = Float64List.fromList(<double>[
      aLaIzquierda ? -1 : 1, 0, 0, 0,
      0, arriba ? -1 : 1, 0, 0,
      0, 0, 1, 0,
      aLaIzquierda ? rect.width : 0, arriba ? rect.height : 0, 0, 1,
    ]);
    return _abajoALaDerecha(rect.width, rect.height).transform(reflejo).shift(rect.topLeft);
  }

  Path _abajoALaDerecha(double ancho, double alto) {
    const Radius r = Radius.circular(_esquina);
    const Radius f = Radius.circular(_empalme);
    final double grande = radio + _empalme;
    final Offset centro = Offset(ancho + separacion, alto + separacion);
    final double cerca = separacion + _empalme;
    final double lejos = math.sqrt(grande * grande - cerca * cerca);
    Offset sobreElHueco(Offset de) => centro + (de - centro) * (radio / grande);

    final Offset derecha = Offset(ancho, centro.dy - lejos);
    final Offset entrada = sobreElHueco(Offset(ancho - _empalme, centro.dy - lejos));
    final Offset salida = sobreElHueco(Offset(centro.dx - lejos, alto - _empalme));
    final Offset abajo = Offset(centro.dx - lejos, alto);

    return Path()
      ..moveTo(_esquina, 0)
      ..lineTo(ancho - _esquina, 0)
      ..arcToPoint(Offset(ancho, _esquina), radius: r)
      ..lineTo(derecha.dx, derecha.dy)
      ..arcToPoint(entrada, radius: f)
      ..arcToPoint(salida, radius: Radius.circular(radio), clockwise: false)
      ..arcToPoint(abajo, radius: f)
      ..lineTo(_esquina, alto)
      ..arcToPoint(Offset(0, alto - _esquina), radius: r)
      ..lineTo(0, _esquina)
      ..arcToPoint(const Offset(_esquina, 0), radius: r)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (punteado.style == BorderStyle.none) {
      return;
    }
    final Paint pincel = punteado.toPaint();
    for (final tramo in getOuterPath(rect).computeMetrics()) {
      for (double i = 0; i < tramo.length; i += 9) {
        canvas.drawPath(tramo.extractPath(i, i + 5), pincel);
      }
    }
  }

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is FormaDeBloque &&
      other.recorte == recorte &&
      other.radio == radio &&
      other.separacion == separacion &&
      other.punteado == punteado;

  @override
  int get hashCode => Object.hash(recorte, radio, separacion, punteado);
}
