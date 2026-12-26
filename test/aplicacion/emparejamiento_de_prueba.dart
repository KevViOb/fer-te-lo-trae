import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/direccion_de_equipo.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/codigo_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';
import 'equipo_de_prueba.dart';

/// Un lado de un canal.
class CanalEnMemoria implements CanalSeguro {
  CanalEnMemoria._();

  static (CanalEnMemoria, CanalEnMemoria) par() {
    final CanalEnMemoria uno = CanalEnMemoria._();
    final CanalEnMemoria otro = CanalEnMemoria._();
    uno._otro = otro;
    otro._otro = uno;
    return (uno, otro);
  }

  late final CanalEnMemoria _otro;
  final Queue<Uint8List> _llegados = Queue<Uint8List>();
  final Queue<Completer<Uint8List>> _esperando = Queue<Completer<Uint8List>>();
  final Completer<void> _cerrado = Completer<void>();

  /// Todo lo que se mandó por este lado.
  final List<Uint8List> mandados = <Uint8List>[];

  bool get estaCerrado => _cerrado.isCompleted;

  @override
  Future<void> enviar(Uint8List mensaje) async {
    if (estaCerrado) {
      throw const CanalCerrado();
    }
    mandados.add(mensaje);
    if (_otro._esperando.isEmpty) {
      _otro._llegados.add(mensaje);
    } else {
      _otro._esperando.removeFirst().complete(mensaje);
    }
  }

  @override
  Future<Uint8List> recibir() {
    if (_llegados.isNotEmpty) {
      return Future<Uint8List>.value(_llegados.removeFirst());
    }
    if (estaCerrado) {
      return Future<Uint8List>.error(const CanalCerrado());
    }
    final Completer<Uint8List> espera = Completer<Uint8List>();
    _esperando.add(espera);
    return espera.future;
  }

  @override
  Future<void> get cerrado => _cerrado.future;

  @override
  Future<void> cerrar() async {
    for (final CanalEnMemoria lado in <CanalEnMemoria>[this, _otro]) {
      if (!lado.estaCerrado) {
        lado._cerrado.complete();
        while (lado._esperando.isNotEmpty) {
          lado._esperando.removeFirst().completeError(const CanalCerrado());
        }
      }
    }
  }
}

/// Anota lo que se le pide y deja que la prueba decida qué pasa.
class TransporteDePrueba implements TransporteSincronizacion, EsperaEnLaRed, ConexionEnCurso {
  bool conRed = true;
  bool sinPuerto = false;

  /// Si está, abrir la espera se queda hasta que se complete.
  Completer<void>? demora;

  CodigoDeEmparejamiento? codigo;
  DireccionDeEquipo? direccion;
  PorteroDeLaEspera? portero;
  bool escuchando = false;
  int vecesQueSeLlamo = 0;
  int cancelaciones = 0;
  Completer<CanalSeguro> _canal = Completer<CanalSeguro>();

  void llego(CanalSeguro canal) => _canal.complete(canal);
  void fallo(FalloDeConexion fallo) => _canal.completeError(fallo);

  @override
  Future<bool> hayRed() async => conRed;

  @override
  Future<EsperaEnLaRed> esperar({
    required CodigoDeEmparejamiento codigo,
    required PorteroDeLaEspera portero,
  }) async {
    vecesQueSeLlamo++;
    if (sinPuerto) {
      throw const NoSePudoEscuchar();
    }
    this.codigo = codigo;
    this.portero = portero;
    await demora?.future;
    escuchando = true;
    return this;
  }

  @override
  List<String> get direcciones => const <String>['192.168.1.20'];

  @override
  Future<void> cerrar() async => escuchando = false;

  @override
  ConexionEnCurso conectar({
    required CodigoDeEmparejamiento codigo,
    DireccionDeEquipo? direccion,
  }) {
    vecesQueSeLlamo++;
    this.codigo = codigo;
    this.direccion = direccion;
    _canal = Completer<CanalSeguro>();
    _canal.future.ignore();
    return this;
  }

  @override
  Future<CanalSeguro> get canal => _canal.future;

  @override
  Future<void> cancelar() async {
    cancelaciones++;
    if (!_canal.isCompleted) {
      _canal.completeError(const ConexionCancelada());
    }
  }
}

class DispositivoEnMemoria implements RepositorioDispositivo {
  DispositivoEnMemoria(this.actual);

  Dispositivo? actual;

  @override
  Future<Dispositivo?> registrado() async => actual;

  @override
  Future<void> registrar(Dispositivo dispositivo, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no registra equipos');
}

/// El permiso de [accion] para [persona], sacado del control de acceso de verdad.
Future<Permiso> permisoSimpleDe(PersonaDelNegocio persona,
        [Accion accion = Accion.sincronizarDispositivos]) =>
    ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.negado),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(momentoDePrueba),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(Sesion(idUsuario: persona.id, nombre: 'quien sea', rol: persona.rol), accion);
