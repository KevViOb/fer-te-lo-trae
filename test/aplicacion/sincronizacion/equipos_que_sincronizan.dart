import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:fertelotrae/nucleo/aplicacion/casos/copia_automatica.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/huella_sha256.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sincronizar_datos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/calculador_de_huella.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/trabajo_aparte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/equipo_presentado.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/huella.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../dobles.dart';
import '../emparejamiento_de_prueba.dart';
import '../equipo_de_prueba.dart';
import '../dobles_de_respaldos.dart';

/// Cómo se corta el canal en el mensaje elegido.
enum Corte {
  /// El que manda se entera de que no salió.
  alMandar,

  /// Al que manda le parece que salió, y no llega.
  enCamino,
}

/// El canal entero.
class Cable {
  Cable() {
    a = Extremo._(this, 0);
    b = Extremo._(this, 1);
    a._otro = b;
    b._otro = a;
  }

  late final Extremo a;
  late final Extremo b;

  /// Corta en el mensaje [cortarEn] (desde 1) que mande el lado [ladoQueCorta].
  int? cortarEn;
  int ladoQueCorta = 0;
  Corte corte = Corte.alMandar;

  /// Puede cambiar, repetir o tragarse lo que manda un lado.
  List<Uint8List> Function(int lado, Uint8List mensaje)? enElMedio;

  int masSinLeer = 0;

  void cortar() {
    a._seCerro();
    b._seCerro();
  }
}

class Extremo implements CanalSeguro {
  Extremo._(this._cable, this.lado);

  final Cable _cable;
  final int lado;
  late final Extremo _otro;
  final Queue<Uint8List> _llegados = Queue<Uint8List>();
  final Queue<Completer<Uint8List>> _esperando = Queue<Completer<Uint8List>>();
  final Completer<void> _cerrado = Completer<void>();

  /// Todo lo que se mandó por este lado.
  final List<Uint8List> mandados = <Uint8List>[];

  bool get estaCerrado => _cerrado.isCompleted;

  @override
  Future<void> enviar(Uint8List mensaje) async {
    if (mensaje.length > CanalSeguro.largoMaximo) {
      throw ArgumentError('Mensaje de ${mensaje.length} bytes');
    }
    if (estaCerrado) {
      throw const CanalCerrado();
    }
    final Uint8List copia = Uint8List.fromList(mensaje);
    mandados.add(copia);
    if (_cable.ladoQueCorta == lado && _cable.cortarEn == mandados.length) {
      _cable.cortar();
      if (_cable.corte == Corte.alMandar) {
        throw const CanalCerrado();
      }
      return;
    }
    for (final Uint8List llega in _cable.enElMedio?.call(lado, copia) ?? <Uint8List>[copia]) {
      _otro._entregar(llega);
    }
  }

