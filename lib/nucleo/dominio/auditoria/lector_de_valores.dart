import 'dart:convert';

import '../descuento/descuento.dart';
import '../pago/forma_de_pago.dart';
import '../sincronizacion/lector_de_mapa.dart';
import '../valor/colones.dart';

/// Un descuento, con lo que rebajó.
typedef DescuentoAsentado = ({Descuento descuento, Colones monto});

/// Una línea de la factura.
typedef LineaAsentada = ({
  String tipo,
  String descripcion,
  String? talla,
  String? color,
  String? marca,
  String? detalle,
  int cantidad,
  Colones precio,
  DescuentoAsentado? descuento,
  Colones subtotal,
});

typedef PagoAsentado = ({
  FormaDePago forma,
  Colones monto,
  Colones? entregado,
  String? referencia,
});

/// Lo que una factura decía, leído de la bitácora.
final class FacturaAsentada {
  const FacturaAsentada({
    required this.codigoDeCliente,
    required this.lineas,
    required this.descuento,
    required this.total,
    required this.pagos,
    required this.deuda,
  });

  /// El código presentado, o nulo si iba sin cliente.
  final String? codigoDeCliente;

  final List<LineaAsentada> lineas;

  /// El del total de la factura, o nulo si no llevaba.
  final DescuentoAsentado? descuento;

  final Colones total;
  final List<PagoAsentado> pagos;

  /// Lo que la venta dejó debiendo, no el saldo de hoy.
  final Colones deuda;
}

/// Lee lo que escribe `valoresDeFactura`, o nulo si no se puede leer.
FacturaAsentada? leerValoresDeFactura(String? texto) {
  if (texto == null) {
    return null;
  }
  try {
    return _factura(LectorDeMapa(jsonDecode(texto)));
  } on Exception {
    return null;
  } on ArgumentError {
    return null;
  }
}

FacturaAsentada _factura(LectorDeMapa mapa) {
  mapa.soloCon(
    const <String>{'cliente', 'lineas', 'total', 'pagos', 'deuda'},
    optativos: const <String>{'descuento'},
  );
  return FacturaAsentada(
    codigoDeCliente: mapa.textoONulo('cliente'),
    lineas: mapa.mapas('lineas').map(_linea).toList(),
    descuento: _descuento(mapa),
    total: _colones(mapa, 'total'),
    pagos: mapa.mapas('pagos').map(_pago).toList(),
    deuda: _colones(mapa, 'deuda'),
  );
}

LineaAsentada _linea(LectorDeMapa mapa) {
  mapa.soloCon(
    const <String>{'tipo', 'descripcion', 'cantidad', 'precio', 'subtotal'},
    optativos: const <String>{'talla', 'color', 'marca', 'detalle', 'descuento'},
  );
  return (
    tipo: mapa.texto('tipo'),
    descripcion: mapa.texto('descripcion'),
    talla: mapa.textoONulo('talla'),
    color: mapa.textoONulo('color'),
    marca: mapa.textoONulo('marca'),
    detalle: mapa.textoONulo('detalle'),
    cantidad: _positivo(mapa.entero('cantidad')),
    precio: _colones(mapa, 'precio'),
    descuento: _descuento(mapa),
    subtotal: _colones(mapa, 'subtotal'),
  );
}

DescuentoAsentado? _descuento(LectorDeMapa mapa) {
  final LectorDeMapa? descuento = mapa.mapaONulo('descuento');
  if (descuento == null) {
    return null;
  }
  descuento.soloCon(const <String>{'tipo', 'valor', 'monto'});
  return (
    descuento: Descuento.desdeClave(descuento.texto('tipo'), descuento.entero('valor')),
    monto: _colones(descuento, 'monto'),
  );
}

PagoAsentado _pago(LectorDeMapa mapa) {
  mapa.soloCon(
    const <String>{'forma', 'monto'},
    optativos: const <String>{'entregado', 'referencia'},
  );
  final int? entregado = mapa.enteroONulo('entregado');
  return (
    forma: FormaDePago.desdeClave(mapa.texto('forma')),
    monto: _colones(mapa, 'monto'),
    entregado: entregado == null ? null : Colones.de(entregado),
    referencia: mapa.textoONulo('referencia'),
  );
}

Colones _colones(LectorDeMapa mapa, String clave) => Colones.de(mapa.entero(clave));

int _positivo(int cantidad) =>
    cantidad > 0 ? cantidad : throw const FormatException('No es una cantidad posible');
