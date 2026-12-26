import 'dart:typed_data';

import '../../../dominio/documento/abonos_impresos.dart';
import '../../../dominio/documento/cliente_impreso.dart';
import '../../../dominio/documento/documento.dart';

/// Produce el documento imprimible.
abstract interface class GeneradorPDF {
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  );
}
