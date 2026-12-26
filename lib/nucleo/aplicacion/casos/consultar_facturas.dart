import '../../dominio/caja/periodo.dart';
import '../../dominio/cliente/cliente.dart';
import '../../dominio/documento/factura.dart';
import 'fallos_de_consulta.dart';
import '../../dominio/documento/resumen_de_factura.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/compartidor_de_archivo.dart';
import '../puertos/salida/guardador_de_archivo.dart';
import 'compartir_documento.dart';
import 'guardar_documento.dart';
import 'producir_papel.dart';
import '../puertos/salida/generador_pdf.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_clientes.dart';
import '../puertos/salida/repositorio_cuentas_por_cobrar.dart';
import '../puertos/salida/repositorio_documentos.dart';

/// Listar las facturas emitidas de un período.
class ConsultarFacturas {
  ConsultarFacturas({
    required RepositorioDocumentos repositorio,
    required GeneradorPDF pdf,
    required RepositorioClientes clientes,
    required RepositorioCuentasPorCobrar cuentas,
    required Reloj reloj,
    required CompartidorDeArchivo compartidor,
    required GuardadorDeArchivo guardador,
  })  : _repositorio = repositorio,
        _clientes = clientes,
        _papel = ProducirPapelDeFactura(
          pdf: pdf,
          clientes: clientes,
          cuentas: cuentas,
          reloj: reloj,
        ),
        _compartir = CompartirDocumento(compartidor),
        _guardar = GuardarDocumento(guardador);

  final RepositorioDocumentos _repositorio;
  final RepositorioClientes _clientes;

  /// El papel con su cliente y sus abonos resueltos, armado acá adentro por lo mismo que
  /// [_compartir].
  final ProducirPapelDeFactura _papel;
  /// Comparte a traves del caso de uso y no del puerto, para que el nombre del archivo se arme en
  /// un solo lugar.
  final CompartirDocumento _compartir;
  final GuardarDocumento _guardar;

  /// Los resúmenes de las facturas de [periodo], de la más reciente a la más vieja.
  Future<List<ResumenDeFactura>> ejecutar(
    PermisoConcedido permiso,
    String idUsuario,
    Periodo periodo,
  ) async {
    permiso.exigirPara(Accion.consultarFacturas, idUsuario);

    return _repositorio.facturasDe(periodo);
  }

  /// La factura entera de una fila del listado, o `null` si ya no está.
  Future<Factura?> detalleDe(
    PermisoConcedido permiso,
    String idUsuario,
    String idFactura,
  ) async {
    permiso.exigirPara(Accion.consultarFacturas, idUsuario);

    return _repositorio.porId(idFactura);
  }

  /// El cliente de una factura, para mostrar su nombre al corregirla, o `null` si este equipo no lo
  /// tiene.
  Future<Cliente?> clienteDe(
    PermisoConcedido permiso,
    String idUsuario,
    String clienteId,
  ) async {
    permiso.exigirPara(Accion.consultarFacturas, idUsuario);

    return _clientes.porId(clienteId);
  }

  /// Vuelve a producir el documento de una factura ya emitida.
  Future<PapelDeFactura> documentoDe(
    PermisoConcedido permiso,
    String idUsuario,
    Factura factura,
  ) async {
    permiso.exigirPara(Accion.consultarFacturas, idUsuario);

    try {
      return await _papel.de(factura);
    } catch (causa) {
      throw DocumentoNoRegenerado(factura, causa);
    }
  }

  /// El papel de un abono que se acaba de registrar.
  Future<PapelDeFactura> papelDelAbono(
    PermisoConcedido permiso,
    String idUsuario, {
    required String facturaId,
    required String abonoId,
  }) async {
    permiso.exigirPara(Accion.consultarFacturas, idUsuario);

    final Factura? factura = await _repositorio.porId(facturaId);
    if (factura == null) {
      throw StateError('La factura $facturaId ya no está en este equipo');
    }
    return _papel.de(factura, abonoId: abonoId);
  }

  /// Comparte un documento ya producido.
  Future<bool> compartir(PapelDeFactura papel) =>
      _compartir.elPdfDe(papel.pdf, papel.factura, numeroDeAbono: papel.numeroDeAbono);

  /// Deja el PDF ya producido donde la persona elija.
  Future<ResultadoDeGuardado> guardar(PapelDeFactura papel) =>
      _guardar.elPdfDe(papel.pdf, papel.factura, numeroDeAbono: papel.numeroDeAbono);
}
