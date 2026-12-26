import '../../dominio/descuento/descuento.dart';
import '../../dominio/documento/borrador_de_documento.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';

/// Rebajarle el precio a una línea del borrador.
class AplicarDescuento {
  const AplicarDescuento();

  /// Le pone [descuento] a la línea que ocupa [orden] dentro de [borrador].
  void ejecutar({
    required PermisoSimple permiso,
    required String idUsuario,
    required BorradorDeDocumento borrador,
    required int orden,
    required Descuento descuento,
  }) {
    permiso.exigirPara(Accion.aplicarDescuentos, idUsuario);
    borrador.aplicarDescuento(orden, descuento);
  }

  /// Le pone [descuento] al total del documento.
  void alTotal({
    required PermisoSimple permiso,
    required String idUsuario,
    required BorradorDeDocumento borrador,
    required Descuento descuento,
  }) {
    permiso.exigirPara(Accion.aplicarDescuentos, idUsuario);
    borrador.descuentoTotal = descuento;
  }
}
