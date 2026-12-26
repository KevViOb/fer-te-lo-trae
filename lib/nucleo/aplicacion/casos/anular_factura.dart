import '../../dominio/auditoria/anulacion.dart';
import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/credito/confirmacion_de_devolucion.dart';
import '../../dominio/credito/cuenta_por_cobrar.dart';
import '../../dominio/valor/colones.dart';
import '../../dominio/valor/marca_de_version.dart';
import '../../dominio/documento/estado_de_factura.dart';
import '../../dominio/documento/factura.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../puertos/salida/repositorio_documentos.dart';
import '../puertos/salida/transacciones.dart';
import 'fallos_de_correccion.dart';

export 'fallos_de_correccion.dart' show FacturaNoEncontrada, FacturaYaAnulada;

/// Se intentó anular una fiada con abonos sin confirmar lo que queda por devolver.
class DevolucionSinConfirmar implements Exception {
  const DevolucionSinConfirmar(this.abonado);

  /// Lo que la cuenta lleva abonado hoy, y que queda pendiente de devolución.
  final Colones abonado;

  @override
  String toString() =>
      'DevolucionSinConfirmar: hay ${abonado.presentado} abonados que hay que confirmar antes de '
      'anular';
}

/// Anular una factura registrada por error, con su cuenta por cobrar si la tuvo.
class AnularFactura {
  const AnularFactura({
    required RepositorioDocumentos documentos,
    required RepositorioCuentasPorCobrar cuentas,
    required Bitacora bitacora,
    required EjecutorDeTransacciones ejecutor,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _documentos = documentos,
        _cuentas = cuentas,
        _bitacora = bitacora,
        _ejecutor = ejecutor,
        _reloj = reloj,
        _identificadores = identificadores;

  final RepositorioDocumentos _documentos;
  final RepositorioCuentasPorCobrar _cuentas;
  final Bitacora _bitacora;
  final EjecutorDeTransacciones _ejecutor;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Anula la factura [facturaId] con [motivo], a nombre de [idUsuario].
  Future<void> ejecutar({
    required PermisoSensible permiso,
    required String idUsuario,
    required String facturaId,
    required String motivo,
    ConfirmacionDeDevolucion? devolucion,
  }) async {
    permiso.exigirPara(Accion.anularFactura, idUsuario);

    final MotivoDeAnulacion motivoValido = MotivoDeAnulacion(motivo);

    final Factura? factura = await _documentos.porId(facturaId);
    if (factura == null) {
      throw FacturaNoEncontrada(facturaId);
    }
    if (factura.estado == EstadoDeFactura.anulada) {
      throw FacturaYaAnulada(facturaId);
    }

    final CuentaPorCobrar? cuenta = await _cuentas.cuentaDeFactura(facturaId);

    final Colones? montoPorDevolver = cuenta?.abonado;

    if (montoPorDevolver != null && montoPorDevolver != Colones.cero) {
      if (devolucion == null || !devolucion.cubre(montoPorDevolver)) {
        throw DevolucionSinConfirmar(montoPorDevolver);
      }
    }

    final DateTime momento = _reloj.momentoActual;
    final Anulacion anulacion = Anulacion(
      id: _identificadores.nuevo(),
      facturaId: facturaId,
      usuarioId: idUsuario,
      motivo: motivoValido,
      fechaHora: marcaSiguiente(ahora: momento, anterior: factura.marca),
      montoPorDevolver: montoPorDevolver,
    );
    final AsientoBitacora asiento = AsientoBitacora(
      id: _identificadores.nuevo(),
      momento: momento,
      tipo: AsientoDeCorreccion.facturaAnulada,
      detalle: _detalle(factura, motivoValido, cuenta, montoPorDevolver),
      idAutor: idUsuario,
    );

    await _ejecutor.en((UnidadDeTrabajo uow) async {
      await _documentos.anular(anulacion, uow);

      if (cuenta != null) {
        await _cuentas.anular(cuenta.anular(), uow);
      }

      await _bitacora.asentar(asiento, uow: uow);
    });
  }

  /// Lo que la bitácora va a decir de esta anulación.
  static String _detalle(
    Factura factura,
    MotivoDeAnulacion motivo,
    CuentaPorCobrar? cuenta,
    Colones? montoPorDevolver,
  ) {
    final StringBuffer detalle = StringBuffer(
      'Factura ${factura.numero.presentado} anulada',
    );
    if (cuenta != null) {
      detalle.write('. La cuenta por cobrar también quedó anulada');
      if (montoPorDevolver != null && montoPorDevolver != Colones.cero) {
        detalle.write('. Pendiente de devolución: ${montoPorDevolver.presentado}');
      }
    }

    detalle.write('. Motivo: ${motivo.texto}');
    return detalle.toString();
  }
}
