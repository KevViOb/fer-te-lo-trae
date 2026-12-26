library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/apertura_de_la_base.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/base_apartada.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/restaurador_de_la_base.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../aplicacion/dobles.dart';
import 'base_sembrada.dart';

/// Mirar la base falla con [error] las primeras [veces].
class _NoDejaMirar implements DatabaseFactory {
  _NoDejaMirar(this.error, {this.veces = 1000});

  final Object error;
  int veces;

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) async =>
      (options?.readOnly ?? false) && veces-- > 0
          ? throw error
          : databaseFactoryFfi.openDatabase(path, options: options);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Fallo extends DatabaseException {
  _Fallo(this.codigo) : super('fallo');

  final int codigo;

  @override
  Object? get result => null;

  @override
  int? getResultCode() => codigo;
}

void main() {
  late String carpeta;
  late String ruta;
  late ContenidoDeRespaldo copia;
  late Tablas eran;

  setUpAll(() async {
    sqfliteFfiInit();
    final Database db = await abrirEn(inMemoryDatabasePath);
    await sembrar(db);
    eran = await todoLoQueHay(db);
    copia = await contenidoDe(db, conAcceso: true);
  });

  setUp(() {
    carpeta = carpetaTemporal().path;
    ruta = '$carpeta/fertelotrae.db';
  });

  RecuperacionDeLaBaseSqlite recuperacion() => RecuperacionDeLaBaseSqlite(
      ruta: ruta, fabrica: databaseFactoryFfi, reloj: RelojFijo(unDia));

  List<String> archivos() => <String>[
        for (final FileSystemEntity uno in Directory(carpeta).listSync())
          uno.path.split(RegExp(r'[/\\]')).last,
      ]..sort();

  Future<ResultadoDeApertura> abrir() async {
    final ResultadoDeApertura resultado = await abrirLaBase(
      ruta: ruta,
      fabrica: databaseFactoryFfi,
      copias: CopiasEnCarpeta(Directory('$carpeta/respaldos')),
      reloj: RelojFijo(unDia),
    );
    if (resultado is BaseAbierta) {
      addTearDown(resultado.db.close);
    }
    return resultado;
  }

  void danar() {
    File(ruta).writeAsStringSync('dañada');
    File('$ruta-journal').writeAsStringSync('su diario');
  }

  Future<void> esLaDeLaCopia() async {
    final Database db = (await abrir() as BaseAbierta).db;
    final Tablas quedo = await todoLoQueHay(db);
    expect(quedo.remove('bitacora'), <Object?>[
      ...eran['bitacora']!,
      isA<Fila>()
          .having((Fila f) => f['id'], 'id', 'asiento-final')
          .having((Fila f) => f['equipo'], 'equipo', 'computadora'),
    ]);

    expect(quedo.remove('secuencias')!.last,
        <String, Object?>{'serie': 'cliente', 'ultimo_asignado': 8101});
    expect(quedo.remove('modo_soporte'), isEmpty, reason: 'caso borde de la historia');
    expect(quedo.remove('ingreso'), isEmpty, reason: 'caso borde de la historia');
    expect(quedo.remove('equipos_conocidos'), isEmpty, reason: 'decisión');
    expect(quedo, loQueSale(eran)..remove('bitacora')..remove('secuencias'));
    await db.close();
  }

  test('vuelve todo: equipo, numeración y usuarios. La dañada queda apartada, con su diario', () async {
    danar();
    await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());

    expect(archivos(), <String>[
      'fertelotrae-danada-20261224T183015123Z.db',
      'fertelotrae-danada-20261224T183015123Z.db-journal',
      'fertelotrae.db',
    ]);
    expect(File('$carpeta/fertelotrae-danada-20261224T183015123Z.db').readAsStringSync(), 'dañada');
    expect(File('$carpeta/fertelotrae-danada-20261224T183015123Z.db-journal').readAsStringSync(),
        'su diario');
    await esLaDeLaCopia();
  });

  test('si no hay base que apartar, la pone igual', () async {
    await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
    expect(archivos(), <String>['fertelotrae.db']);
    await esLaDeLaCopia();
  });

  test('dos veces en el mismo instante no pisa la primera apartada', () async {
    danar();
    await recuperacion().apartar();
    File(ruta).writeAsStringSync('otra dañada');
    await recuperacion().apartar();

    expect(archivos(), <String>[
      'fertelotrae-danada-20261224T183015123Z-2.db',
      'fertelotrae-danada-20261224T183015123Z.db',
      'fertelotrae-danada-20261224T183015123Z.db-journal',
    ]);

    await recuperacion().apartar();
  });

  test('sin los usuarios no se puede: no entraría nadie', () async {
    danar();
    final Database db = await abrirEn(inMemoryDatabasePath);
    await sembrar(db);
    await expectLater(
        recuperacion().reemplazarPor(await contenidoDe(db), asiento: asientoDePrueba()),
        throwsArgumentError);
    expect(archivos(), <String>['fertelotrae.db', 'fertelotrae.db-journal']);
  });

  test('una copia que no se sostiene no mueve nada', () async {
    danar();
    final Tablas rota = <String, List<Fila>>{...copia.tablas}..remove('clientes');
    await expectLater(
        recuperacion().reemplazarPor(conTablas(copia, rota), asiento: asientoDePrueba()),
        throwsA(isA<RespaldoDanado>()));
    expect(archivos(), <String>['fertelotrae.db', 'fertelotrae.db-journal']);
    expect(File(ruta).readAsStringSync(), 'dañada');
  });

  test('nadie queda esperando por los intentos que traía la copia', () async {
    final Database db = await abrirEn(inMemoryDatabasePath);
    await sembrar(db);
    final Fila rafael = eran['usuarios']!.single;
    await db.insert('usuarios', <String, Object?>{
      ...rafael, 'id': 'id-gabriela', 'nombre': 'gabriela', 'rol': 'colaboradora',
    });
    await db.update('usuarios',
        <String, Object?>{'intentos_fallidos': 9, 'bloqueado_hasta': unDia.millisecondsSinceEpoch});

    await recuperacion()
        .reemplazarPor(await contenidoDe(db, conAcceso: true), asiento: asientoDePrueba());
    final List<Fila> usuarios = await (await abrir() as BaseAbierta).db.query('usuarios');
    expect(usuarios, hasLength(2));
    expect(usuarios.first, rafael);
    expect((usuarios.last['intentos_fallidos'], usuarios.last['bloqueado_hasta']), (0, null));
  });

  group('una base sana no se toca', () {
    Future<void> hayUnaSana() async {
      final Database db = await abrirEn(ruta);
      await sembrar(db);
      await db.close();
    }

    Future<void> noLaToca({RecuperacionDeLaBaseSqlite? con, Matcher? lanza}) async {
      final Map<String, List<int>> antes = <String, List<int>>{
        for (final String uno in archivos()) uno: File('$carpeta/$uno').readAsBytesSync(),
      };
      for (final Future<void> Function() hacer in <Future<void> Function()>[
        () => (con ?? recuperacion()).reemplazarPor(copia, asiento: asientoDePrueba()),
        () => (con ?? recuperacion()).apartar(),
      ]) {
        await expectLater(hacer(), throwsA(lanza ?? isA<LaBaseEstaSana>()));
        expect(<String, List<int>>{
          for (final String uno in archivos()) uno: File('$carpeta/$uno').readAsBytesSync(),
        }, antes);
      }
    }

    test('ni se reemplaza ni se aparta', () async {
      await hayUnaSana();
      await noLaToca();
    });

    group('salvo que esté vacía, que es seguir sin copia y arrepentirse', () {
      test('recién creada, y ya con equipo elegido: se aparta y vuelve todo', () async {
        await (await equipoVacio(ruta)).close();
        await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
        expect(archivos(),
            <String>['fertelotrae-danada-20261224T183015123Z.db', 'fertelotrae.db']);
        await esLaDeLaCopia();

        final Database apartada =
            await abrirEn('$carpeta/fertelotrae-danada-20261224T183015123Z.db');
        expect((await apartada.query('dispositivo')).single['equipo'], 'celular_rafael');
      });

      test('sin elegir ni el equipo, también', () async {
        await (await abrirEn(ruta)).close();
        await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
        await esLaDeLaCopia();
      });

      test('pero apartarla no: ya se puede usar', () async {
        await (await equipoVacio(ruta)).close();
        await expectLater(recuperacion().apartar(), throwsA(isA<LaBaseEstaSana>()));
        expect(archivos(), <String>['fertelotrae.db']);
      });

      for (final (String que, String tabla, String id) in <(String, String, String)>[
        ('un usuario', 'usuarios', PersonaDelNegocio.propietario.id),
        ('un cliente', 'clientes', 'c-1'),
        ('una cotización', 'documentos', 'cot-1'),
        ('una venta', 'documentos', 'f-2'),
      ]) {
        test('con $que sola no se toca', () async {
          final Database db = await equipoVacio(ruta);
          await db.insert(tabla, eran[tabla]!.firstWhere((Fila f) => f['id'] == id));
          await db.close();
          await noLaToca();
        });
      }

      test('una más nueva que la aplicación, ni vacía', () async {
        final Database db = await equipoVacio(ruta);
        await db.setVersion(22);
        await db.close();
        await noLaToca();
      });
    });

    test('tampoco una más nueva que la aplicación', () async {
      await hayUnaSana();
      final Database db = await databaseFactoryFfi.openDatabase(ruta,
          options: OpenDatabaseOptions(singleInstance: false));
      await db.setVersion(22);
      await db.close();
      await noLaToca();
    });

    test('ni la que un corte dejó a media escritura: al abrirla se arregla sola', () async {
      final Database db = await abrirEn('$carpeta/viva.db');
      await sembrar(db);
      await db.rawQuery('PRAGMA cache_size = 1');
      await expectLater(
        db.transaction((Transaction txn) async {
          for (int i = 0; i < 400; i++) {
            await txn.insert('bitacora', <String, Object?>{
              'id': 'corte-$i', 'momento': 1, 'tipo': 'x', 'detalle': 'y' * 500,
            });
          }
          copiarBase('$carpeta/viva.db', ruta);
          throw StateError('corte');
        }),
        throwsStateError,
      );
      await db.close();
      expect(File('$ruta-journal').lengthSync(), greaterThan(1000));
      await noLaToca();
    });

    test('dos ventanas: lo que se guardó después de recuperar en una no lo tapa la otra', () async {
      danar();
      final RecuperacionDeLaBaseSqlite laOtra = recuperacion();
      await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
      Database db = (await abrir() as BaseAbierta).db;
      await db.update('clientes', <String, Object?>{'nombre': 'De hoy'}, where: "id = 'c-1'");
      await db.close();

      await expectLater(laOtra.reemplazarPor(copia, asiento: asientoDePrueba()),
          throwsA(isA<LaBaseEstaSana>()));
      db = (await abrir() as BaseAbierta).db;
      expect(await db.query('clientes', where: "nombre = 'De hoy'"), hasLength(1));
    });

    test('dos a la vez: una termina y la otra se rechaza', () async {
      danar();
      final Future<void> primera = recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
      for (final Future<void> otra in <Future<void>>[
        recuperacion().reemplazarPor(copia, asiento: asientoDePrueba()),
        recuperacion().apartar(),
      ]) {
        await expectLater(otra, throwsA(isA<RestauracionSinTerminar>()));
      }
      await primera;
      await esLaDeLaCopia();
    });

    test('la que está en curso en otra ventana también cuenta', () async {
      danar();
      final RandomAccessFile candado = File('$ruta.recuperando').openSync(mode: FileMode.write)
        ..lockSync();
      await expectLater(recuperacion().reemplazarPor(copia, asiento: asientoDePrueba()),
          throwsA(isA<RestauracionSinTerminar>()));
      await expectLater(recuperacion().apartar(), throwsA(isA<RestauracionSinTerminar>()));
      expect(File(ruta).readAsStringSync(), 'dañada');

      candado.closeSync();
      await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
      await esLaDeLaCopia();
    }, skip: Platform.isWindows ? false : 'En los demás, el candado de un archivo es por proceso');

    test('si el disco no deja mirarla, sí se puede', () async {
      final List<Duration> esperas = <Duration>[];
      final RecuperacionDeLaBaseSqlite conDiscoMalo = RecuperacionDeLaBaseSqlite(
        ruta: ruta,
        fabrica: _NoDejaMirar(_Fallo(10)),
        reloj: RelojFijo(unDia),
        esperar: (Duration cuanto) async => esperas.add(cuanto),
      );
      await hayUnaSana();
      await conDiscoMalo.apartar();
      expect(archivos(), <String>['fertelotrae-danada-20261224T183015123Z.db']);

      expect(esperas, List<Duration>.filled(4, const Duration(milliseconds: 500)));

      await hayUnaSana();
      await conDiscoMalo.reemplazarPor(copia, asiento: asientoDePrueba());
      await esLaDeLaCopia();
    });

    for (final (String que, Object error) in <(String, Object)>[
      ('SQLite', _Fallo(10)),
      ('el disco', const FileSystemException('fallo')),
    ]) {
      for (final int veces in const <int>[1, 4]) {
        test('si $que falla $veces y después se deja mirar, vale lo que se vio', () async {
          RecuperacionDeLaBaseSqlite conUnTropiezo() => RecuperacionDeLaBaseSqlite(
                ruta: ruta,
                fabrica: _NoDejaMirar(error, veces: veces),
                reloj: RelojFijo(unDia),
                esperar: (_) async {},
              );
          await hayUnaSana();
          await expectLater(conUnTropiezo().apartar(), throwsA(isA<LaBaseEstaSana>()));
          await expectLater(conUnTropiezo().reemplazarPor(copia, asiento: asientoDePrueba()),
              throwsA(isA<LaBaseEstaSana>()));
          expect(archivos(), <String>['fertelotrae.db']);
        });
      }
    }

    test('ocupada no: alguien la está usando', () async {
      await hayUnaSana();
      await noLaToca(
          con: RecuperacionDeLaBaseSqlite(
              ruta: ruta, fabrica: _NoDejaMirar(_Fallo(5)), reloj: RelojFijo(unDia)),
          lanza: isA<RestauracionSinTerminar>());
    });
  });

  test('si no se deja apartar, no cambia nada y se puede repetir', () async {
    danar();

    final RandomAccessFile ocupada = File(ruta).openSync();
    await expectLater(recuperacion().reemplazarPor(copia, asiento: asientoDePrueba()),
        throwsA(isA<RestauracionSinTerminar>()));
    expect(archivos(), <String>['fertelotrae.db', 'fertelotrae.db-journal']);
    await expectLater(recuperacion().apartar(), throwsA(isA<RestauracionSinTerminar>()));
    ocupada.closeSync();
    expect(archivos(), <String>['fertelotrae.db', 'fertelotrae.db-journal']);

    await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
    await esLaDeLaCopia();
  }, skip: Platform.isWindows ? false : 'Solo Windows impide renombrar un archivo abierto');

  group('un corte en cada paso', () {
    /// La que el corte deja armada.
    Future<void> dejarArmada(String con) async {
      await RecuperacionDeLaBaseSqlite(
              ruta: '$carpeta/otra.db', fabrica: databaseFactoryFfi, reloj: RelojFijo(unDia))
          .reemplazarPor(copia, asiento: asientoDePrueba());
      File('$carpeta/otra.db').renameSync('$ruta$con');
    }

    test('mientras se armaba: la dañada sigue en su lugar, y lo a medias se tira', () async {
      danar();
      File('$ruta.armando').writeAsStringSync('a medias');
      File('$ruta.armando-journal').writeAsStringSync('a medias');

      expect(await abrir(), isA<BaseDanada>());
      expect(archivos(), <String>['fertelotrae.db', 'fertelotrae.db-journal']);
    });

    test('mientras se armaba, y no había base: no se toma por buena', () async {
      File('$ruta.armando').writeAsStringSync('a medias');
      await CopiasEnCarpeta(Directory('$carpeta/respaldos')).guardar(copia);

      expect(await abrir(), isA<BaseQueFalta>());
      expect(archivos(), <String>['respaldos']);
    });

    test('ya armada y sin apartar la dañada: no cambió nada, y se repite', () async {
      danar();
      await dejarArmada('.lista');

      expect(await abrir(), isA<BaseDanada>());
      expect(archivos(), <String>['fertelotrae.db', 'fertelotrae.db-journal']);
      await recuperacion().reemplazarPor(copia, asiento: asientoDePrueba());
      await esLaDeLaCopia();
    });

    test('entre los dos cambios de nombre: el arranque siguiente lo termina', () async {
      await dejarArmada('.lista');
      File('$carpeta/fertelotrae-danada-x.db').writeAsStringSync('dañada');

      await esLaDeLaCopia();
      expect(archivos(), <String>['fertelotrae-danada-x.db', 'fertelotrae.db']);
    });

    test('con el diario de la dañada todavía suelto: no se le aplica a la nueva', () async {
      final Database otra = await equipoVacio('$carpeta/ajena.db');
      await otra.rawQuery('PRAGMA cache_size = 1');
      try {
        await otra.transaction((Transaction txn) async {
          for (int i = 0; i < 400; i++) {
            await txn.insert('bitacora', <String, Object?>{
              'id': 'corte-$i', 'momento': 1, 'tipo': 'x', 'detalle': 'y' * 500,
            });
          }
          copiarBase('$carpeta/ajena.db', '$carpeta/cortada.db');
          throw StateError('corte');
        });
      } on StateError {
        // Un fallo acá no cambia el resultado.
      }
      await otra.close();
      expect(File('$carpeta/cortada.db-journal').lengthSync(), greaterThan(1000));
      await dejarArmada('.lista');
      File('$carpeta/cortada.db-journal').renameSync('$ruta-journal');

      await esLaDeLaCopia();
      expect(File('$carpeta/fertelotrae-danada-20261224T183015123Z.db-journal').existsSync(), isTrue);
    });

    test('si después de una lista se aparta para empezar de nuevo, no vuelve sola', () async {
      await dejarArmada('.lista');
      await recuperacion().apartar();
      expect(archivos(), isEmpty);
    });
  });
}
