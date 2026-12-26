import 'dart:typed_data';

import '../../dominio/documento/documento.dart';
import '../puertos/salida/guardador_de_archivo.dart';
import 'compartir_documento.dart';
import 'documento_emitido.dart';

/// Guardar el PDF de un documento donde la persona elija.
class GuardarDocumento {
  const GuardarDocumento(this._guardador);

  final GuardadorDeArchivo _guardador;

  /// El documento que se acaba de emitir.
  Future<ResultadoDeGuardado> ejecutar(DocumentoEmitido emitido) =>
      elPdfDe(emitido.pdf, emitido.documento);

  /// Un documento vuelto a producir desde lo guardado.
  Future<ResultadoDeGuardado> elPdfDe(Uint8List pdf, Documento documento, {int? numeroDeAbono}) =>
      _guardador.guardar(pdf, nombreDelPdf(documento, numeroDeAbono: numeroDeAbono));
}
