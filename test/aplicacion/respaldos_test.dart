import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/propietario_en_la_copia_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/copia_automatica.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/exportar_ventas.dart' show GuardadoFallido;
import 'package:fertelotrae/nucleo/aplicacion/casos/marcar_equipo_nuevo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/recuperar_base_danada.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/restaurar_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sacar_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/abridor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/base_apartada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'dobles.dart';
import 'dobles_de_respaldos.dart';

const String _clave = 'zapatos del 42';
final DateTime _ahora = DateTime.utc(2026, 12, 24, 16);
const List<int> _sal = <int>[1, 2, 3];

Future<List<int>> _hash() => DerivadorFalso()
    .derivar(contrasena: _clave, sal: _sal, parametros: PoliticaContrasena.vigentes);

class _Abridor implements AbridorDeArchivo {
  Uint8List? bytes;

  @override
  Future<Uint8List?> abrir() async => bytes;
}

class _Restaurador implements RestauradorDeLaBase {
  bool vacia = true;
  final List<(ContenidoDeRespaldo, AsientoBitacora)> puestos =
      <(ContenidoDeRespaldo, AsientoBitacora)>[];

  @override
  Future<bool> estaVacia() async => vacia;

  void Function(ContenidoDeRespaldo)? alComprobar;

  @override
  Future<void> comprobar(ContenidoDeRespaldo contenido) async => alComprobar?.call(contenido);

  @override
  Future<void> ponerEnBaseVacia(ContenidoDeRespaldo contenido,
          {required AsientoBitacora asiento, required bool sinUsuarios}) async =>
      puestos.add((contenido, asiento));
}

class _Recuperacion implements RecuperacionDeLaBase {
  final List<(ContenidoDeRespaldo, AsientoBitacora)> puestos =
      <(ContenidoDeRespaldo, AsientoBitacora)>[];
  int apartadas = 0;
  Future<void> Function()? alApartar;

  @override
  Future<void> reemplazarPor(ContenidoDeRespaldo contenido,
          {required AsientoBitacora asiento}) async =>
      puestos.add((contenido, asiento));

  @override
  Future<void> apartar() async {
    apartadas++;
    await alApartar?.call();
  }
}

