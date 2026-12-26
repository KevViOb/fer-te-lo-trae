/// Dos equipos sobre SQLite que se emparejan y se sincronizan como en la aplicación.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/almacen_de_sincronizacion_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/reloj_del_sistema.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/huella_sha256.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/red_local.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/trabajo_en_otro_hilo.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/transporte_por_red_local.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/conectar_con_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/esperar_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/presentar_equipos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sincronizar_datos.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../adaptadores/sincronizacion/red_de_prueba.dart';
import '../aplicacion/emparejamiento_de_prueba.dart';
import '../aplicacion/equipo_de_prueba.dart' show permisoDe;
import 'equipo_sqlite.dart';
import '../aplicacion/dobles_de_respaldos.dart';

/// Empareja con un código y pasa los datos.
Future<(ResultadoDeSincronizacion, ResultadoDeSincronizacion)> sincronizarPorLaRed(
    EquipoSqlite uno, EquipoSqlite otro,
    {List<EquipoSqlite>? aprobaron, EquipoSqlite? noAprueba}) async {
  const RelojDelSistema reloj = RelojDelSistema();
  const DerivadorPbkdf2 derivador = DerivadorPbkdf2();
  final PermisoSimple permiso =
      await permisoSimpleDe(PersonaDelNegocio.propietario) as PermisoSimple;
  final String idUsuario = PersonaDelNegocio.propietario.id;
  final int puerto = await puertoLibre();

  PresentarEquipos presentar(EquipoSqlite equipo) => PresentarEquipos(
        dispositivos: RepositorioDispositivoSqlite(equipo.db),
        bitacora: BitacoraSqlite(equipo.db),
        reloj: reloj,
        identificadores: equipo.ids,
        versionDeLaBase: Esquema.version,
      );

  TransportePorRedLocal red(String propia) => TransportePorRedLocal(
        derivador: derivador,
        generarAzar: azarDePrueba(puerto + propia.hashCode),
        red: RedDePrueba(propia, pregunta: const <String>[equipoA]),
        tiempos: const TiemposDeRed(),
        puerto: puerto,
        puertoDeBusqueda: puerto,
      );

  SincronizarDatos sincronizar(EquipoSqlite equipo) => SincronizarDatos(
        almacen: AlmacenDeSincronizacionSqlite(equipo.db, identificadores: equipo.ids),
        huella: const HuellaSha256(),
        reloj: reloj,
        identificadores: equipo.ids,
        fechaDe: MarcaDeTiempo.aFechaObligatoria,
        aparte: const TrabajoEnOtroHilo(),
        copia: sinCopiaAutomatica(),
        bitacora: BitacoraSqlite(equipo.db),
      );

  final EsperaDeEquipo espera = EsperarEquipo(
    transporte: red(equipoA),
    presentar: presentar(uno),
    reloj: reloj,
    generarAzar: azarDePrueba(puerto),
  ).ejecutar(permiso: permiso, idUsuario: idUsuario, nombre: 'Rafael');
  addTearDown(espera.cerrar);
  expect(await espera.lista, isTrue);
  final IntentoDeConexion intento =
      ConectarConEquipo(transporte: red(equipoB), presentar: presentar(otro)).ejecutar(
    permiso: permiso,
    idUsuario: idUsuario,
    nombre: 'Gabriela',
    codigo: espera.codigo!.presentado,
    direccion: '$equipoA:$puerto',
  );
  addTearDown(intento.cerrar);
  final EquiposConectados enElOtro = await intento.resultado as EquiposConectados;
  final EquiposConectados enUno = await espera.resultado as EquiposConectados;

  Future<Permiso> aprobar(EquipoSqlite cual) async {
    if (identical(cual, noAprueba)) {
      return const Denegado('La contraseña no es correcta');
    }
    aprobaron?.add(cual);
    return permisoDe(Accion.aprobarEquipo);
  }

  final SincronizacionEnCurso delOtro = sincronizar(otro).ejecutar(
      permiso: permiso,
      idUsuario: idUsuario,
      canal: enElOtro.canal,
      otro: enElOtro.otro,
      empiezo: true,
      aprobar: () => aprobar(otro));
  final SincronizacionEnCurso deUno = sincronizar(uno).ejecutar(
      permiso: permiso,
      idUsuario: idUsuario,
      canal: enUno.canal,
      otro: enUno.otro,
      empiezo: false,
      aprobar: () => aprobar(uno));
  final List<ResultadoDeSincronizacion> fines =
      await Future.wait(<Future<ResultadoDeSincronizacion>>[deUno.resultado, delOtro.resultado]);
  await intento.cerrar();
  await espera.cerrar();
  return (fines[0], fines[1]);
}
