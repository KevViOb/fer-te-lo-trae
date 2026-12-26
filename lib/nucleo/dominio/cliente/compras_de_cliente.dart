import '../documento/resumen_de_factura.dart';
import '../valor/colones.dart';

/// Una factura de un cliente y lo que todavía debe de ella.
final class CompraDeCliente {
  const CompraDeCliente({required this.factura, required this.debe});

  final ResumenDeFactura factura;
  final Colones debe;
}

/// Lo que un cliente representa, calculado de las mismas filas que se muestran para que no pueda
/// decir otra cosa que la lista.
final class TotalesDeCompras {
  const TotalesDeCompras({required this.cuantas, required this.comprado, required this.debe});

  factory TotalesDeCompras.de(List<CompraDeCliente> compras) {
    int cuantas = 0;
    Colones comprado = Colones.cero;
    Colones debe = Colones.cero;
    for (final CompraDeCliente compra in compras) {
      debe += compra.debe;
      if (compra.factura.estado.cuentaComoVenta) {
        cuantas++;
        comprado += compra.factura.total;
      }
    }
    return TotalesDeCompras(cuantas: cuantas, comprado: comprado, debe: debe);
  }

  /// Las facturas que cuentan como venta.
  final int cuantas;
  final Colones comprado;
  final Colones debe;
}
