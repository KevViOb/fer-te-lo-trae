import '../credito/cuenta_por_cobrar.dart';
import '../valor/colones.dart';
import 'estado_de_factura.dart';
import 'factura.dart';

/// Qué se tenía a la vista cuando se abrió una factura para corregirla.
final class VersionDeFactura {
  VersionDeFactura.de(Factura factura, CuentaPorCobrar? cuenta)
      : _facturaId = factura.id,
        _corregidaEn = factura.corregidaEn,
        _estado = factura.estado,
        _abonado = cuenta?.abonado;

  final String _facturaId;
  final DateTime? _corregidaEn;
  final EstadoDeFactura _estado;
  final Colones? _abonado;

  /// Si [actual] ya no es la factura que se tenía a la vista.
  bool esOtraFactura(VersionDeFactura actual) =>
      actual._facturaId != _facturaId ||
      actual._corregidaEn != _corregidaEn ||
      (actual._abonado == null) != (_abonado == null) ||
      (actual._estado != _estado && !cambioLoAbonado(actual));

  /// Si lo abonado ya no es lo que se tenía a la vista.
  bool cambioLoAbonado(VersionDeFactura actual) => actual._abonado != _abonado;
}
