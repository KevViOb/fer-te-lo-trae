import 'dart:typed_data';

import '../../../dominio/caja/venta_exportada.dart';

/// Arma el archivo de las ventas.
abstract interface class HojaDeVentas {
  /// Los bytes del archivo.
  Future<Uint8List> armar(List<VentaExportada> ventas);
}
