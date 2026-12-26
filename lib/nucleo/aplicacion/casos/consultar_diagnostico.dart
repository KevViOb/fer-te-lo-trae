import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/cliente/codigo_cliente.dart';
import '../../dominio/numeracion/numero_de_documento.dart';
import '../../dominio/numeracion/serie_de_numeracion.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../puertos/salida/almacen_de_copias.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/estado_de_respaldos.dart';
import '../puertos/salida/estado_del_equipo.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import 'fecha_de_respaldo.dart';
import 'guardia_de_soporte.dart';

typedef RenglonDeDiagnostico = ({String que, String valor});

/// Lo que se ve, renglón por renglón.
final class Diagnostico {
  const Diagnostico._(this.renglones);

  final List<RenglonDeDiagnostico> renglones;

  String get _texto =>
      renglones.map((RenglonDeDiagnostico r) => '${r.que}: ${r.valor}').join('\n');
}

/// Mirar cómo está el equipo sin cambiarle nada.
class ConsultarDiagnostico {
  const ConsultarDiagnostico({
    required GuardiaDeSoporte guardia,
    required EstadoDeLaBase base,
    required SistemaDelEquipo sistema,
    required AlmacenDeCopias copias,
    required EstadoDeRespaldos respaldos,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _guardia = guardia,
        _base = base,
        _sistema = sistema,
        _copias = copias,
        _respaldos = respaldos,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final GuardiaDeSoporte _guardia;
  final EstadoDeLaBase _base;
  final SistemaDelEquipo _sistema;
  final AlmacenDeCopias _copias;
  final EstadoDeRespaldos _respaldos;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  /// Lanza [SoporteTerminado] si el modo ya no está vigente.
  Future<Diagnostico> ejecutar({
    required PermisoConcedido permiso,
    required String idUsuario,
  }) async {
    await _pasar(permiso, idUsuario, AsientoDeSoporte.diagnosticoVisto, 'Miró el diagnóstico');

    return Diagnostico._(<RenglonDeDiagnostico>[
      (que: 'Versión de la aplicación', valor: _sistema.versionDeLaAplicacion),
      (que: 'Sistema', valor: _sistema.sistema),
      await _uno('Versión de la base', () async => '${await _base.version()}'),
      await _uno('Revisión de la base',
          () async => await _base.estaSana() ? 'Sin daños' : 'Tiene daños'),
      await _uno('Tamaño de la base', () async => _tamano(await _base.bytes())),
      ...await _varios('Números de este equipo', _numeracion),
      ...await _varios('Cuánto hay guardado', _cuantosHay),
      await _uno('Copias en el equipo', _lasCopias),
      await _uno('Último respaldo',
          () async => _cuando((await _respaldos.resumen()).ultimoSacado) ?? 'Ninguno'),
      await _uno('Última sincronización',
          () async => _cuando(await _base.ultimaSincronizacion()) ?? 'Ninguna'),
    ]);
  }

  /// El texto de [visto], para mandarlo.
  Future<String> copiar(
    Diagnostico visto, {
    required PermisoConcedido permiso,
    required String idUsuario,
  }) async {
    await _pasar(permiso, idUsuario, AsientoDeSoporte.diagnosticoCopiado, 'Copió el diagnóstico');
    return visto._texto;
  }

  /// El permiso, la guardia y el asiento, antes de leer nada.
  Future<void> _pasar(
    PermisoConcedido permiso,
    String idUsuario,
    String tipo,
    String detalle,
  ) async {
    permiso.exigirPara(Accion.diagnosticar, idUsuario);
    await _guardia.exigir(idUsuario);
    await _bitacora.asentar(
      AsientoBitacora(
        id: _identificadores.nuevo(),
        momento: _reloj.momentoActual,
        tipo: tipo,
        detalle: detalle,
        idAutor: idUsuario,
      ),
    );
  }

  static Future<RenglonDeDiagnostico> _uno(String que, Future<String> Function() leer) async =>
      (await _varios(que, () async => <RenglonDeDiagnostico>[(que: que, valor: await leer())]))
          .single;

  /// Lo que falla se dice y no detiene lo demás.
  static Future<List<RenglonDeDiagnostico>> _varios(
    String que,
    Future<List<RenglonDeDiagnostico>> Function() leer,
  ) async {
    try {
      return await leer();
    } on Object {
      return <RenglonDeDiagnostico>[(que: que, valor: 'No se pudo leer')];
    }
  }

  Future<List<RenglonDeDiagnostico>> _numeracion() async {
    final NumeracionDelEquipo? n = await _base.numeracion();
    if (n == null) {
      return const <RenglonDeDiagnostico>[(que: 'Equipo', valor: 'Sin elegir')];
    }
    String ultima(SerieDeNumeracion serie, int valor) => valor < n.tramo.desde
        ? 'Ninguna'
        : NumeroDeDocumento(serie: serie, valor: valor).presentado;
    return <RenglonDeDiagnostico>[
      (que: 'Equipo', valor: '${n.tramo.desde} a ${n.tramo.hasta}'),
      (que: 'Última factura', valor: ultima(SerieDeNumeracion.facturas, n.ultimaFactura)),
      (que: 'Última cotización', valor: ultima(SerieDeNumeracion.cotizaciones, n.ultimaCotizacion)),
      (
        que: 'Último código de cliente',
        valor: n.ultimoCliente < n.tramo.desde
            ? 'Ninguno'
            : CodigoCliente(n.ultimoCliente).presentado,
      ),
    ];
  }

  Future<List<RenglonDeDiagnostico>> _cuantosHay() async {
    final CuantosHay hay = await _base.cuantosHay();
    return <RenglonDeDiagnostico>[
      (que: 'Facturas', valor: '${hay.facturas}'),
      (que: 'Cotizaciones', valor: '${hay.cotizaciones}'),
      (que: 'Clientes', valor: '${hay.clientes}'),
      (que: 'Cuentas por cobrar', valor: '${hay.cuentas}'),
      (que: 'Abonos', valor: '${hay.abonos}'),
      (que: 'Anulaciones', valor: '${hay.anulaciones}'),
      (que: 'Usuarios', valor: '${hay.usuarios}'),
      (que: 'Hechos en el registro', valor: '${hay.asientos}'),
    ];
  }

  Future<String> _lasCopias() async {
    final List<CopiaGuardada> copias = await _copias.listar();
    if (copias.isEmpty) {
      return 'Ninguna';
    }
    final Iterable<CopiaGuardada> buenas = copias.where((CopiaGuardada c) => c.esquema != null);
    final int malas = copias.length - buenas.length;
    return <String>[
      '${copias.length}',
      if (malas > 0) malas == 1 ? 'y 1 no se puede leer' : 'y $malas no se pueden leer',
      if (buenas.isNotEmpty) 'la última del ${_cuando(buenas.first.momento)}',
    ].join(', ');
  }

  static String? _cuando(DateTime? momento) =>
      momento == null ? null : '${fechaDeRespaldo(momento)} ${horaDeAsiento(momento)}';

  static String _tamano(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).round()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}
