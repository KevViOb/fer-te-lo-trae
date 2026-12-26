import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/numeracion/dispositivo.dart';
import '../../dominio/numeracion/resultado_de_numeracion.dart';
import '../../dominio/sincronizacion/comprobar_pareja.dart';
import '../../dominio/sincronizacion/equipo_presentado.dart';
import '../puertos/salida/bitacora.dart';
import '../puertos/salida/generador_identificadores.dart';
import '../puertos/salida/reloj.dart';
import '../puertos/salida/repositorio_dispositivo.dart';
import '../puertos/salida/transporte_sincronizacion.dart';
import 'resultados_de_emparejamiento.dart';

/// Lo que hacen los dos equipos cuando ya hay canal.
class PresentarEquipos {
  const PresentarEquipos({
    required RepositorioDispositivo dispositivos,
    required Bitacora bitacora,
    required Reloj reloj,
    required GeneradorIdentificadores identificadores,
    required int versionDeLaBase,
    Duration plazo = const Duration(seconds: 10),
  })  : _dispositivos = dispositivos,
        _bitacora = bitacora,
        _reloj = reloj,
        _identificadores = identificadores,
        _versionDeLaBase = versionDeLaBase,
        _plazo = plazo;

  final RepositorioDispositivo _dispositivos;
  final Bitacora _bitacora;
  final Reloj _reloj;
  final GeneradorIdentificadores _identificadores;
  final int _versionDeLaBase;

  /// Lo que se espera cada mensaje del otro.
  final Duration _plazo;

  static final Uint8List _acepto = Uint8List.fromList(const <int>[1]);
  static final Uint8List _noAcepto = Uint8List.fromList(const <int>[0]);

  /// Cómo se presenta este equipo.
  Future<EquipoPresentado> propio({required String persona}) async {
    final Dispositivo? dispositivo = await _dispositivos.registrado();
    if (dispositivo == null) {
      throw const DispositivoNoRegistrado();
    }
    return EquipoPresentado(
      id: dispositivo.id,
      equipo: dispositivo.equipo.nombre,
      bloque: dispositivo.bloque,
      versionDeLaBase: _versionDeLaBase,
      persona: persona,
    );
  }

  /// Presenta a [propio] por [canal] y comprueba al otro.
  Future<ResultadoDePresentacion> hacer({
    required CanalSeguro canal,
    required EquipoPresentado propio,
    required bool empiezo,
    required String idUsuario,
  }) async {
    final EquipoPresentado otro;
    final ResultadoDePareja pareja;
    try {
      if (empiezo) {
        await canal.enviar(_escrito(propio));
      }
      otro = _leido(await _recibir(canal));
      if (!empiezo) {
        await canal.enviar(_escrito(propio));
      }
      pareja = await _acordar(canal, comprobarPareja(propio, otro));
    } on CanalCerrado {
      return const ConexionCortada();
    } on TimeoutException {
      return const ConexionCortada();
    } on PresentacionIlegible {
      return const ConexionCortada();
    }

    final String conQuien = '${otro.equipo}, donde estaba ${otro.persona}';
    switch (pareja) {
      case ParejaCompatible():
        await asentar(
            AsientoDeSincronizacion.equiposConectados, 'Conectado con $conQuien', idUsuario);
        return EquiposConectados(otro: otro, canal: canal);
      case final ParejaIncompatible motivo:
        await asentar(AsientoDeSincronizacion.parejaRechazada,
            'No se conectó con $conQuien: ${_porQue(motivo)}', idUsuario);
        return ParejaRechazada(otro: otro, motivo: motivo);
    }
  }

  /// Cada lado dice lo que resolvió y alcanza con que uno diga que no.
  Future<ResultadoDePareja> _acordar(CanalSeguro canal, ResultadoDePareja mia) async {
    if (mia is ParejaIncompatible) {
      try {
        await canal.enviar(_noAcepto);
        await _recibir(canal);
      } on CanalCerrado {
        return mia;
      } on TimeoutException {
        return mia;
      }
      return mia;
    }
    await canal.enviar(_acepto);
    final Uint8List suya = await _recibir(canal);
    return suya.length == 1 && suya.first == _acepto.first ? mia : const RechazadaPorElOtro();
  }

  Future<Uint8List> _recibir(CanalSeguro canal) => canal.recibir().timeout(_plazo);

  static Uint8List _escrito(EquipoPresentado equipo) =>
      Uint8List.fromList(utf8.encode(jsonEncode(<String, Object>{
        'id': equipo.id,
        'equipo': equipo.equipo,
        'desde': equipo.bloque.desde,
        'hasta': equipo.bloque.hasta,
        'version': equipo.versionDeLaBase,
        'persona': equipo.persona,
      })));

  /// Lo que sobre se ignora.
  static EquipoPresentado _leido(Uint8List bytes) {
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const PresentacionIlegible();
    }
    if (json
        case {
          'id': final String id,
          'equipo': final String equipo,
          'desde': final int desde,
          'hasta': final int hasta,
          'version': final int version,
          'persona': final String persona,
        }) {
      return EquipoPresentado.recibido(
        id: id,
        equipo: equipo,
        desde: desde,
        hasta: hasta,
        versionDeLaBase: version,
        persona: persona,
      );
    }
    throw const PresentacionIlegible();
  }

  static String _porQue(ParejaIncompatible motivo) => switch (motivo) {
        EsEsteMismoEquipo() => 'es este mismo equipo',
        MismoBloque() => 'los dos numeran en el mismo bloque',
        HayQueActualizarEste() => 'la aplicación de este equipo es más vieja',
        HayQueActualizarElOtro() => 'la aplicación del otro equipo es más vieja',
        RechazadaPorElOtro() => 'el otro equipo no aceptó',
      };

  Future<void> asentar(String tipo, String detalle, String idAutor) => _bitacora.asentar(
        AsientoBitacora(
          id: _identificadores.nuevo(),
          momento: _reloj.momentoActual,
          tipo: tipo,
          detalle: detalle,
          idAutor: idAutor,
        ),
      );
}
