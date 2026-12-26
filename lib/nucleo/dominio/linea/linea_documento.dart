/// Una línea de un documento.
library;

import '../descuento/descuento.dart';
import '../valor/colones.dart';

/// La descripción de una línea llegó vacía o con solo espacios.
class DescripcionVacia implements Exception {
  const DescripcionVacia(this.mensaje);

  final String mensaje;

  @override
  String toString() => 'DescripcionVacia: $mensaje';
}

/// Lo que toda línea tiene, haga lo que haga.
abstract class LineaDocumento {
  /// Valida y normaliza lo que es común a todas las líneas.
  LineaDocumento({
    required this.id,
    required this.orden,
    required String descripcion,
    required this.cantidad,
    required this.precioUnitario,
    required this.descuento,
  }) : descripcion = exigirDescripcion(descripcion) {
    precioUnitario.porCantidad(cantidad);
  }

  /// Comprueba que la descripción tenga contenido y le recorta los extremos.
  static String exigirDescripcion(String valor) {
    final String limpio = valor.trim();
    if (limpio.isEmpty) {
      throw const DescripcionVacia('La línea necesita una descripción');
    }
    return limpio;
  }

  static String? opcional(String? valor) {
    final String? limpio = valor?.trim();
    return (limpio == null || limpio.isEmpty) ? null : limpio;
  }

  /// UUID, que entra por parámetro y no se fabrica acá.
  final String id;

  /// Su lugar en el documento.
  final int orden;

  final String descripcion;
  final int cantidad;
  final Colones precioUnitario;

  /// Lo que se le rebaja a esta línea.
  final Descuento descuento;

  Colones get precioBruto => precioUnitario.porCantidad(cantidad);

  Colones get montoDescuento => descuento.montoSobre(precioBruto);

  Colones get subtotal => precioBruto - montoDescuento;

  /// Si el descuento de esta línea se lleva más del 40 % de su precio bruto.
  bool get superaUmbralDescuento => descuento.superaUmbralSobre(precioBruto);

  /// La misma línea en otra posición del documento.
  LineaDocumento conOrden(int nuevoOrden);

  /// La misma línea con otro descuento.
  LineaDocumento conDescuento(Descuento nuevoDescuento);

  /// La misma línea con otro identificador.
  LineaDocumento conId(String nuevoId);

  /// Si puede haber varios de esto en el mismo documento.
  bool get admiteCantidadMultiple;

  /// Si esta línea es lo que se está vendiendo, y no un cargo sobre la venta.
  bool get esLineaDeVenta;

  /// Cómo se nombra en pantalla.
  String get etiqueta;

  /// Cómo se guarda en la columna `tipo`.
  String get tipoPersistido;

  /// Cómo sale en el documento impreso.
  String lineaImpresa();
}
