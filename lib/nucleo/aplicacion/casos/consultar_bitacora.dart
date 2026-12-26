import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/auditoria/diferencias.dart';
import '../../dominio/auditoria/hecho_asentado.dart';
import '../../dominio/auditoria/titulo_de_asiento.dart';
import '../../dominio/caja/dia_contable.dart';
import '../../dominio/caja/periodo.dart';
import '../../dominio/valor/texto_visible.dart';
import '../../seguridad/accion.dart';
import '../../seguridad/control_de_acceso.dart';
import '../../seguridad/persona_del_negocio.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/registro_de_hechos.dart';
import '../puertos/salida/reloj.dart';
import 'fecha_de_respaldo.dart';
import 'guardia_de_soporte.dart';

/// Cómo se llaman las personas y los clientes que nombra el registro.
final class NombresDelRegistro {
  const NombresDelRegistro({
    this.personas = const <String, String>{},
    this.clientes = const <String, String>{},
  });

  final Map<String, String> personas;
  final Map<String, String> clientes;

  /// El nombre, si está en este equipo; si no, por su identificador fijo.
  String quien(String? idAutor) {
    if (idAutor == null) {
      return 'Sin identificar';
    }
    final String? nombre = personas[idAutor];
    if (nombre != null) {
      return nombre;
    }
    if (idAutor == PersonaDelNegocio.propietario.id) {
      return 'Propietario';
    }
    if (idAutor == PersonaDelNegocio.soporte.id) {
      return 'Soporte';
    }
    return idAutor == PersonaDelNegocio.colaboradora.id ? 'Colaboradora' : 'Sin identificar';
  }

  /// El nombre de hoy con su código al lado, o el código solo si ese cliente no está.
  String cliente(String codigo) {
    final String nombre = soloLoVisible(clientes[codigo] ?? '');
    return nombre.isEmpty ? codigo : '$nombre ($codigo)';
  }
}

/// Revisar quién hizo qué.
class ConsultarBitacora {
  ConsultarBitacora({
    required RegistroDeHechos registro,
    required GuardiaDeSoporte guardia,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
  })  : _registro = registro,
        _guardia = guardia,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores;

  final RegistroDeHechos _registro;
  final GuardiaDeSoporte _guardia;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;

  final Map<String, _Mostrado> _mostrado = <String, _Mostrado>{};

  _Mostrado _mostradoA(String idUsuario) => _mostrado.putIfAbsent(idUsuario, _Mostrado.new);

  /// Los hechos de [periodo], del más nuevo al más viejo.
  Future<List<HechoAsentado>> ejecutar(
    PermisoConcedido permiso,
    String idUsuario,
    Periodo periodo, {
    required bool soloCambios,
  }) async {
    await _pasar(permiso, idUsuario);
    await _asentarSiEsSoporte(
      idUsuario,
      '${soloCambios ? 'Los cambios' : 'Todo lo'} del ${_dia(periodo.desde)} al ${_dia(periodo.hasta)}',
    );

    final List<HechoAsentado> hechos =
        await _registro.entre(periodo.desde, periodo.hasta, soloCambios: soloCambios);
    final _Mostrado mostrado = _mostradoA(idUsuario);
    for (final HechoAsentado hecho in hechos) {
      mostrado.personas.addAll(<String>[?hecho.idAutor]);
      mostrado.codigos.addAll(hecho.codigosNombrados);
    }
    return hechos;
  }

  /// Lo que cambió en [hecho], o nulo si no se puede mostrar.
  Future<List<Diferencia>?> diferenciasDe(
    PermisoConcedido permiso,
    String idUsuario,
    HechoAsentado hecho,
  ) async {
    await _pasar(permiso, idUsuario);
    await _asentarSiEsSoporte(
      idUsuario,
      <String>[
        'Un cambio del ${fechaDeRespaldo(hecho.momento)} a las ${horaDeAsiento(hecho.momento)}: '
            '${tituloDeAsiento(hecho.tipo)}',
        ?hecho.deQueTrata,
      ].join(', '),
    );

    final ValoresDelHecho? valores = await _registro.valoresDe(hecho.id);
    final List<Diferencia>? cambios = diferenciasEntre(valores?.antes, valores?.despues);
    for (final CambioElCliente cambio
        in (cambios ?? const <Diferencia>[]).whereType<CambioElCliente>()) {
      _mostradoA(idUsuario).codigos.addAll(<String>[?cambio.antes, ?cambio.despues]);
    }
    return cambios;
  }

  /// Los nombres de esas personas y esos clientes, solo de los que ya le salieron a [idUsuario] en
  /// lo que las otras dos mostraron.
  Future<NombresDelRegistro> nombres(
    PermisoConcedido permiso,
    String idUsuario, {
    Set<String> personas = const <String>{},
    Set<String> codigos = const <String>{},
  }) async {
    await _pasar(permiso, idUsuario);

    final _Mostrado mostrado = _mostradoA(idUsuario);
    final Set<String> estas = personas.intersection(mostrado.personas);
    final Set<String> estos = codigos.intersection(mostrado.codigos);
    return NombresDelRegistro(
      personas: estas.isEmpty
          ? const <String, String>{}
          : await _registro.nombresDePersonas(estas),
      clientes: estos.isEmpty
          ? const <String, String>{}
          : await _registro.nombresDeClientes(estos),
    );
  }

  Future<void> _pasar(PermisoConcedido permiso, String idUsuario) async {
    permiso.exigirPara(Accion.consultarBitacora, idUsuario);
    await _guardia.exigir(idUsuario);
  }

  Future<void> _asentarSiEsSoporte(String idUsuario, String detalle) async {
    if (idUsuario == PersonaDelNegocio.soporte.id) {
      await _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: AsientoDeSoporte.registroVisto,
          detalle: detalle,
          idAutor: idUsuario,
        ),
      );
    }
  }

  static String _dia(DiaContable dia) => fechaDeRespaldo(DateTime(dia.anio, dia.mes, dia.dia));
}

class _Mostrado {
  final Set<String> personas = <String>{};
  final Set<String> codigos = <String>{};
}
