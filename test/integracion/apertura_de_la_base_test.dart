library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/apertura_de_la_base.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';

import '../aplicacion/dobles.dart';
import 'base_sembrada.dart';

/// Anota cómo se abrió cada archivo.
class _ComoAndroid implements DatabaseFactory {
  final List<(String, bool)> abiertas = <(String, bool)>[];

  /// Lo que haga otra ventana mientras se ensaya.
  void Function(String ensayo)? alEnsayar;

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) async {
    final bool soloLectura = options?.readOnly ?? false;
    abiertas.add((path.split('/').last, soloLectura));
    if (path.endsWith('.ensayo')) {
      alEnsayar?.call(path);
    }
    if (!soloLectura && File(path).existsSync()) {
      try {
        final Database db = await databaseFactoryFfi.openDatabase(path,
            options: OpenDatabaseOptions(singleInstance: false));
        try {
          await db.rawQuery('SELECT * FROM sqlite_master');
        } finally {
          await db.close();
        }
      } on DatabaseException {
        for (final String cual in <String>['', '-journal', '-wal', '-shm']) {
          if (File('$path$cual').existsSync()) {
            File('$path$cual').deleteSync();
          }
        }
      }
    }
    return databaseFactoryFfi.openDatabase(path, options: options);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SinLugar implements AlmacenDeCopias {
  @override
  Future<void> guardar(ContenidoDeRespaldo contenido) async => throw const CopiaSinGuardar();

  @override
  Future<List<CopiaGuardada>> listar() async => const <CopiaGuardada>[];

  @override
  Future<ContenidoDeRespaldo> leer(CopiaGuardada copia) => throw UnimplementedError();
}

void main() {
  late String carpeta;
  late String ruta;
  late _ComoAndroid fabrica;
  late CopiasEnCarpeta copias;

  setUpAll(sqfliteFfiInit);

  setUp(() {
    carpeta = carpetaTemporal().path;
    ruta = '$carpeta/fertelotrae.db';
    fabrica = _ComoAndroid();
    copias = CopiasEnCarpeta(Directory('$carpeta/respaldos'));
  });

  Future<ResultadoDeApertura> abrir({AlmacenDeCopias? con, bool comoNueva = false}) async {
    final ResultadoDeApertura resultado = await abrirLaBase(
      ruta: ruta,
      fabrica: fabrica,
      copias: con ?? copias,
      reloj: RelojFijo(unDia),
      comoInstalacionNueva: comoNueva,
    );
    if (resultado is BaseAbierta) {
      addTearDown(resultado.db.close);
    }
    return resultado;
  }

  /// La que se guarda, cerrada, con sus datos.
  Future<Tablas> hayUna({int version = 21}) async {
    final Database db = await abrirEn(ruta, version: version);
    await sembrar(db, version: version);
    final Tablas tenia = await todoLoQueHay(db);
    await db.close();
    return tenia;
  }

  Future<void> hayUnaCopia() async {
    final Database db = await abrirEn(inMemoryDatabasePath);
    await sembrar(db);
    await copias.guardar(await contenidoDe(db, conAcceso: true));
  }

  bool seAbrioParaEscribir() => fabrica.abiertas.contains(('fertelotrae.db', false));

  /// Que sigan los mismos bytes en el mismo lugar.
  Future<void> sigueIgual<T extends ResultadoDeApertura>() async {
    final Uint8List antes = File(ruta).readAsBytesSync();
    expect(await abrir(), isA<T>());
    expect(File(ruta).readAsBytesSync(), antes);
    expect(seAbrioParaEscribir(), isFalse);
  }

  group('sin base', () {
    test('y sin copias, es una instalación nueva', () async {
      final ResultadoDeApertura resultado = await abrir();
      final Database db = (resultado as BaseAbierta).db;
      expect(await db.getVersion(), 21);
      expect(await db.query('usuarios'), isEmpty);
    });

    test('y con copias, dice que falta y no crea ninguna', () async {
      await hayUnaCopia();
      expect(await abrir(), isA<BaseQueFalta>());
      expect(File(ruta).existsSync(), isFalse);
    });

    test('con copias ilegibles también: que estén dañadas no es que no hubo nada', () async {
      Directory('$carpeta/respaldos').createSync();
      File('$carpeta/respaldos/copia-000001-20261224T000000000Z.ftlc').writeAsStringSync('basura');
      expect(await abrir(), isA<BaseQueFalta>());
    });

    test('después de apartar la dañada, se puede seguir como nueva aunque haya copias', () async {
      await hayUnaCopia();
      File(ruta).writeAsStringSync('dañada');
      expect(await abrir(comoNueva: true), isA<BaseDanada>());

      await RecuperacionDeLaBaseSqlite(ruta: ruta, fabrica: fabrica, reloj: RelojFijo(unDia))
          .apartar();
      expect(await abrir(), isA<BaseQueFalta>());
      final Database db = (await abrir(comoNueva: true) as BaseAbierta).db;
      expect(await db.query('usuarios'), isEmpty);
      await db.close();

      expect(await abrir(), isA<BaseAbierta>());
    });

    test('un archivo vacío es lo mismo que no tener', () async {
      File(ruta).createSync();
      expect(await abrir(), isA<BaseAbierta>());
    });

    test('un corte mientras se creaba: vuelve a empezar', () async {
      final Database db = await databaseFactoryFfi.openDatabase('$carpeta/x.db',
          options: OpenDatabaseOptions(singleInstance: false));
      addTearDown(db.close);
      await db.rawQuery('PRAGMA cache_size = 1');
      await expectLater(
        db.transaction((Transaction txn) async {
          await txn.execute('CREATE TABLE usuarios (id TEXT, relleno TEXT)');
          for (int i = 0; i < 400; i++) {
            await txn.insert('usuarios', <String, Object?>{'id': '$i', 'relleno': 'y' * 500});
          }
          copiarBase('$carpeta/x.db', ruta);
          throw StateError('corte');
        }),
        throwsStateError,
      );
      expect(File('$ruta-journal').existsSync(), isTrue);

      final Database nueva = (await abrir() as BaseAbierta).db;
      expect(await nueva.getVersion(), 21);
      expect(await nueva.query('usuarios'), isEmpty);

      expect(File('$carpeta/fertelotrae-danada-20261224T183015123Z.db').existsSync(), isTrue);
    });
  });

  group('dañada: lo dice, no la abre para escribir y la deja donde está', () {
    test('de otra cosa', () async {
      File(ruta).writeAsStringSync('esto no es una base de datos, y es más largo que su cabecera');
      await sigueIgual<BaseDanada>();
    });

    test('cortada a la mitad', () async {
      await hayUna();
      final Uint8List entera = File(ruta).readAsBytesSync();
      File(ruta).writeAsBytesSync(entera.sublist(0, entera.length ~/ 2));
      await sigueIgual<BaseDanada>();
    });

    test('con páginas pisadas en el medio', () async {
      await hayUna();
      final Uint8List bytes = File(ruta).readAsBytesSync();
      bytes.fillRange(4096 * 3, 4096 * 9, 0xAB);
      File(ruta).writeAsBytesSync(bytes);
      await sigueIgual<BaseDanada>();
    });

    test('con la primera página pisada', () async {
      await hayUna();
      final Uint8List bytes = File(ruta).readAsBytesSync()..fillRange(100, 4096, 0xAB);
      File(ruta).writeAsBytesSync(bytes);
      await sigueIgual<BaseDanada>();
    });

    test('sana, pero de otra aplicación', () async {
      for (final int version in <int>[0, 5]) {
        final Database otra = await databaseFactoryFfi.openDatabase(ruta,
            options: OpenDatabaseOptions(singleInstance: false));
        await otra.execute('CREATE TABLE IF NOT EXISTS notas (id TEXT)');
        await otra.setVersion(version);
        await otra.close();
        await sigueIgual<BaseDanada>();
      }
    });

    test('y con copias, sigue diciendo que está dañada', () async {
      await hayUnaCopia();
      File(ruta).writeAsStringSync('dañada, dañada, dañada');
      await sigueIgual<BaseDanada>();
    });

    test('con un diario al lado que no la arregla: ni en Android se borra', () async {
      await hayUna();
      final Uint8List bytes = File(ruta).readAsBytesSync()..fillRange(100, 4096, 0xAB);
      File(ruta).writeAsBytesSync(bytes);
      File('$ruta-journal').writeAsBytesSync(Uint8List.fromList(List<int>.filled(2000, 7)));
      await sigueIgual<BaseDanada>();
      expect(File('$ruta-journal').lengthSync(), 2000);
      expect(File('$ruta.ensayo').existsSync(), isFalse);
    });

    test('sana, con un diario que dice que se estaba creando: algo tenía', () async {
      await hayUna();
      File('$ruta-journal').writeAsBytesSync(<int>[
        0xd9, 0xd5, 0x05, 0xf9, 0x20, 0xa1, 0x63, 0xd7, ...List<int>.filled(504, 0),
      ]);
      await sigueIgual<BaseDanada>();
      expect(File('$ruta-journal').existsSync(), isTrue);
    });

    test('vacía con un diario de verdad al lado: algo tenía', () async {
      File(ruta).createSync();
      File('$ruta-journal').writeAsBytesSync(Uint8List.fromList(List<int>.filled(2000, 7)));
      await sigueIgual<BaseDanada>();
    });
  });

  test('más nueva que la aplicación: no se toca', () async {
    await hayUna();
    final Database db = await databaseFactoryFfi.openDatabase(ruta,
        options: OpenDatabaseOptions(singleInstance: false));
    await db.setVersion(22);
    await db.close();
    await sigueIgual<BaseMasNueva>();
    expect(await copias.listar(), isEmpty);
  });

  test('la de hoy abre con todo, y sin dejar una copia', () async {
    final Tablas tenia = await hayUna();
    final Database db = (await abrir() as BaseAbierta).db;
    expect(await todoLoQueHay(db), tenia);
    expect(await copias.listar(), isEmpty);
    expect(fabrica.abiertas.first, ('fertelotrae.db', true));
  });

  group('más vieja', () {
    for (final int version in <int>[1, 17, 18]) {
      test('de la $version a la 21 deja la copia antes, y todo sigue ahí', () async {
        final Tablas tenia = await hayUna(version: version);
        final Database db = (await abrir() as BaseAbierta).db;

        expect(await db.getVersion(), 21);
        expect(await db.query('bitacora'), hasLength(3));
        expect((await db.query('usuarios')).single, tenia['usuarios']!.single);
        final CopiaGuardada copia = (await copias.listar()).single;
        expect(copia.esquema, version);

        expect((await copias.leer(copia)).tablas, tenia);
      });
    }

    test('si no se pudo copiar, no se actualiza, y se puede reintentar', () async {
      final Tablas tenia = await hayUna(version: 17);
      final Uint8List antes = File(ruta).readAsBytesSync();

      expect(await abrir(con: _SinLugar()), isA<SinCopiaPrevia>());
      expect(File(ruta).readAsBytesSync(), antes);
      expect(seAbrioParaEscribir(), isFalse);

      final Database db = (await abrir() as BaseAbierta).db;
      expect(await db.getVersion(), 21);
      expect(await db.query('clientes'), hasLength(tenia['clientes']!.length));
    });
  });

  group('un corte de luz a media venta no es una base dañada', () {
    Future<Tablas> cortada({int version = 21}) async {
      final Database db = await abrirEn('$carpeta/viva.db', version: version);
      await sembrar(db, version: version);
      final Tablas tenia = await todoLoQueHay(db);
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
      expect(File('$ruta-journal').lengthSync(), greaterThan(0));
      return tenia;
    }

    test('abre con lo que había antes de esa venta', () async {
      final Tablas tenia = await cortada();
      final Database db = (await abrir() as BaseAbierta).db;
      expect(await todoLoQueHay(db), tenia);
      expect(File('$ruta.ensayo').existsSync(), isFalse);

      expect(fabrica.abiertas.take(3), <(String, bool)>[
        ('fertelotrae.db', true),
        ('fertelotrae.db.ensayo', false),
        ('fertelotrae.db', false),
      ]);
    });

    test('y si además hay que actualizarla, la copia es de la ya recuperada', () async {
      final Tablas tenia = await cortada(version: 17);
      final Database db = (await abrir() as BaseAbierta).db;
      expect(await db.getVersion(), 21);
      expect((await copias.leer((await copias.listar()).single)).tablas, tenia);
    });

    group('si el ensayo sale mal mientras otra ventana escribe', () {
      test('se vuelve a mirar, y si quedó bien, abre', () async {
        final Tablas tenia = await cortada();
        fabrica.alEnsayar = (String ensayo) {
          File(ensayo).writeAsStringSync('mezclada, mezclada, mezclada');
          File('$ruta-journal').deleteSync();
          File(ruta).writeAsBytesSync(File('$carpeta/viva.db').readAsBytesSync());
          fabrica.alEnsayar = null;
        };
        expect(await todoLoQueHay((await abrir() as BaseAbierta).db), tenia);
      });

      test('si no deja de cambiar, falla y no se dice que esté dañada', () async {
        await cortada();
        int veces = 0;
        fabrica.alEnsayar = (String ensayo) {
          veces++;
          File(ensayo).writeAsStringSync('mezclada, mezclada, mezclada');
          File('$ruta-journal').writeAsBytesSync(<int>[0], mode: FileMode.append);
        };
        expect(await abrir(), isA<AperturaFallida>());
        expect(veces, 3);
        expect(seAbrioParaEscribir(), isFalse);
        expect(File('$ruta.ensayo').existsSync(), isFalse);
      });
    });

    test('más nueva que la aplicación: ni para eso se toca', () async {
      final Database db = await abrirEn('$carpeta/viva.db');
      await sembrar(db);
      await db.setVersion(22);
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
      await sigueIgual<BaseMasNueva>();
    });

    test('con el diario en modo WAL también: lo confirmado que quedó en él no se pierde', () async {
      final Database db = await abrirEn('$carpeta/viva.db');
      await db.rawQuery('PRAGMA journal_mode = WAL');
      await sembrar(db);
      final Tablas tenia = await todoLoQueHay(db);
      copiarBase('$carpeta/viva.db', ruta);
      expect(File('$ruta-wal').lengthSync(), greaterThan(0));

      expect(await todoLoQueHay((await abrir() as BaseAbierta).db), tenia);
    });
  });

  test('ocupada por otro no es dañada: falla, y se puede reintentar', () async {
    final Tablas tenia = await hayUna();
    final Database otra = await databaseFactoryFfi.openDatabase(ruta,
        options: OpenDatabaseOptions(singleInstance: false));
    await otra.execute('BEGIN EXCLUSIVE');
    expect(await abrir(), isA<AperturaFallida>().having((AperturaFallida a) => a.codigo, 'codigo', 5));
    await otra.execute('ROLLBACK');
    await otra.close();
    expect(await todoLoQueHay((await abrir() as BaseAbierta).db), tenia);
  });
}
