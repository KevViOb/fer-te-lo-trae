import 'dart:convert';
import 'dart:typed_data';

import 'package:fertelotrae/nucleo/aplicacion/casos/copia_automatica.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/abridor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/estado_de_respaldos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/cierre_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/lector_de_la_base.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_dispositivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';

import 'dobles.dart';

ContenidoDeRespaldo contenidoFicticio({
  bool conAcceso = false,
  Map<String, List<Map<String, Object?>>>? tablas,
}) =>
    ContenidoDeRespaldo(
      esquema: 19,
      equipo: EquipoDelNegocio.computadora,
      tramo: EquipoDelNegocio.computadora.bloque,
      momento: DateTime.utc(2026, 12, 20, 18),
      conAcceso: conAcceso,
      tablas: tablas ??
          <String, List<Map<String, Object?>>>{
            'clientes': <Map<String, Object?>>[
              <String, Object?>{'id': 'uno'},
            ],
            'documentos': <Map<String, Object?>>[],
          },
    );

class DispositivoFijo implements RepositorioDispositivo {
  DispositivoFijo(this.equipo);

  final EquipoDelNegocio? equipo;

  @override
  Future<Dispositivo?> registrado() async =>
      equipo == null ? null : Dispositivo.recienInstalado(id: 'equipo', equipo: equipo!);

  @override
  Future<void> registrar(Dispositivo dispositivo, UnidadDeTrabajo uow) =>
      throw UnimplementedError();
}

class LectorFijo implements LectorDeLaBase {
  LectorFijo(this.pasos);

  final List<String> pasos;
  Object? fallo;
  bool? conAcceso;

  @override
  Future<ContenidoDeRespaldo> todo({required bool conAcceso}) async {
    pasos.add('contenido');
    this.conAcceso = conAcceso;
    if (fallo case final Object que) {
      throw que;
    }
    return contenidoFicticio(conAcceso: conAcceso);
  }
}

/// El «archivo» lleva la contraseña y un número.
class CierreFalso implements CierreDeRespaldo {
  CierreFalso(this.pasos);

  final List<String> pasos;
  final Map<String, ContenidoDeRespaldo> _cerrados = <String, ContenidoDeRespaldo>{};

  /// Lo que se devuelve al abrir en lugar de lo que se cerró.
  ContenidoDeRespaldo? alAbrirDevolver;
  RespaldoRechazado? alAbrirLanzar;
  RespaldoRechazado? alCerrarLanzar;

  @override
  Future<RespaldoCerrado> cerrar(ContenidoDeRespaldo contenido, String contrasena) async {
    pasos.add('cierre');
    if (alCerrarLanzar case final RespaldoRechazado rechazo) {
      throw rechazo;
    }
    final String clave = '$contrasena#${_cerrados.length}';
    _cerrados[clave] = contenido;
    final Uint8List archivo = Uint8List.fromList(utf8.encode(clave));
    try {
      return (archivo: archivo, leido: await abrir(archivo, contrasena));
    } on RespaldoRechazado {
      throw const RespaldoSinComprobar();
    }
  }

  @override
  Future<ContenidoDeRespaldo> abrir(Uint8List archivo, String contrasena) async {
    pasos.add('reapertura');
    final String clave = utf8.decode(archivo);
    if (alAbrirLanzar case final RespaldoRechazado rechazo) {
      throw rechazo;
    }
    if (!clave.startsWith('$contrasena#')) {
      throw const ContrasenaDeOtroRespaldo();
    }
    return alAbrirDevolver ?? _cerrados[clave]!;
  }
}

class GuardadorFalso implements GuardadorDeArchivo {
  GuardadorFalso(this.pasos);

  final List<String> pasos;
  ResultadoDeGuardado resultado = ResultadoDeGuardado.guardado;
  Object? fallo;
  Uint8List? bytes;
  String? nombre;

  /// Para que una prueba la detenga con el diálogo abierto.
  Future<void> Function()? antesDeGuardar;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    pasos.add('guardar');
    this.bytes = bytes;
    this.nombre = nombre;
    await antesDeGuardar?.call();
    if (fallo case final Object que) {
      throw que;
    }
    return resultado;
  }
}

class CopiasEnMemoria implements AlmacenDeCopias {
  final List<ContenidoDeRespaldo> guardadas = <ContenidoDeRespaldo>[];
  List<CopiaGuardada> lista = <CopiaGuardada>[];
  ContenidoDeRespaldo? alLeer;
  Object? falloAlGuardar;

  /// Para que una prueba la detenga a mitad.
  Future<void> Function()? antesDeGuardar;

  @override
  Future<void> guardar(ContenidoDeRespaldo contenido) async {
    await antesDeGuardar?.call();
    if (falloAlGuardar case final Object que) {
      throw que;
    }
    guardadas.add(contenido);
  }

  @override
  Future<List<CopiaGuardada>> listar() async => lista;

  Future<void> Function()? antesDeLeer;
  int lecturas = 0;

  @override
  Future<ContenidoDeRespaldo> leer(CopiaGuardada copia) async {
    lecturas++;
    await antesDeLeer?.call();
    return alLeer!;
  }
}

/// Para las pruebas de sincronizar a las que la copia no les importa.
CopiaAutomatica sinCopiaAutomatica() => CopiaAutomatica(
      dispositivos: DispositivoFijo(null),
      lector: LectorFijo(<String>[]),
      copias: CopiasEnMemoria(),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(DateTime.utc(2026)),
      identificadores: GeneradorEnSecuencia(),
    );

class AbridorFijo implements AbridorDeArchivo {
  Uint8List? bytes;

  @override
  Future<Uint8List?> abrir() async => bytes;
}

class RestauradorFalso implements RestauradorDeLaBase {
  bool vacia = true;
  final List<ContenidoDeRespaldo> puestos = <ContenidoDeRespaldo>[];

  @override
  Future<bool> estaVacia() async => vacia;

  @override
  Future<void> comprobar(ContenidoDeRespaldo contenido) async {}

  @override
  Future<void> ponerEnBaseVacia(ContenidoDeRespaldo contenido,
      {required AsientoBitacora asiento, required bool sinUsuarios}) async {
    vacia = false;
    puestos.add(contenido);
  }
}

class EstadoFijo implements EstadoDeRespaldos {
  bool pendiente = false;
  bool faltaElNumero = false;

  @override
  Future<ResumenDeRespaldos> resumen() async => ResumenDeRespaldos(
      ultimoSacado: null, avisoPendiente: pendiente, faltaElUltimoNumero: faltaElNumero);
}
