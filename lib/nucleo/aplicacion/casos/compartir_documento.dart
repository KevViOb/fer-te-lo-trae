import 'dart:typed_data';

import '../../dominio/documento/documento.dart';
import '../puertos/salida/compartidor_de_archivo.dart';
import 'documento_emitido.dart';

/// El nombre del archivo sale del número presentado, así que trae su prefijo.
String nombreDelPdf(Documento documento, {int? numeroDeAbono}) => <String>[
      documento.numero.presentado,
      if (numeroDeAbono != null) ' abono $numeroDeAbono',
      '.pdf',
    ].join();

/// Compartir por WhatsApp o correo el papel de un documento ya emitido.
class CompartirDocumento {
  const CompartirDocumento(this._compartidor);

  final CompartidorDeArchivo _compartidor;

  /// Abre el destino de compartir del sistema con el PDF adjunto.
  Future<bool> ejecutar(DocumentoEmitido emitido) =>
      elPdfDe(emitido.pdf, emitido.documento);

  /// La misma accion sobre un documento que no se acaba de emitir, sino que se volvio a producir
  /// desde lo guardado.
  Future<bool> elPdfDe(Uint8List pdf, Documento documento, {int? numeroDeAbono}) =>
      _compartidor.compartirPdf(pdf, nombreDelPdf(documento, numeroDeAbono: numeroDeAbono));
}
