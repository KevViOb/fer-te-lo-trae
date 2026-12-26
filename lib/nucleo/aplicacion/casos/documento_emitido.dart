import 'dart:typed_data';

import '../../dominio/documento/documento.dart';

/// Lo que queda después de emitir.
class DocumentoEmitido {
  const DocumentoEmitido({
    required this.documento,
    required this.pdf,
    required this.convieneAvisar,
  });

  /// La factura o la cotización que quedó registrada.
  final Documento documento;

  /// Los bytes del documento imprimible.
  final Uint8List pdf;

  /// Si al tramo le quedan menos de cien números.
  final bool convieneAvisar;
}
