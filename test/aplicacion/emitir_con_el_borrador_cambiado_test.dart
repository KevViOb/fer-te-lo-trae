import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/documento_emitido.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/emitir_factura.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/emisor_comprobante.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/estado_de_tramo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

/// Lo que se emite es lo que había al tocar «Emitir», aunque el borrador siga cambiando.
final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 0);
const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);

class _Cuentas implements RepositorioCuentasPorCobrar {
  _Cuentas(this._mientrasLee);

  final void Function()? _mientrasLee;
  final List<CuentaPorCobrar> abiertas = <CuentaPorCobrar>[];

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<Colones> saldoDe(String clienteId) async {
    _mientrasLee?.call();
    return Colones.cero;
  }

  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) async => abiertas.add(cuenta);

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Secuencia implements SecuenciaDeDocumentos {
  _Secuencia(this._mientrasPide);

  final void Function()? _mientrasPide;

  @override
  Future<ResultadoDeNumeracion> siguiente(SerieDeNumeracion serie, UnidadDeTrabajo uow) async {
    _mientrasPide?.call();
    return NumeroAsignado(
      numero: NumeroDeDocumento(serie: serie, valor: 8001),
      estado: const Holgado(4998),
    );
  }

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');

  @override
  Future<void> adelantarHasta(SerieDeNumeracion serie, int numero, UnidadDeTrabajo uow) async {}
}

class _Documentos implements RepositorioDocumentos {
  final List<Documento> guardados = <Documento>[];

  @override
  Future<void> guardar(Documento documento, UnidadDeTrabajo uow) async => guardados.add(documento);

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Clientes implements RepositorioClientes {
  @override
  Future<Cliente?> porId(String id) async =>
      Cliente(id: id, codigo: CodigoCliente(7), nombre: 'Ana Ficticia', creadoEn: _ahora);

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('este doble no hace ${llamada.memberName}');
}

class _Pdf implements GeneradorPDF {
  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async =>
      Uint8List.fromList(<int>[37, 80, 68, 70]);
}

class _Emisor implements EmisorComprobante {
  @override
  Future<void> darPorEmitida(Factura factura) async {}
}

BorradorDeFactura _fiada() => BorradorDeFactura()
  ..agregar(LineaServicio(
    id: 'l-1',
    orden: 1,
    descripcion: 'Entrega',
    cantidad: 1,
    precioUnitario: Colones.de(20000),
    descuento: const SinDescuento(),
  ))
  ..clienteId = 'c-1'
  ..agregarPago(PagoEfectivo(
    id: 'p-1',
    monto: Colones.de(5000),
    fechaHora: _ahora,
    efectivoEntregado: Colones.de(5000),
  ))
  ..marcarFiada(fiada: true);

Future<(Factura, CuentaPorCobrar)> _emitir(
  BorradorDeFactura borrador, {
  void Function()? mientrasLeeLaDeuda,
  void Function()? mientrasPideElNumero,
}) async {
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(_ahora),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  final _Cuentas cuentas = _Cuentas(mientrasLeeLaDeuda);
  final _Documentos documentos = _Documentos();

  final DocumentoEmitido emitido = await EmitirFactura(
    documentos: documentos,
    cuentas: cuentas,
    secuencias: _Secuencia(mientrasPideElNumero),
    ejecutor: EjecutorDeTransacciones(MotorEnMemoria()),
    pdf: _Pdf(),
    clientes: _Clientes(),
    emisor: _Emisor(),
    reloj: RelojFijo(_ahora),
    identificadores: GeneradorEnSecuencia(),
  ).ejecutar(
    permiso: await control.autorizar(_rafael, Accion.emitirFacturaYCotizacion) as PermisoSimple,
    idUsuario: _rafael.idUsuario,
    dispositivoId: 'eq-1',
    borrador: borrador,
    permisoDeFiado: await control.autorizar(_rafael, Accion.registrarVentaFiada) as PermisoSimple,
  );
  expect(emitido.documento, same(documentos.guardados.single));
  return (documentos.guardados.single as Factura, cuentas.abiertas.single);
}

void _sinCambios((Factura, CuentaPorCobrar) guardado) {
  final (Factura factura, CuentaPorCobrar cuenta) = guardado;
  expect(factura.total, Colones.de(20000));
  expect(factura.clienteId, 'c-1');
  expect(factura.pagos.map((Pago p) => p.monto), <Colones>[Colones.de(5000)]);
  expect(cuenta.montoOriginal, Colones.de(15000));
  expect(cuenta.clienteId, 'c-1');
}

void main() {
  test('quitar el pago mientras se lee la deuda no descuadra pagado + saldo = total', () async {
    final BorradorDeFactura borrador = _fiada();

    _sinCambios(await _emitir(borrador, mientrasLeeLaDeuda: () => borrador.quitarPago(0)));

    expect(borrador.pagos, isEmpty, reason: 'La prueba no diría nada si nadie lo hubiera tocado.');
  });

  test('tampoco entra lo que cambia mientras se pide el número', () async {
    final BorradorDeFactura borrador = _fiada();

    _sinCambios(await _emitir(
      borrador,
      mientrasPideElNumero: () => borrador
        ..quitar(1)
        ..clienteId = 'c-2',
    ));
  });
}