void main() {
  late List<String> pasos;
  late BitacoraEnMemoria bitacora;
  late RepositorioUsuariosEnMemoria usuarios;
  late RelojFijo reloj;
  late LectorFijo lector;
  late CierreFalso cierre;
  late GuardadorFalso guardador;
  late Usuario rafael;
  late _Restaurador ensayo;

  setUp(() async {
    pasos = <String>[];
    bitacora = BitacoraEnMemoria();
    rafael = Usuario(
      id: 'id-rafael',
      nombre: 'rafael',
      rol: Rol.propietario,
      credencial: Credencial(
          parametros: PoliticaContrasena.vigentes, sal: _sal, hash: await _hash()),
    );
    usuarios = RepositorioUsuariosEnMemoria(<Usuario>[rafael]);
    reloj = RelojFijo(_ahora);
    lector = LectorFijo(pasos);
    cierre = CierreFalso(pasos);
    guardador = GuardadorFalso(pasos);
    ensayo = _Restaurador();
  });

  ControlDeAcceso control() => ControlDeAcceso(
        repositorioUsuarios: usuarios,
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
        bitacora: bitacora,
        reloj: reloj,
        identificadores: GeneradorEnSecuencia(100),
        autenticacion: Autenticacion(DerivadorFalso()),
      );

  Future<PermisoSensible> permiso(Accion accion) async => await control().autorizar(
        const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
        accion,
        pedirContrasenaDelPropietario: () async => _clave,
      ) as PermisoSensible;

  SacarRespaldo sacar() => SacarRespaldo(
        usuarios: usuarios,
        autenticacion: Autenticacion(DerivadorFalso()),
        lector: lector,
        cierre: cierre,
        restaurador: ensayo,
        guardador: guardador,
        bitacora: bitacora,
        reloj: reloj,
        identificadores: GeneradorEnSecuencia(),
      );

  Future<ResultadoDeGuardado> sacarCon(String contrasena) async {
    final PermisoSensible dado = await permiso(Accion.exportarRespaldo);
    bitacora.asientos.clear();
    return sacar().ejecutar(permiso: dado, idUsuario: 'id-rafael', contrasena: contrasena);
  }

  List<String> tipos() => bitacora.asientos.map((AsientoBitacora a) => a.tipo).toList();

  group('sacar un respaldo', () {
    test('contenido sin usuarios, cierre, reapertura, asiento y recién entonces guardar',
        () async {
      int asientosAlGuardar = -1;
      final PermisoSensible dado = await permiso(Accion.exportarRespaldo);
      bitacora.asientos.clear();
      final GuardadorFalso espia = _GuardadorEspia(pasos, () => asientosAlGuardar = bitacora.asientos.length);
      guardador = espia;

      final ResultadoDeGuardado fin = await sacar()
          .ejecutar(permiso: dado, idUsuario: 'id-rafael', contrasena: _clave);

      expect(fin, ResultadoDeGuardado.guardado);
      expect(pasos, <String>['contenido', 'cierre', 'reapertura', 'guardar']);
      expect(asientosAlGuardar, 1);
      expect(lector.conAcceso, isFalse);
      expect(tipos(), <String>['respaldo.sacado', 'respaldo.guardado']);
      expect(bitacora.asientos.first.detalle, 'Se preparó un respaldo de la información');
      expect(bitacora.asientos.map((AsientoBitacora a) => a.idAutor), everyElement('id-rafael'));
      expect(espia.nombre, endsWith('.respaldo'));
    });

    test('antes de asentar y guardar se comprueba que lo leído del archivo se pueda restaurar',
        () async {
      final ContenidoDeRespaldo delArchivo = contenidoFicticio();
      cierre.alAbrirDevolver = delArchivo;
      ContenidoDeRespaldo? comprobado;
      int asientos = -1;
      ensayo.alComprobar = (ContenidoDeRespaldo c) {
        comprobado = c;
        asientos = bitacora.asientos.length;
        pasos.add('comprobar');
      };

      await sacarCon(_clave);

      expect(comprobado, same(delArchivo));
      expect(asientos, 0);
      expect(pasos, <String>['contenido', 'cierre', 'reapertura', 'comprobar', 'guardar']);
    });

    for (final (String, Exception) caso in <(String, Exception)>[
      ('no se sostiene', const RespaldoDanado()),
      ('no se pudo comprobar', const RestauracionSinTerminar()),
    ]) {
      test('si ${caso.$1}, no se entrega ni se asienta', () async {
        ensayo.alComprobar = (_) => throw caso.$2;

        await expectLater(sacarCon(_clave), throwsA(isA<RespaldoSinComprobar>()));

        expect(pasos, isNot(contains('guardar')));
        expect(bitacora.asientos, isEmpty);
      });
    }

    test('el nombre dice el día y la hora de acá', () {
      expect(SacarRespaldo.nombreDelArchivo(DateTime(2026, 3, 5, 7, 9)),
          'respaldo-fertelotrae-2026-03-05-0709.respaldo');
    });

    test('con otra contraseña no lee nada, no cierra y no guarda', () async {
      await expectLater(sacarCon('otra'), throwsA(isA<ContrasenaNoVerificada>()));

      expect(pasos, isEmpty);
      expect(bitacora.asientos, isEmpty);
    });

    test('con el permiso de otra acción o de otra persona no hace nada', () async {
      final PermisoSensible deRestaurar = await permiso(Accion.restaurarRespaldo);
      final PermisoSensible deExportar = await permiso(Accion.exportarRespaldo);
      bitacora.asientos.clear();

      await expectLater(
          sacar().ejecutar(permiso: deRestaurar, idUsuario: 'id-rafael', contrasena: _clave),
          throwsA(isA<PermisoInvalido>()));
      await expectLater(
          sacar().ejecutar(permiso: deExportar, idUsuario: 'otro', contrasena: _clave),
          throwsA(isA<PermisoInvalido>()));
      expect(pasos, isEmpty);
    });

    test('si al reabrirlo no trae las mismas filas, no se entrega ni se asienta', () async {
      cierre.alAbrirDevolver = contenidoFicticio(tablas: <String, List<Map<String, Object?>>>{
        'clientes': <Map<String, Object?>>[],
        'documentos': <Map<String, Object?>>[],
      });

      await expectLater(sacarCon(_clave), throwsA(isA<RespaldoSinComprobar>()));
      expect(guardador.bytes, isNull);
      expect(bitacora.asientos, isEmpty);
    });

    test('si no se puede reabrir, tampoco', () async {
      cierre.alAbrirLanzar = const RespaldoDanado();

      await expectLater(sacarCon(_clave), throwsA(isA<RespaldoSinComprobar>()));
      expect(guardador.bytes, isNull);
    });

    test('si la bitácora no escribe, el archivo no sale', () async {
      final PermisoSensible dado = await permiso(Accion.exportarRespaldo);
      bitacora.falla = true;

      await expectLater(
          sacar().ejecutar(permiso: dado, idUsuario: 'id-rafael', contrasena: _clave),
          throwsA(isA<StateError>()));
      expect(guardador.bytes, isNull);
    });

    test('con el archivo ya guardado, que no se pueda asentar no es un fallo de guardado', () async {
      final PermisoSensible dado = await permiso(Accion.exportarRespaldo);
      bitacora.asientos.clear();
      guardador = _GuardadorEspia(pasos, () => bitacora.falla = true);

      expect(
          await sacar().ejecutar(permiso: dado, idUsuario: 'id-rafael', contrasena: _clave),
          ResultadoDeGuardado.guardado);
      expect(tipos(), <String>['respaldo.sacado']);
    });

    test('cancelado queda asentado', () async {
      guardador.resultado = ResultadoDeGuardado.cancelado;

      expect(await sacarCon(_clave), ResultadoDeGuardado.cancelado);
      expect(tipos(), <String>['respaldo.sacado', 'respaldo.sin_guardar']);
    });

    test('fallido queda asentado, sin la ruta del fallo', () async {
      guardador.fallo = Exception(r'C:\Users\alguien\no hay espacio');

      await expectLater(sacarCon(_clave), throwsA(isA<GuardadoFallido>()));

      expect(tipos(), <String>['respaldo.sacado', 'respaldo.sin_guardar']);
      for (final AsientoBitacora a in bitacora.asientos) {
        expect('${a.detalle} ${a.valorAnterior} ${a.valorNuevo}',
            isNot(anyOf(contains('alguien'), contains(_clave))));
      }
    });
  });

  group('la colaboradora no puede, y queda asentado', () {
    for (final Accion accion in <Accion>[Accion.exportarRespaldo, Accion.restaurarRespaldo]) {
      test(accion.name, () async {
        final Permiso dado = await control().autorizar(
          const Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora),
          accion,
          pedirContrasenaDelPropietario: () async => _clave,
        );

        expect(dado, isA<Denegado>());
        expect(tipos(), <String>['acceso.denegado']);
      });
    }
  });

  test('en la aplicación, al quinto intento hay espera', () async {
    Future<Permiso> con(String clave) => control().autorizar(
          const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
          Accion.exportarRespaldo,
          pedirContrasenaDelPropietario: () async => clave,
        );
    for (int i = 0; i < 5; i++) {
      await con('otra');
    }

    expect(await con(_clave), isA<Denegado>());
  });

  group('restaurar', () {
    late _Abridor abridor;
    late _Restaurador restaurador;

    setUp(() {
      abridor = _Abridor();
      restaurador = _Restaurador();
    });

    RestaurarRespaldo caso() => RestaurarRespaldo(
          abridor: abridor,
          cierre: cierre,
          restaurador: restaurador,
          usuarios: usuarios,
          reloj: reloj,
          identificadores: GeneradorEnSecuencia(),
        );

    test('sin usuarios no pide permiso, y el asiento dice de qué día y equipo es', () async {
      usuarios = RepositorioUsuariosEnMemoria();
      final ContenidoDeRespaldo contenido = contenidoFicticio();

      await caso().enEquipoNuevo(contenido);

      final (ContenidoDeRespaldo puesto, AsientoBitacora asiento) = restaurador.puestos.single;
      expect(puesto, same(contenido));
      expect(asiento.tipo, 'respaldo.restaurado');
      expect(asiento.idAutor, isNull);
      expect(asiento.momento, _ahora);
      expect(asiento.detalle, 'Se restauró un respaldo del 20/12/2026, de Computadora');
    });

    test('se comprueba al ejecutar: con un usuario creado después de armarlo, no', () async {
      usuarios = RepositorioUsuariosEnMemoria();
      final RestaurarRespaldo restaurar = caso();
      await EjecutorDeTransacciones(MotorEnMemoria())
          .en((UnidadDeTrabajo uow) => usuarios.crear(rafael, uow));

      await expectLater(
          restaurar.enEquipoNuevo(contenidoFicticio()), throwsA(isA<HayUsuarios>()));
      expect(restaurador.puestos, isEmpty);
    });

    test('con usuarios, con el permiso de restaurar y no con otro', () async {
      final PermisoSensible deSacar = await permiso(Accion.exportarRespaldo);
      final PermisoSensible dado = await permiso(Accion.restaurarRespaldo);

      await expectLater(
          caso().conPermiso(contenidoFicticio(), permiso: deSacar, idUsuario: 'id-rafael'),
          throwsA(isA<PermisoInvalido>()));
      expect(restaurador.puestos, isEmpty);

      await caso().conPermiso(contenidoFicticio(), permiso: dado, idUsuario: 'id-rafael');
      expect(restaurador.puestos.single.$2.idAutor, 'id-rafael');
    });

    test('elegir, abrir y saber si está vacío pasan por los puertos', () async {
      expect(await caso().elegirArchivo(), isNull);
      restaurador.vacia = false;
      expect(await caso().estaVacio(), isFalse);

      final Uint8List archivo = (await cierre.cerrar(contenidoFicticio(), _clave)).archivo;
      expect((await caso().abrir(archivo, _clave)).momento, DateTime.utc(2026, 12, 20, 18));
      await expectLater(
          caso().abrir(archivo, 'otra'), throwsA(isA<ContrasenaDeOtroRespaldo>()));
    });
  });

  group('la copia automática', () {
    late CopiasEnMemoria copias;

    setUp(() => copias = CopiasEnMemoria());

    CopiaAutomatica caso(EquipoDelNegocio? equipo) => CopiaAutomatica(
          dispositivos: DispositivoFijo(equipo),
          lector: lector,
          copias: copias,
          bitacora: bitacora,
          reloj: reloj,
          identificadores: GeneradorEnSecuencia(),
        );

    test('en la computadora guarda todo, con los usuarios', () async {
      expect(await caso(EquipoDelNegocio.computadora).ejecutar(idUsuario: 'id-gabriela'),
          CopiaDeSincronizacion.guardada);
      expect(copias.guardadas.single.conAcceso, isTrue);
      expect(bitacora.asientos, isEmpty);
    });

    test('en un teléfono no lee ni guarda nada', () async {
      for (final EquipoDelNegocio? equipo in <EquipoDelNegocio?>[
        EquipoDelNegocio.celularRafael,
        EquipoDelNegocio.celularGabriela,
        null,
      ]) {
        expect(await caso(equipo).ejecutar(idUsuario: 'id-rafael'),
            CopiaDeSincronizacion.noCorresponde);
      }
      expect(pasos, isEmpty);
      expect(copias.guardadas, isEmpty);
    });

    test('si falla no lanza, y queda asentado sin el texto del fallo', () async {
      copias.falloAlGuardar = const CopiaSinGuardar();

      expect(await caso(EquipoDelNegocio.computadora).ejecutar(idUsuario: 'id-gabriela'),
          CopiaDeSincronizacion.fallida);
      expect(tipos(), <String>['respaldo.copia_fallida']);
      expect(bitacora.asientos.single.idAutor, 'id-gabriela');

      bitacora.falla = true;
      lector.fallo = StateError('la base no contesta');
      expect(await caso(EquipoDelNegocio.computadora).ejecutar(idUsuario: 'id-gabriela'),
          CopiaDeSincronizacion.fallida);
    });
  });

  group('recuperar una base dañada', () {
    late CopiasEnMemoria copias;
    late _Recuperacion recuperacion;
    late RecuperarBaseDanada caso;

    Future<ContenidoDeRespaldo> conDueno() async => contenidoFicticio(
          conAcceso: true,
          tablas: <String, List<Map<String, Object?>>>{
            'usuarios': <Map<String, Object?>>[
              <String, Object?>{'id': 'id-otra', 'rol': 'colaboradora'},
              <String, Object?>{
                'id': 'id-rafael',
                'nombre': 'rafael',
                'rol': 'propietario',
                'algoritmo': PoliticaContrasena.vigentes.algoritmo,
                'iteraciones': PoliticaContrasena.vigentes.iteraciones,
                'sal': Uint8List.fromList(_sal),
                'hash': Uint8List.fromList(await _hash()),
              },
            ],
          },
        );

    CopiaGuardada copia(String id, {int? esquema = 19}) => CopiaGuardada(
        id: id, momento: _ahora, equipo: EquipoDelNegocio.computadora, esquema: esquema);

    setUp(() async {
      copias = CopiasEnMemoria()..alLeer = await conDueno();
      recuperacion = _Recuperacion();
      caso = RecuperarBaseDanada(
        copias: copias,
        recuperacion: recuperacion,
        propietario: const PropietarioEnLaCopiaSqlite(),
        autenticacion: Autenticacion(DerivadorFalso()),
        reloj: reloj,
        identificadores: GeneradorEnSecuencia(),
      );
    });

    test('lista con las que no se dejan leer al final', () async {
      copias.lista = <CopiaGuardada>[copia('a', esquema: null), copia('b'), copia('c')];

      expect((await caso.copias()).map((CopiaGuardada c) => c.id), <String>['b', 'c', 'a']);
    });

    test('con la contraseña del propietario de la copia, la pone y asienta', () async {
      await caso.usarCopia(copia('a'), _clave);

      final (ContenidoDeRespaldo puesto, AsientoBitacora asiento) = recuperacion.puestos.single;
      expect(puesto, same(copias.alLeer));
      expect(asiento.tipo, 'respaldo.base_recuperada');
      expect(asiento.idAutor, 'id-rafael');
      expect(asiento.detalle, 'Se recuperó la información con la copia del 20/12/2026');
    });

    test('la espera crece como al entrar, y vale también para la correcta', () async {
      Future<void> con(String clave) => caso.usarCopia(copia('a'), clave);
      for (int i = 0; i < 5; i++) {
        await expectLater(con('otra'), throwsA(isA<ContrasenaDeLaCopiaIncorrecta>()));
      }

      await expectLater(
          con(_clave),
          throwsA(isA<EsperaPorIntentos>().having((EsperaPorIntentos e) => e.hasta, 'hasta',
              _ahora.add(const Duration(seconds: 30)))));
      expect(recuperacion.puestos, isEmpty);

      reloj.ahora = _ahora.add(const Duration(seconds: 31));
      await expectLater(con('otra'), throwsA(isA<ContrasenaDeLaCopiaIncorrecta>()));
      await expectLater(
          con(_clave),
          throwsA(isA<EsperaPorIntentos>().having((EsperaPorIntentos e) => e.hasta, 'hasta',
              _ahora.add(const Duration(seconds: 91)))));

      reloj.ahora = _ahora.add(const Duration(seconds: 92));
      await con(_clave);
      expect(recuperacion.puestos, hasLength(1));

      await expectLater(con('otra'), throwsA(isA<ContrasenaDeLaCopiaIncorrecta>()));
      await con(_clave);
    });

    test('una copia sin propietario, o con una fila rota, no se usa', () async {
      for (final List<Map<String, Object?>> filas in <List<Map<String, Object?>>>[
        <Map<String, Object?>>[],
        <Map<String, Object?>>[
          <String, Object?>{'rol': 'propietario', 'id': 7},
        ],
      ]) {
        copias.alLeer = contenidoFicticio(
            conAcceso: true,
            tablas: <String, List<Map<String, Object?>>>{'usuarios': filas});

        await expectLater(
            caso.usarCopia(copia('a'), _clave), throwsA(isA<CopiaSinPropietario>()));
      }
      expect(recuperacion.puestos, isEmpty);
    });

    test('con una en curso, otra se rechaza sin probar la contraseña', () async {
      final Completer<void> soltar = Completer<void>();
      copias.antesDeLeer = () => soltar.future;
      final Future<void> primera = caso.usarCopia(copia('a'), _clave);

      await expectLater(
          caso.usarCopia(copia('a'), 'otra'), throwsA(isA<RecuperacionEnCurso>()));
      await expectLater(caso.apartar(), throwsA(isA<RecuperacionEnCurso>()));
      expect(copias.lecturas, 1);
      expect(recuperacion.apartadas, 0);

      soltar.complete();
      await primera;
      expect(recuperacion.puestos, hasLength(1));
    });

    test('mientras aparta tampoco se prueba una contraseña, y al terminar, mal o bien, se libera',
        () async {
      final Completer<void> soltar = Completer<void>();
      recuperacion.alApartar = () => soltar.future;
      final Future<void> apartando = caso.apartar();

      await expectLater(
          caso.usarCopia(copia('a'), _clave), throwsA(isA<RecuperacionEnCurso>()));
      expect(copias.lecturas, 0);

      soltar.completeError(StateError('no se pudo'));
      await expectLater(apartando, throwsStateError);
      await expectLater(
          caso.usarCopia(copia('a'), 'otra'), throwsA(isA<ContrasenaDeLaCopiaIncorrecta>()));
      await caso.usarCopia(copia('a'), _clave);
    });

    test('apartar la dañada no pide nada', () async {
      await caso.apartar();

      expect(recuperacion.apartadas, 1);
    });
  });

  test('marcar el equipo como nuevo: solo con el permiso, y queda asentado', () async {
    final MarcarEquipoNuevo caso = MarcarEquipoNuevo(
        bitacora: bitacora, reloj: reloj, identificadores: GeneradorEnSecuencia());
    final PermisoSensible deSacar = await permiso(Accion.exportarRespaldo);
    final PermisoSensible dado = await permiso(Accion.restaurarRespaldo);
    bitacora.asientos.clear();

    await expectLater(caso.ejecutar(permiso: deSacar, idUsuario: 'id-rafael'),
        throwsA(isA<PermisoInvalido>()));
    expect(bitacora.asientos, isEmpty);

    await caso.ejecutar(permiso: dado, idUsuario: 'id-rafael');
    expect(tipos(), <String>['instalacion.equipo_nuevo']);
  });
}

class _GuardadorEspia extends GuardadorFalso {
  _GuardadorEspia(super.pasos, this.alGuardar);

  final void Function() alGuardar;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) {
    alGuardar();
    return super.guardar(bytes, nombre);
  }
}
