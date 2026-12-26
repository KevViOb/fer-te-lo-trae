import 'dart:convert';

import '../descuento/descuento.dart';
import '../linea/linea_documento.dart';
import '../linea/linea_producto.dart';
import '../linea/suma_de_lineas.dart';
import '../pago/cambios_del_cobro.dart';
import '../pago/pago.dart';
import '../pago/pago_efectivo.dart';
import '../pago/pago_electronico.dart';
import '../valor/colones.dart';
import 'motivo.dart';

/// El motivo de una corrección llegó sin nada que se vea.
class MotivoDeCorreccionVacio implements Exception {
  const MotivoDeCorreccionVacio();

  @override
  String toString() => 'MotivoDeCorreccionVacio: para corregir una factura hay que decir por qué.';
}

/// Por qué se corrigió una factura.
final class MotivoDeCorreccion {
  MotivoDeCorreccion(String texto)
      : texto = exigirMotivo(texto, siFalta: const MotivoDeCorreccionVacio());

  /// En un renglón, y con algo que se vea.
  final String texto;
}

/// La factura pasa a otro cliente.
typedef CambioDeCliente = ({String? antes, String? despues});

/// El cambio entre [antes] y [despues], o nulo si sigue siendo el mismo.
CambioDeCliente? cambioDeCliente(String? antes, String? despues) =>
    antes == despues ? null : (antes: antes, despues: despues);

/// Que quien corrige aceptó mover el total de ese día.
final class ConfirmacionDeCorreccion {
  ConfirmacionDeCorreccion({
    required this.totalAnterior,
    required this.totalNuevo,
    required List<CambioDeCobro> cobro,
    required this.cliente,
  }) : cobro = List<CambioDeCobro>.unmodifiable(cobro);

  /// Lo que el aviso mostró que la factura decía.
  final Colones totalAnterior;

  /// Lo que el aviso mostró que va a decir.
  final Colones totalNuevo;

  /// Lo que el aviso mostró que cambia en cómo se cobró.
  final List<CambioDeCobro> cobro;

  /// A quién mostró que pasa la factura; nulo si sigue a nombre del mismo.
  final CambioDeCliente? cliente;

  /// Si se aceptó exactamente esto.
  bool cubre({
    required Colones anterior,
    required Colones nuevo,
    required List<CambioDeCobro> cobro,
    required CambioDeCliente? cliente,
  }) =>
      anterior == totalAnterior &&
      nuevo == totalNuevo &&
      cliente == this.cliente &&
      _esElMostrado(cobro);

  bool _esElMostrado(List<CambioDeCobro> otro) {
    if (otro.length != cobro.length) {
      return false;
    }
    for (int i = 0; i < otro.length; i++) {
      if (otro[i] != cobro[i]) {
        return false;
      }
    }
    return true;
  }
}

/// Lo que una factura dice, tal como lo guarda la bitácora antes y después de corregirla.
String valoresDeFactura({
  required Iterable<LineaDocumento> lineas,
  required Descuento descuentoTotal,
  required Colones total,
  required Iterable<Pago> pagos,
  required Colones deuda,
  required String? codigoDeCliente,
}) =>
    jsonEncode(<String, Object?>{
      'cliente': codigoDeCliente,
      'lineas': <Object?>[for (final LineaDocumento linea in lineas) _valoresDeLinea(linea)],
      ..._valoresDelDescuento(descuentoTotal, lineas.subtotal),
      'total': total.monto,
      'pagos': <Object?>[for (final Pago pago in pagos) _valoresDelPago(pago)],
      'deuda': deuda.monto,
    });

Map<String, Object?> _valoresDeLinea(LineaDocumento linea) => <String, Object?>{
      'tipo': linea.tipoPersistido,
      'descripcion': linea.descripcion,
      if (linea is LineaProducto) ...<String, Object?>{
        if (linea.talla != null) 'talla': linea.talla,
        if (linea.color != null) 'color': linea.color,
        if (linea.marca != null) 'marca': linea.marca,
        if (linea.detalle != null) 'detalle': linea.detalle,
      },
      'cantidad': linea.cantidad,
      'precio': linea.precioUnitario.monto,
      ..._valoresDelDescuento(linea.descuento, linea.precioBruto),
      'subtotal': linea.subtotal.monto,
    };

/// Sin descuento no se dice nada.
Map<String, Object?> _valoresDelDescuento(Descuento descuento, Colones base) => <String, Object?>{
      if (descuento is! SinDescuento)
        'descuento': <String, Object?>{
          'tipo': descuento.tipoPersistido,
          'valor': descuento.valorPersistido,
          'monto': descuento.montoSobre(base).monto,
        },
    };

Map<String, Object?> _valoresDelPago(Pago pago) => <String, Object?>{
      'forma': pago.forma.clave,
      'monto': pago.monto.monto,
      if (pago is PagoEfectivo) 'entregado': pago.efectivoEntregado.monto,
      if (pago is PagoElectronico && pago.referencia != null) 'referencia': pago.referencia,
    };
