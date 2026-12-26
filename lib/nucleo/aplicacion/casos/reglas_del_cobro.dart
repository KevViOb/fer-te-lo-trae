/// Las reglas con las que se cierra una venta.
library;

import '../../dominio/credito/confirmacion_de_fiado.dart';
import '../../dominio/descuento/confirmacion_de_descuentos.dart';
import '../../dominio/descuento/descuento_excesivo.dart';
import '../../dominio/documento/borrador_de_factura.dart';
import '../../dominio/valor/colones.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import 'fallos_de_emision.dart';

/// Se intentó emitir o corregir una factura cuyos pagos no igualan el total.
class FacturaSinCobrar implements Exception {
  const FacturaSinCobrar(this.motivo);

  final String motivo;

  @override
  String toString() => 'FacturaSinCobrar: $motivo';
}

/// Se intentó fiar una venta sin cliente identificado.
class FiadoSinCliente implements Exception {
  const FiadoSinCliente(this.motivo);

  final String motivo;

  @override
  String toString() => 'FiadoSinCliente: $motivo';
}

/// Se intentó fiarle a un cliente que ya debe, y nadie miró el saldo.
class FiadoConDeudaPrevia implements Exception {
  const FiadoConDeudaPrevia(this.saldoPrevio);

  /// Lo que el cliente ya debía sin contar esta venta.
  final Colones saldoPrevio;

  @override
  String toString() =>
      'FiadoConDeudaPrevia: el cliente ya debe ${saldoPrevio.presentado} y nadie lo confirmó';
}

/// Que quien deja una venta fiada tenga el permiso de fiar.
void exigirPermisoDeFiado(
  BorradorDeFactura borrador,
  PermisoSimple? permisoDeFiado,
  String idUsuario,
) {
  if (!borrador.seFia) {
    return;
  }
  if (permisoDeFiado == null) {
    throw const PermisoInvalido(
      'Registrar una venta fiada exige su propio permiso: el de emitir o corregir no alcanza',
    );
  }
  permisoDeFiado.exigirPara(Accion.registrarVentaFiada, idUsuario);
}

/// Que la venta se pueda cerrar, y si queda fiada.
bool exigirVentaCobrada(
  BorradorDeFactura borrador, {
  required ConfirmacionDeDescuentos? confirmacion,
}) {
  borrador.exigirEmisible();

  final List<DescuentoExcesivo> excesos = borrador.descuentosExcesivos;
  if (excesos.isNotEmpty && !(confirmacion?.cubre(excesos) ?? false)) {
    throw DescuentosSinConfirmar(excesos);
  }

  if (!borrador.estaCobrado) {
    throw FacturaSinCobrar(_motivoDelCobro(borrador));
  }

  final bool quedaFiada = borrador.montoFiado.monto > 0;
  if (quedaFiada && borrador.clienteId == null) {
    throw const FiadoSinCliente(
      'No se puede fiar una venta sin cliente: primero hay que elegir a quién se le fía',
    );
  }
  return quedaFiada;
}

/// Que alguien haya visto lo que el cliente ya debe antes de fiarle.
void exigirDeudaPreviaVista(Colones deudaPrevia, {required ConfirmacionDeFiado? confirmacion}) {
  if (deudaPrevia.monto > 0 && !(confirmacion?.cubre(deudaPrevia) ?? false)) {
    throw FiadoConDeudaPrevia(deudaPrevia);
  }
}

/// Por qué no se puede cerrar la venta todavía, con el número adentro.
String _motivoDelCobro(BorradorDeFactura borrador) {
  if (borrador.pagos.isEmpty) {
    return 'No se ha registrado ningún pago, y el total es ${borrador.total.presentado}';
  }
  if (borrador.montoPagado.monto < borrador.total.monto) {
    return 'Faltan ${borrador.faltante.presentado} para cubrir el total '
        'de ${borrador.total.presentado}';
  }
  return 'Lo registrado supera el total de ${borrador.total.presentado}: solo el efectivo '
      'admite excedente, y ése no se registra como monto sino como lo que el cliente entregó';
}
