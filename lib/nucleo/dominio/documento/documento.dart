/// La raíz de los documentos que el negocio emite.
library;

import '../descuento/descuento.dart';
import '../linea/linea_documento.dart';
import '../linea/suma_de_lineas.dart';
import '../numeracion/numero_de_documento.dart';
import '../valor/colones.dart';

/// Se intentó armar un documento sin ninguna línea.
class DocumentoSinLineas implements Exception {
  const DocumentoSinLineas(this.motivo);

  final String motivo;

  @override
  String toString() => 'DocumentoSinLineas: $motivo';
}

/// El mensaje que se le muestra a quien intenta emitir un documento vacío.
const String motivoSinLineas =
    'Se necesita al menos un artículo o servicio para poder emitir el documento.';

/// Lo que todo documento emitido tiene.
abstract class Documento {
  Documento({
    required this.id,
    required this.numero,
    required this.fechaHora,
    required this.clienteId,
    required this.usuarioId,
    required this.dispositivoId,
    required List<LineaDocumento> lineas,
    required this.descuentoTotal,
  }) : lineas = List<LineaDocumento>.unmodifiable(lineas) {
    if (this.lineas.isEmpty) {
      throw const DocumentoSinLineas(motivoSinLineas);
    }
  }

  /// UUID, por parámetro.
  final String id;

  /// El número que le tocó del tramo de este equipo.
  final NumeroDeDocumento numero;

  /// El instante de la emisión.
  final DateTime fechaHora;

  /// Nulable a propósito.
  final String? clienteId;

  final String usuarioId;
  final String dispositivoId;

  /// No modificable.
  final List<LineaDocumento> lineas;

  /// La rebaja sobre el total de la venta.
  final Descuento descuentoTotal;

  Colones get subtotal => lineas.subtotal;

  Colones get montoDescuentoTotal => descuentoTotal.montoSobre(subtotal);

  Colones get total => subtotal - montoDescuentoTotal;

  /// Cómo se anuncia en el documento impreso.
  String get etiqueta;

  /// Cómo se guarda en la columna `tipo`.
  String get tipoPersistido;
}
