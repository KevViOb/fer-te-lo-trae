import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/auditoria/correccion.dart';
import '../../dominio/caja/dia_contable.dart';
import '../../dominio/cliente/cliente.dart';
import '../../dominio/credito/confirmacion_de_fiado.dart';
import '../../dominio/credito/cuenta_por_cobrar.dart';
import '../../dominio/credito/estado_de_cuenta.dart';
import '../../dominio/descuento/confirmacion_de_descuentos.dart';
import '../../dominio/documento/borrador_de_factura.dart';
import '../../dominio/documento/estado_de_factura.dart';
import '../../dominio/documento/factura.dart';
import '../../dominio/documento/version_de_factura.dart';
import '../../dominio/pago/cambios_del_cobro.dart';
import '../../dominio/valor/colones.dart';
import '../../dominio/valor/marca_de_version.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../puertos/salida/repositorio_de_correcciones.dart';
import '../puertos/salida/repositorio_documentos.dart';
import '../puertos/salida/transacciones.dart';
import 'fallos_de_correccion.dart';
import 'producir_papel.dart';
import 'reglas_del_cobro.dart';

/// Se guardó una corrección que no cambia nada.
class CorreccionSinCambios implements Exception {
  const CorreccionSinCambios(this.facturaId);

  final String facturaId;

  @override
  String toString() => 'CorreccionSinCambios: la factura $facturaId ya dice exactamente eso';
}

/// Nadie aceptó todavía que se mueva el total de ese día.
class CorreccionSinConfirmar implements Exception {
  const CorreccionSinConfirmar({
    required this.diaContable,
    required this.totalAnterior,
    required this.totalNuevo,
    required this.cobro,
    required this.cliente,
  });

  final DiaContable diaContable;
  final Colones totalAnterior;
  final Colones totalNuevo;

  /// Solo lo que cambia, y vacío si se cobró igual.
  final List<CambioDeCobro> cobro;

  /// Nulo si sigue a nombre del mismo.
  final CambioDeCliente? cliente;

  @override
  String toString() =>
      'CorreccionSinConfirmar: el ${diaContable.texto} pasaría de ${totalAnterior.presentado} a '
      '${totalNuevo.presentado} en esta venta y nadie lo confirmó';
}

/// Lanza [CorreccionSinCambios] si [borrador] dice lo mismo que [factura] y su [cuenta].
void exigirAlgunCambio({
  required Factura factura,
  required CuentaPorCobrar? cuenta,
  required BorradorDeFactura borrador,
}) {
  final String antes = valoresDeFactura(
    lineas: factura.lineas,
    descuentoTotal: factura.descuentoTotal,
    total: factura.total,
    pagos: factura.pagos,
    deuda: cuenta?.montoOriginal ?? Colones.cero,
    codigoDeCliente: factura.clienteId,
  );
  final String despues = valoresDeFactura(
    lineas: borrador.lineas,
    descuentoTotal: borrador.descuentoTotal,
    total: borrador.total,
    pagos: borrador.pagos,
    deuda: borrador.montoFiado,
    codigoDeCliente: borrador.clienteId,
  );
  if (antes == despues) {
    throw CorreccionSinCambios(factura.id);
  }
}

