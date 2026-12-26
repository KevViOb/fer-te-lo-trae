import 'dart:collection';

import '../valor/colones.dart';
import 'lector_de_valores.dart';

/// Algo que cambió entre lo que una factura decía y lo que dice.
sealed class Diferencia {
  const Diferencia();
}

/// De quién a quién, por código presentado.
final class CambioElCliente extends Diferencia {
  const CambioElCliente({required this.antes, required this.despues});

  final String? antes;
  final String? despues;
}

final class LineaAgregada extends Diferencia {
  const LineaAgregada(this.linea);

  final LineaAsentada linea;
}

final class LineaQuitada extends Diferencia {
  const LineaQuitada(this.linea);

  final LineaAsentada linea;
}

/// La misma línea, con otra cantidad, precio, talla o descuento.
final class LineaCambiada extends Diferencia {
  const LineaCambiada({required this.antes, required this.despues});

  final LineaAsentada antes;
  final LineaAsentada despues;
}

/// Las mismas líneas en otro orden, y nada más.
final class CambioElOrdenDeLasLineas extends Diferencia {
  const CambioElOrdenDeLasLineas();
}

/// El descuento sobre el total de la factura.
final class CambioElDescuento extends Diferencia {
  const CambioElDescuento({required this.antes, required this.despues});

  final DescuentoAsentado? antes;
  final DescuentoAsentado? despues;
}

final class CambioElTotal extends Diferencia {
  const CambioElTotal({required this.antes, required this.despues});

  final Colones antes;
  final Colones despues;
}

/// Todos los pagos de cada lado.
final class CambiaronLosPagos extends Diferencia {
  const CambiaronLosPagos({required this.antes, required this.despues});

  final List<PagoAsentado> antes;
  final List<PagoAsentado> despues;
}

/// Lo que la venta dejó debiendo.
final class CambioLaDeuda extends Diferencia {
  const CambioLaDeuda({required this.antes, required this.despues});

  final Colones antes;
  final Colones despues;
}

/// Lo que cambió de [antes] a [despues], que son lo que escribe `valoresDeFactura`, o nulo si
/// alguno no se puede leer.
List<Diferencia>? diferenciasEntre(String? antes, String? despues) {
  final FacturaAsentada? decia = leerValoresDeFactura(antes);
  final FacturaAsentada? dice = leerValoresDeFactura(despues);
  if (decia == null || dice == null) {
    return null;
  }
  return <Diferencia>[
    if (decia.codigoDeCliente != dice.codigoDeCliente)
      CambioElCliente(antes: decia.codigoDeCliente, despues: dice.codigoDeCliente),
    ..._entreLineas(decia.lineas, dice.lineas),
    if (decia.descuento != dice.descuento)
      CambioElDescuento(antes: decia.descuento, despues: dice.descuento),
    if (decia.total != dice.total) CambioElTotal(antes: decia.total, despues: dice.total),
    if (!_iguales(decia.pagos, dice.pagos))
      CambiaronLosPagos(antes: decia.pagos, despues: dice.pagos),
    if (decia.deuda != dice.deuda) CambioLaDeuda(antes: decia.deuda, despues: dice.deuda),
  ];
}

/// Con qué se empareja cada línea con la que era, de lo más parecido a lo menos.
final List<Object Function(LineaAsentada)> _parecidos = <Object Function(LineaAsentada)>[
  (LineaAsentada una) => una,
  (LineaAsentada una) =>
      (una.tipo, una.descripcion, una.talla, una.color, una.marca, una.detalle),
  (LineaAsentada una) => (una.tipo, una.descripcion),
];

List<Diferencia> _entreLineas(List<LineaAsentada> antes, List<LineaAsentada> despues) {
  final Map<int, int> parejas = <int, int>{};
  final Set<int> nuevas = <int>{for (int i = 0; i < despues.length; i++) i};
  for (final Object Function(LineaAsentada) parecido in _parecidos) {
    final Map<Object, Queue<int>> candidatas = <Object, Queue<int>>{};
    for (final int i in nuevas) {
      candidatas.putIfAbsent(parecido(despues[i]), Queue<int>.new).add(i);
    }
    for (int i = 0; i < antes.length; i++) {
      final Queue<int>? suyas = parejas.containsKey(i) ? null : candidatas[parecido(antes[i])];
      if (suyas != null && suyas.isNotEmpty) {
        parejas[i] = suyas.removeFirst();
        nuevas.remove(parejas[i]);
      }
    }
  }
  final List<Diferencia> cambios = <Diferencia>[
    for (int i = 0; i < antes.length; i++)
      if (!parejas.containsKey(i))
        LineaQuitada(antes[i])
      else if (antes[i] != despues[parejas[i]!])
        LineaCambiada(antes: antes[i], despues: despues[parejas[i]!]),
    for (final int i in nuevas) LineaAgregada(despues[i]),
  ];
  return cambios.isEmpty && !_iguales(antes, despues)
      ? const <Diferencia>[CambioElOrdenDeLasLineas()]
      : cambios;
}

bool _iguales<T>(List<T> unos, List<T> otros) =>
    unos.length == otros.length &&
    Iterable<int>.generate(unos.length).every((int i) => unos[i] == otros[i]);
