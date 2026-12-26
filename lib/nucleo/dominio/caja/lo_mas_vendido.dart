/// Qué se vende más en un período.
library;

import '../valor/texto_plegado.dart';
import 'periodo.dart';

/// Qué clase de línea es, para el reporte.
enum TipoDeArticulo {
  producto('PRODUCTO', 'Producto'),
  servicio('SERVICIO', 'Servicio');

  const TipoDeArticulo(this.clave, this.etiqueta);

  /// Cómo se guarda en `lineas_documento.tipo`.
  final String clave;

  /// Cómo se lee en pantalla, para que ninguna pantalla escriba «Producto» a mano.
  final String etiqueta;

  /// Falla con la clave adentro del mensaje, igual que `FormaDePago.desdeClave`.
  static TipoDeArticulo desdeClave(String clave) => TipoDeArticulo.values.firstWhere(
        (TipoDeArticulo t) => t.clave == clave,
        orElse: () => throw ArgumentError.value(
          clave,
          'clave',
          'No hay ningún tipo de artículo con esa clave',
        ),
      );
}

/// Un renglón del reporte.
final class ArticuloVendido {
  const ArticuloVendido({
    required this.descripcion,
    required this.tipo,
    required this.cantidad,
  });

  /// La grafía real, no la clave plegada.
  final String descripcion;

  final TipoDeArticulo tipo;

  /// Unidades vendidas.
  final int cantidad;
}

/// El top de artículos de un período, ya plegado, fundido, ordenado y cortado.
final class LoMasVendido {
  /// Funde las variantes de la misma descripción, ordena y corta en [cuantos].
  factory LoMasVendido.de(Periodo periodo, List<ArticuloVendido> crudos) {
    final Map<(TipoDeArticulo, String), _Fusion> porClave =
        <(TipoDeArticulo, String), _Fusion>{};

    for (final ArticuloVendido crudo in crudos) {
      final (TipoDeArticulo, String) clave = (crudo.tipo, plegado(crudo.descripcion));
      (porClave[clave] ??= _Fusion(crudo.tipo)).sumar(crudo);
    }

    final List<ArticuloVendido> ordenados = porClave.values
        .map((_Fusion f) => f.articulo)
        .toList()
      ..sort((ArticuloVendido a, ArticuloVendido b) {
        final int porCantidad = b.cantidad.compareTo(a.cantidad);
        if (porCantidad != 0) {
          return porCantidad;
        }
        final int porTexto = plegado(a.descripcion).compareTo(plegado(b.descripcion));

        return porTexto != 0 ? porTexto : a.tipo.index.compareTo(b.tipo.index);
      });

    return LoMasVendido._(
      periodo,
      List<ArticuloVendido>.unmodifiable(ordenados.take(cuantos)),
    );
  }

  const LoMasVendido._(this.periodo, this.articulos);

  static const int cuantos = 10;

  final Periodo periodo;

  /// A lo sumo [cuantos], de mayor a menor.
  final List<ArticuloVendido> articulos;
}

/// Lo que hace falta acumular mientras se funden las variantes de un mismo artículo.
class _Fusion {
  _Fusion(this.tipo);

  final TipoDeArticulo tipo;
  int total = 0;
  String mejorGrafia = '';
  int cantidadDeLaMejor = -1;

  void sumar(ArticuloVendido crudo) {
    total += crudo.cantidad;

    final bool gana = crudo.cantidad > cantidadDeLaMejor ||
        (crudo.cantidad == cantidadDeLaMejor && crudo.descripcion.compareTo(mejorGrafia) < 0);
    if (gana) {
      mejorGrafia = crudo.descripcion;
      cantidadDeLaMejor = crudo.cantidad;
    }
  }

  ArticuloVendido get articulo =>
      ArticuloVendido(descripcion: mejorGrafia, tipo: tipo, cantidad: total);
}