  void _entregar(Uint8List mensaje) {
    if (estaCerrado) {
      return;
    }
    if (_esperando.isNotEmpty) {
      _esperando.removeFirst().complete(mensaje);
      return;
    }
    if (_llegados.length >= CanalSeguro.maximoSinLeer) {
      _cable.cortar();
      return;
    }
    _llegados.add(mensaje);
    if (_llegados.length > _cable.masSinLeer) {
      _cable.masSinLeer = _llegados.length;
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

  void _seCerro() {
    if (estaCerrado) {
      return;
    }
    _cerrado.complete();
    while (_esperando.isNotEmpty) {
      _esperando.removeFirst().completeError(const CanalCerrado());
    }
  }

  /// Como el verdadero.
  @override
  Future<void> cerrar() async {
    _llegados.clear();
    _seCerro();
    _otro._seCerro();
  }
}

/// Guarda en memoria, todo o nada, y comprueba lo que comprueba el de verdad.
class AlmacenEnMemoria implements AlmacenDeSincronizacion {
  AlmacenEnMemoria([Iterable<Registro> registros = const <Registro>[]])
      : guardado = ConjuntoDeRegistros.de(registros);

  ConjuntoDeRegistros guardado;

  /// A quiénes ya aprobó.
  final Set<String> conocidos = <String>{};

  /// Los asientos de la propia sincronización.
  final List<AsientoBitacora> asientos = <AsientoBitacora>[];

  int incorporaciones = 0;
  Object? falla;
  Future<void> Function()? antesDeFotografiar;
  Future<void> Function()? antesDeIncorporar;

  @override
  Future<ConjuntoDeRegistros> foto() async {
    await antesDeFotografiar?.call();
    return guardado;
  }

  @override
  Future<bool> conoce(String idDelEquipo) async => conocidos.contains(idDelEquipo);

  @override
  Future<void> incorporar(PlanDeFusion plan,
      {required List<AsientoBitacora> asientos, String? recordar}) async {
    await antesDeIncorporar?.call();
    final Object? error = falla;
    if (error != null) {
      throw error;
    }
    final List<Cambio<Registro>> cambios = <Cambio<Registro>>[
      ...plan.clientes,
      ...plan.cotizaciones,
      ...plan.ventas,
      ...plan.asientos,
    ];
    final Map<ClaveDeRegistro, Registro> todo = <ClaveDeRegistro, Registro>{
      for (final Registro registro in guardado.todos) registro.clave: registro,
    };
    for (final Cambio<Registro> cambio in cambios) {
      if (todo[cambio.despues.clave] != cambio.antes) {
        throw const LoPropioCambio();
      }
    }
    for (final Cambio<Registro> cambio in cambios) {
      todo[cambio.despues.clave] = cambio.despues;
    }
    guardado = ConjuntoDeRegistros.de(todo.values);
    this.asientos.addAll(asientos);
    if (recordar != null) {
      conocidos.add(recordar);
    }
    incorporaciones++;
  }

  String get huella => huellaDelConjunto(
      guardado.indice(const HuellaBarata().sha256), const HuellaBarata().sha256);
}

/// Para las pruebas que sincronizan cientos de veces con datos grandes.
class HuellaBarata implements CalculadorDeHuella {
  const HuellaBarata();

  @override
  List<int> sha256(List<int> bytes) {
    final Uint8List todos = bytes is Uint8List && bytes.offsetInBytes % 4 == 0
        ? bytes
        : Uint8List.fromList(bytes);
    int resumen = 0x811c9dc5 ^ todos.length;
    for (final int palabra in Uint32List.view(todos.buffer, todos.offsetInBytes, todos.length ~/ 4)) {
      resumen = ((resumen ^ palabra) * 0x01000193) & 0xffffffff;
    }
    for (int i = todos.length - todos.length % 4; i < todos.length; i++) {
      resumen = ((resumen ^ todos[i]) * 0x01000193) & 0xffffffff;
    }
    return <int>[for (int i = 0; i < 32; i++) (resumen >> (8 * (i % 4))) & 0xff];
  }
}

/// Hace la cuenta acá mismo.
class TrabajoAlMomento implements TrabajoAparte {
  const TrabajoAlMomento();

  @override
  Future<T> hacer<T>(T Function() trabajo) => Future<T>.sync(trabajo);
}

/// Un equipo del negocio con todo lo que necesita para sincronizar.
class Lado {
  Lado(this.cual, Iterable<Registro> registros,
      {DateTime? hora,
      Duration desfase = const Duration(hours: -6),
      Duration plazo = const Duration(seconds: 20),
      int topeDeRegistros = 500000,
      int topeDeBytes = 256 * 1024 * 1024,
      CalculadorDeHuella huella = const HuellaSha256(),
      TrabajoAparte aparte = const TrabajoAlMomento(),
      CopiaAutomatica? copia,
      bool conoceALosOtros = true,
      Duration paraAprobar = const Duration(seconds: 10),
      Future<Permiso> Function()? aprobar})
      : almacen = AlmacenEnMemoria(registros),
        reloj = RelojFijo(hora ?? momentoDePrueba),
        _aprobar = aprobar {
    if (conoceALosOtros) {
      almacen.conocidos.addAll(EquipoDelNegocio.values.map(instalacionDe));
    }
    caso = SincronizarDatos(
      almacen: almacen,
      huella: huella,
      reloj: reloj,
      identificadores: GeneradorConPrefijo(cual.name),
      fechaDe: MarcaDeTiempo.aFechaObligatoria,
      desfaseDe: (_) => desfase,
      aparte: aparte,
      copia: copia ?? sinCopiaAutomatica(),
      bitacora: bitacora,
      plazo: plazo,
      paraAprobar: paraAprobar,
      topeDeRegistros: topeDeRegistros,
      topeDeBytes: topeDeBytes,
    );
  }

  final EquipoDelNegocio cual;
  final AlmacenEnMemoria almacen;
  final RelojFijo reloj;
  late final SincronizarDatos caso;

  /// Lo que queda asentado aparte de guardar.
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();

  final Future<Permiso> Function()? _aprobar;

  /// Cuántas veces se pidió la contraseña.
  int pedidas = 0;

  Future<Permiso> aprobar() {
    pedidas++;
    return _aprobar?.call() ?? (throw StateError('No tenía que pedir la contraseña'));
  }

  static String instalacionDe(EquipoDelNegocio cual) => 'instalacion-${cual.name}';

  EquipoPresentado get presentado => EquipoPresentado(
        id: instalacionDe(cual),
        equipo: cual.nombre,
        bloque: cual.bloque,
        versionDeLaBase: 19,
        persona: cual == EquipoDelNegocio.computadora ? 'Rafael' : 'Gabriela',
      );
}

class GeneradorConPrefijo extends GeneradorEnSecuencia {
  GeneradorConPrefijo(this.prefijo);

  final String prefijo;

  @override
  String nuevo() => '$prefijo-${super.nuevo()}';
}

Future<PermisoSimple> permisoDeSincronizar(PersonaDelNegocio persona) async =>
    await permisoSimpleDe(persona) as PermisoSimple;

/// Arranca un lado sobre [canal].
Future<SincronizacionEnCurso> arrancar(Lado lado, CanalSeguro canal, Lado otro,
    {required bool empiezo, PersonaDelNegocio persona = PersonaDelNegocio.propietario}) async {
  return lado.caso.ejecutar(
    permiso: await permisoDeSincronizar(persona),
    idUsuario: persona.id,
    canal: canal,
    otro: otro.presentado,
    empiezo: empiezo,
    aprobar: lado.aprobar,
  );
}

/// Los dos a la vez; [a] es el que se conectó.
Future<(ResultadoDeSincronizacion, ResultadoDeSincronizacion)> sincronizar(Lado a, Lado b,
    {Cable? cable}) async {
  final Cable usado = cable ?? Cable();
  final SincronizacionEnCurso deA = await arrancar(a, usado.a, b, empiezo: true);
  final SincronizacionEnCurso deB = await arrancar(b, usado.b, a, empiezo: false);
  final List<ResultadoDeSincronizacion> finales =
      await Future.wait(<Future<ResultadoDeSincronizacion>>[deA.resultado, deB.resultado])
          .timeout(const Duration(seconds: 60));
  return (finales[0], finales[1]);
}
