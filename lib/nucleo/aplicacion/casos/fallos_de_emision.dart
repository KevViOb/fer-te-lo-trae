/// Lo que puede salir mal al emitir cualquiera de los dos documentos.
library;

import '../../dominio/descuento/descuento.dart';
import '../../dominio/descuento/descuento_excesivo.dart';
import '../../dominio/documento/documento.dart';

/// El tramo de números del equipo se agotó, así que no se pudo emitir.
class SinNumerosDisponibles implements Exception {
  const SinNumerosDisponibles(this.motivo);

  final String motivo;

  @override
  String toString() => 'SinNumerosDisponibles: $motivo';
}

/// Se intentó emitir con un descuento que supera el 40 % de su base, y nadie lo confirmó.
class DescuentosSinConfirmar implements Exception {
  const DescuentosSinConfirmar(this.excesos);

  /// Los descuentos que se pasaron, en los dos niveles.
  final List<DescuentoExcesivo> excesos;

  @override
  String toString() =>
      'DescuentosSinConfirmar: ${excesos.length} descuento(s) superan el '
      '${Descuento.umbralDeAlerta} % de su base y nadie los confirmó';
}

/// El documento quedó registrado, pero no se pudo producir su papel.
class DocumentoNoProducido implements Exception {
  const DocumentoNoProducido(this.documento, this.causa);

  /// El documento que sí quedó emitido.
  final Documento documento;

  /// Lo que falló al producir el papel.
  final Object causa;

  @override
  String toString() =>
      'DocumentoNoProducido: el documento ${documento.numero.presentado} quedó emitido, '
      'pero no se pudo producir su papel ($causa)';
}
