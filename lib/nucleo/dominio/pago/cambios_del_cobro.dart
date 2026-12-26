import '../valor/colones.dart';
import 'forma_de_pago.dart';
import 'pago.dart';
import 'suma_de_pagos.dart';

/// Lo que cambia una forma de cobro al corregir una venta.
typedef CambioDeCobro = ({String forma, Colones monto, bool sube});

/// En qué cambia cómo se cobró una venta, solo lo que cambió y en el orden en que se muestran las
/// formas de pago, con lo fiado al final.
List<CambioDeCobro> cambiosDelCobro({
  required Iterable<Pago> pagosAntes,
  required Colones fiadoAntes,
  required Iterable<Pago> pagosDespues,
  required Colones fiadoDespues,
}) =>
    <CambioDeCobro>[
      for (final FormaDePago forma in FormaDePago.values)
        ..._cambioDe(forma.etiqueta, _montoPor(forma, pagosAntes), _montoPor(forma, pagosDespues)),
      ..._cambioDe('Fiado', fiadoAntes, fiadoDespues),
    ];

Colones _montoPor(FormaDePago forma, Iterable<Pago> pagos) =>
    pagos.where((Pago pago) => pago.forma == forma).montoPagado;

List<CambioDeCobro> _cambioDe(String forma, Colones antes, Colones despues) {
  if (antes == despues) {
    return const <CambioDeCobro>[];
  }
  final bool sube = despues.monto > antes.monto;
  return <CambioDeCobro>[
    (forma: forma, monto: sube ? despues - antes : antes - despues, sube: sube),
  ];
}
