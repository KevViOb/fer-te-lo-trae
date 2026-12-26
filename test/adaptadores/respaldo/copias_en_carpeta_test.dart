library;

import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';

import '../../integracion/base_sembrada.dart';

void main() {
  late ContenidoDeRespaldo contenido;
  late Directory carpeta;
  late CopiasEnCarpeta copias;

  setUpAll(() async {
    sqfliteFfiInit();
    final Database db = await abrirEn(inMemoryDatabasePath);
    await sembrar(db);
    contenido = await contenidoDe(db, conAcceso: true);
  });

  setUp(() {
    carpeta = Directory('${carpetaTemporal().path}/respaldos');
    copias = CopiasEnCarpeta(carpeta);
  });

  ContenidoDeRespaldo del(DateTime momento) => ContenidoDeRespaldo(
        esquema: contenido.esquema,
        equipo: contenido.equipo,
        tramo: contenido.tramo,
        momento: momento,
        conAcceso: true,
        tablas: contenido.tablas,
      );

  List<String> archivos() => <String>[
        for (final FileSystemEntity uno in carpeta.listSync()) uno.path.split(RegExp(r'[/\\]')).last,
      ]..sort();

  test('lo que se guarda vuelve idéntico, con los usuarios y sus binarios', () async {
    await copias.guardar(contenido);
    final CopiaGuardada copia = (await copias.listar()).single;
    final ContenidoDeRespaldo vuelta = await copias.leer(copia);

    expect(copia.momento, unDia);
    expect(copia.equipo, EquipoDelNegocio.computadora);
    expect(copia.esquema, Esquema.version);
    expect(vuelta.tablas, contenido.tablas);
    expect(vuelta.tablas['usuarios']!.single['sal'], Uint8List.fromList(<int>[0, 1, 254, 255]));
    expect(vuelta.tablas['recuperacion'], hasLength(1));
    expect(vuelta.conAcceso, isTrue);
    expect(archivos(), <String>['copia-000001-20261224T183015123Z.ftlc']);
  });

  test('sin carpeta no hay ninguna, y no es un error', () async {
    expect(await copias.listar(), isEmpty);
    expect(carpeta.existsSync(), isFalse);
  });

  test('de una base sin equipo elegido también se guarda', () async {
    await copias.guardar(ContenidoDeRespaldo(
      esquema: 1,
      equipo: null,
      tramo: null,
      momento: unDia,
      conAcceso: true,
      tablas: const <String, List<Map<String, Object?>>>{'usuarios': <Map<String, Object?>>[]},
    ));
    final CopiaGuardada copia = (await copias.listar()).single;
    expect(copia.equipo, isNull);
    expect(copia.esquema, 1);
    expect((await copias.leer(copia)).filasPorTabla, <String, int>{'usuarios': 0});
  });

  group('caso borde', () {
    test('once dejan diez, y la que se va es la más vieja', () async {
      for (int i = 0; i < 11; i++) {
        await copias.guardar(del(unDia.add(Duration(days: i))));
      }
      final List<DateTime> quedan =
          (await copias.listar()).map((CopiaGuardada una) => una.momento).toList();
      expect(quedan, <DateTime>[for (int i = 10; i >= 1; i--) unDia.add(Duration(days: i))]);
    });

    for (final (String que, int antes, int despues) in const <(String, int, int)>[
      ('con la hora adelantada y se arregla', 26000, 0),
      ('bien y la hora se atrasa', 0, -2500),
    ]) {
      test('empieza $que: quedan las últimas que se guardaron, y van primero', () async {
        final DateTime uno = unDia.add(Duration(days: antes));
        final DateTime otro = unDia.add(Duration(days: despues));
        for (int i = 0; i < 10; i++) {
          await copias.guardar(del(uno.add(Duration(days: i))));
        }
        for (int i = 0; i < 5; i++) {
          await copias.guardar(del(otro.add(Duration(days: i))));
        }
        expect((await copias.listar()).map((CopiaGuardada una) => una.momento), <DateTime>[
          for (int i = 4; i >= 0; i--) otro.add(Duration(days: i)),
          for (int i = 9; i >= 5; i--) uno.add(Duration(days: i)),
        ]);
      });
    }

    test('el orden sigue después de la mil, y aunque falten las del medio', () async {
      carpeta.createSync(recursive: true);
      for (final String orden in <String>['000009', '999999']) {
        File('${carpeta.path}/copia-$orden-20270101T000000000Z.ftlc').writeAsStringSync('x');
      }
      await copias.guardar(contenido);
      expect((await copias.listar()).map((CopiaGuardada una) => una.id), <String>[
        'copia-1000000-20261224T183015123Z.ftlc',
        'copia-999999-20270101T000000000Z.ftlc',
        'copia-000009-20270101T000000000Z.ftlc',
      ]);
    });

    test('dos del mismo instante no se pisan', () async {
      await copias.guardar(contenido);
      await copias.guardar(contenido);
      expect(archivos(), <String>[
        'copia-000001-20261224T183015123Z.ftlc',
        'copia-000002-20261224T183015123Z.ftlc',
      ]);
    });

    test('lo ajeno no se borra ni se lista', () async {
      carpeta.createSync(recursive: true);
      const List<String> ajenos = <String>[
        'fotos.jpg',
        'copia-vieja.ftlc',
        'copia-000001-20200101T000000000Z.ftlc.txt',
        'copia-99999999999999999999-20200101T000000000Z.ftlc',
        'nota.parcial',
      ];
      for (final String nombre in ajenos) {
        File('${carpeta.path}/$nombre').writeAsStringSync('mío');
      }
      for (int i = 0; i < 11; i++) {
        await copias.guardar(del(unDia.add(Duration(days: i))));
      }
      expect(archivos(), containsAll(ajenos));
      expect(await copias.listar(), hasLength(10));
    });
  });

  group('si no se puede escribir', () {
    test('lo dice, no quita ninguna y no deja nada a medias', () async {
      for (int i = 0; i < 10; i++) {
        await copias.guardar(del(unDia.add(Duration(days: i))));
      }
      final List<String> antes = archivos();
      final DateTime otro = unDia.add(const Duration(days: 20));

      final Directory estorbo =
          Directory('${carpeta.path}/copia-000011-20270113T183015123Z.ftlc.parcial')..createSync();

      await expectLater(copias.guardar(del(otro)), throwsA(isA<CopiaSinGuardar>()));

      estorbo.deleteSync();
      expect(archivos(), antes);
    });

    test('la carpeta es un archivo: lo mismo', () async {
      File(carpeta.path).writeAsStringSync('no soy una carpeta');
      await expectLater(copias.guardar(contenido), throwsA(isA<CopiaSinGuardar>()));
    });

    test('lo que dejó un corte se limpia con la copia siguiente', () async {
      carpeta.createSync(recursive: true);
      File('${carpeta.path}/copia-000001-20261201T000000000Z.ftlc.parcial').writeAsStringSync('a medias');
      expect(await copias.listar(), isEmpty);
      await copias.guardar(contenido);
      expect(archivos(), <String>['copia-000001-20261224T183015123Z.ftlc']);
    });
  });

  group('una copia que no se deja usar', () {
    test('ilegible se lista igual, y las demás siguen sirviendo', () async {
      await copias.guardar(contenido);
      File('${carpeta.path}/copia-000002-20270101T000000000Z.ftlc').writeAsStringSync('basura');
      File('${carpeta.path}/copia-000003-20270102T000000000Z.ftlc').writeAsBytesSync(<int>[]);

      final List<CopiaGuardada> lista = await copias.listar();
      expect(lista, hasLength(3));
      for (final CopiaGuardada mala in lista.take(2)) {
        expect((mala.equipo, mala.esquema), (null, null));
        await expectLater(copias.leer(mala), throwsA(isA<RespaldoDanado>()));
      }
      expect((await copias.leer(lista.last)).tablas, contenido.tablas);
    });

    test('con un byte cambiado en cualquier parte se rechaza', () async {
      await copias.guardar(contenido);
      final CopiaGuardada copia = (await copias.listar()).single;
      final File archivo = File('${carpeta.path}/${copia.id}');
      final Uint8List sana = archivo.readAsBytesSync();
      for (int i = 0; i < sana.length; i += sana.length ~/ 40) {
        archivo.writeAsBytesSync(Uint8List.fromList(sana)..[i] ^= 0x10);
        await expectLater(copias.leer(copia), throwsA(isA<RespaldoDanado>()), reason: '$i');
      }
    });

    test('la que ya no está, y la que tiene un nombre que no es de una copia', () async {
      await copias.guardar(contenido);
      File('${carpeta.path}/${archivos().single}').renameSync('${carpeta.parent.path}/afuera.ftlc');
      for (final String id in <String>['copia-000001-20270101T000000000Z.ftlc', '../afuera.ftlc']) {
        await expectLater(
          Future<void>.sync(() async => copias.leer(
              CopiaGuardada(id: id, momento: unDia, equipo: null, esquema: null))),
          throwsA(isA<RespaldoDanado>()),
        );
      }
    });

    test('de un esquema o un formato más nuevo dice que actualice', () async {
      await copias.guardar(contenido);
      final File archivo = File('${carpeta.path}/${archivos().single}');
      final Uint8List sana = archivo.readAsBytesSync();
      for (final (int donde, int valor) in <(int, int)>[(4, 2), (6, Esquema.version + 1)]) {
        final Uint8List hasta = sana.sublist(0, sana.length - 32)..[donde] = valor;
        archivo.writeAsBytesSync(
            <int>[...hasta, ...const DartSha256().hashSync(hasta).bytes]);
        await expectLater(copias.leer((await copias.listar()).single),
            throwsA(isA<RespaldoMasNuevo>()));
      }
    });
  });
}