/// Corregir una factura ya emitida, sin cambiarle el número ni el día.
class CorregirFactura {
  const CorregirFactura({
    required RepositorioDocumentos documentos,
    required RepositorioCuentasPorCobrar cuentas,
    required RepositorioDeCorrecciones correcciones,
    required RepositorioClientes clientes,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _documentos = documentos,
        _cuentas = cuentas,
        _correcciones = correcciones,
        _clientes = clientes,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDocumentos _documentos;
  final RepositorioCuentasPorCobrar _cuentas;
  final RepositorioDeCorrecciones _correcciones;
  final RepositorioClientes _clientes;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Deja la factura [facturaId] diciendo lo que dice [borrador], a nombre de [idUsuario].
  Future<void> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required String facturaId,
    required VersionDeFactura version,
    required BorradorDeFactura borrador,
    required String motivo,
    ConfirmacionDeCorreccion? confirmacion,
    ConfirmacionDeDescuentos? confirmacionDeDescuentos,
    PermisoSimple? permisoDeFiado,
    ConfirmacionDeFiado? confirmacionDeFiado,
  }) async {
    borrador = borrador.copia();

    permiso.exigirPara(Accion.editarFacturaEmitida, idUsuario);
    exigirPermisoDeFiado(borrador, permisoDeFiado, idUsuario);

    final MotivoDeCorreccion motivoValido = MotivoDeCorreccion(motivo);

    final Factura? factura = await _documentos.porId(facturaId);
    if (factura == null) {
      throw FacturaNoEncontrada(facturaId);
    }
    if (factura.estado == EstadoDeFactura.anulada) {
      throw FacturaYaAnulada(facturaId);
    }

    final CuentaPorCobrar? cuenta = await _cuentas.cuentaDeFactura(facturaId);

    final VersionDeFactura actual = VersionDeFactura.de(factura, cuenta);
    if (version.esOtraFactura(actual)) {
      throw FacturaQueCambio(facturaId);
    }
    if (cuenta != null && version.cambioLoAbonado(actual)) {
      throw CuentaQueCambio(cuenta.id);
    }

    exigirAlgunCambio(factura: factura, cuenta: cuenta, borrador: borrador);

    final String valorAnterior = valoresDeFactura(
      lineas: factura.lineas,
      descuentoTotal: factura.descuentoTotal,
      total: factura.total,
      pagos: factura.pagos,
      deuda: cuenta?.montoOriginal ?? Colones.cero,
      codigoDeCliente: await _codigoDe(factura.clienteId),
    );
    final String valorNuevo = valoresDeFactura(
      lineas: borrador.lineas,
      descuentoTotal: borrador.descuentoTotal,
      total: borrador.total,
      pagos: borrador.pagos,
      deuda: borrador.montoFiado,
      codigoDeCliente: await _codigoDe(borrador.clienteId),
    );

    final bool quedaFiada = exigirVentaCobrada(borrador, confirmacion: confirmacionDeDescuentos);
    final CuentaPorCobrar? cuentaCorregida = cuenta?.corregir(
      montoOriginal: borrador.montoFiado,
      clienteId: borrador.clienteId,
      facturaSinCliente: factura.clienteId == null,
    );
    if (quedaFiada) {
      await _exigirDeudaPreviaVista(borrador, cuenta, confirmacionDeFiado);
    }

    final List<CambioDeCobro> cobro = cambiosDelCobro(
      pagosAntes: factura.pagos,
      fiadoAntes: cuenta?.montoOriginal ?? Colones.cero,
      pagosDespues: borrador.pagos,
      fiadoDespues: borrador.montoFiado,
    );
    final CambioDeCliente? cliente = cambioDeCliente(factura.clienteId, borrador.clienteId);
    if (!(confirmacion?.cubre(
          anterior: factura.total,
          nuevo: borrador.total,
          cobro: cobro,
          cliente: cliente,
        ) ??
        false)) {
      throw CorreccionSinConfirmar(
        diaContable: factura.diaContable,
        totalAnterior: factura.total,
        totalNuevo: borrador.total,
        cobro: cobro,
        cliente: cliente,
      );
    }

    final DateTime momento = _reloj.momentoActual;

    final Colones saldo = cuentaCorregida?.saldo ?? borrador.montoFiado;
    final Factura corregida = factura.corregida(
      clienteId: borrador.clienteId,
      lineas: borrador.lineas,
      descuentoTotal: borrador.descuentoTotal,
      pagos: borrador.pagos,
      estado: saldo == Colones.cero ? EstadoDeFactura.pagada : EstadoDeFactura.fiada,
      corregidaEn: marcaSiguiente(ahora: momento, anterior: factura.marca),
    );
    final AsientoBitacora asiento = AsientoBitacora(
      id: _identificadores.nuevo(),
      momento: momento,
      tipo: AsientoDeCorreccion.facturaCorregida,

      detalle: 'Factura ${factura.numero.presentado} corregida. '
          'Total anterior: ${factura.total.presentado}. '
          'Total nuevo: ${corregida.total.presentado}. Motivo: ${motivoValido.texto}',
      idAutor: idUsuario,
      valorAnterior: valorAnterior,
      valorNuevo: valorNuevo,
    );

    final CuentaPorCobrar? cuentaNueva = cuenta == null && quedaFiada
        ? CuentaPorCobrar(
            id: _identificadores.nuevo(),
            documentoId: facturaId,
            clienteId: borrador.clienteId!,
            montoOriginal: borrador.montoFiado,
          )
        : null;

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _correcciones.corregir(
        leida: factura,
        corregida: corregida,
        cuenta: cuenta == null || cuentaCorregida == null
            ? null
            : (leida: cuenta, corregida: cuentaCorregida),
        uow: uow,
      );
      if (cuentaNueva != null) {
        await _cuentas.abrir(cuentaNueva, uow);
      }

      await _bitacora.asentar(asiento, uow: uow);
    });
  }

  /// El código con que la bitácora nombra al cliente, o nulo si la venta no lleva.
  Future<String?> _codigoDe(String? clienteId) async {
    if (clienteId == null) {
      return null;
    }
    final Cliente? cliente = await _clientes.porId(clienteId);
    if (cliente == null) {
      throw ClienteAusente(clienteId);
    }
    return cliente.codigo.presentado;
  }

  /// Que alguien haya visto lo que el cliente debe aparte de esta venta.
  Future<void> _exigirDeudaPreviaVista(
    BorradorDeFactura borrador,
    CuentaPorCobrar? cuenta,
    ConfirmacionDeFiado? confirmacion,
  ) async {
    final String clienteId = borrador.clienteId!;
    final bool esDelMismoCliente = cuenta?.clienteId == clienteId;
    if (esDelMismoCliente && borrador.montoFiado.monto <= cuenta!.montoOriginal.monto) {
      return;
    }

    final Colones saldo = await _cuentas.saldoDe(clienteId);
    final Colones propio =
        cuenta != null && esDelMismoCliente && cuenta.estado == EstadoDeCuenta.abierta
            ? cuenta.saldo
            : Colones.cero;

    if (cuenta != null && saldo.monto < propio.monto) {
      throw CuentaQueCambio(cuenta.id);
    }
    exigirDeudaPreviaVista(saldo - propio, confirmacion: confirmacion);
  }
}
