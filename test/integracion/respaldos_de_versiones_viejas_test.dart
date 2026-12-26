library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/restaurador_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/recuperacion_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/cierre_cifrado.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/contenido_en_bytes.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';

import '../aplicacion/dobles.dart';
import 'base_sembrada.dart';

/// Recuperar le deja un salto a esa cuenta, y lo prueba `recuperacion_de_la_base_test`.
Tablas _sinCuentaDeClientes(Tablas tablas) => <String, List<Fila>>{
      ...tablas,
      'secuencias': <Fila>[
        for (final Fila fila in tablas['secuencias']!)
          if (fila['serie'] != 'cliente') fila,
      ],
    };

void main() {
  setUpAll(sqfliteFfiInit);

  for (int version = 1; version <= 21; version++) {
    test('de la $version', () async {
      final String carpeta = carpetaTemporal().path;
      final Database vieja = await abrirEn('$carpeta/vieja.db', version: version);
      await sembrar(vieja, version: version);
      final Tablas eran = await todoLoQueHay(vieja);
      final ContenidoDeRespaldo contenido =
          ContenidoEnBytes.descomprimir(ContenidoEnBytes.comprimir(await contenidoDe(vieja)));
      final ContenidoDeRespaldo copia = await contenidoDe(vieja, conAcceso: true);
      await vieja.close();
      expect(contenido.esquema, version);
      expect(copia.tablas, loQueSale(eran));
      expect(eran.values.every((List<Fila> filas) => filas.isNotEmpty), isTrue);

      final Tablas actualizada = await todoLoQueHay(await abrirEn('$carpeta/vieja.db'));

      await RecuperacionDeLaBaseSqlite(
        ruta: '$carpeta/base.db',
        fabrica: databaseFactoryFfi,
        reloj: RelojFijo(unDia),
      ).reemplazarPor(copia, asiento: asientoDePrueba());
      final Database recuperada = await abrirEn('$carpeta/base.db');
      expect(await recuperada.getVersion(), 21);
      final Tablas entera = await todoLoQueHay(recuperada);
      expect(entera.remove('bitacora'), <Object?>[...actualizada['bitacora']!, isA<Fila>()]);
      expect(entera.remove('modo_soporte'), isEmpty);
      expect(entera.remove('ingreso'), isEmpty);
      expect(entera.remove('equipos_conocidos'), isEmpty);
      expect(_sinCuentaDeClientes(entera),
          _sinCuentaDeClientes(loQueSale(actualizada)..remove('bitacora')));

      final Database telefono = await equipoVacio('$carpeta/telefono.db');
      await RestauradorDeLaBaseSqlite(telefono, fabrica: databaseFactoryFfi)
          .ponerEnBaseVacia(contenido, asiento: asientoDePrueba(), sinUsuarios: true);
      final Tablas quedo = await todoLoQueHay(telefono);
      for (final String tabla in <String>[
        'clientes', 'documentos', 'lineas_documento', 'pagos', 'cuentas_por_cobrar', 'abonos',
        'anulaciones',
      ]) {
        expect(quedo[tabla], actualizada[tabla], reason: tabla);
      }
      expect(quedo['bitacora']!.sublist(1, 4), actualizada['bitacora']);
      expect(Directory(carpeta).listSync().where((FileSystemEntity f) => f.path.contains('armando')),
          isEmpty);
    });
  }

  for (final int nacio in <int>[1, 6, 12]) {
    test('una base que nació en la $nacio y llegó a la 21 de a una', () async {
      final String carpeta = carpetaTemporal().path;
      Tablas alNacer = <String, List<Fila>>{};
      for (int version = nacio; version <= 21; version++) {
        final Database db = await abrirEn('$carpeta/vieja.db', version: version);
        if (version == nacio) {
          await sembrar(db, version: version);
          alNacer = await todoLoQueHay(db);
        }
        await db.close();
      }
      final Database vieja = await abrirEn('$carpeta/vieja.db');
      expect(await vieja.getVersion(), 21);

      await sembrar(vieja);
      final Tablas eran = await todoLoQueHay(vieja);
      expect(eran.values.every((List<Fila> filas) => filas.isNotEmpty), isTrue);
      expect(eran['usuarios'], hasLength(alNacer['usuarios']!.length));

      Future<List<Fila>> definiciones(Database db) => db.rawQuery(
          'SELECT type, name, sql FROM sqlite_master ORDER BY type, name');

      final CopiasEnCarpeta copias = CopiasEnCarpeta(Directory('$carpeta/respaldos'));
      await copias.guardar(await contenidoDe(vieja, conAcceso: true));
      await RecuperacionDeLaBaseSqlite(
        ruta: '$carpeta/base.db',
        fabrica: databaseFactoryFfi,
        reloj: RelojFijo(unDia),
      ).reemplazarPor(await copias.leer((await copias.listar()).single),
          asiento: asientoDePrueba());
      final Database recuperada = await abrirEn('$carpeta/base.db');
      final Tablas entera = await todoLoQueHay(recuperada);
      expect(entera.remove('bitacora'), <Object?>[...eran['bitacora']!, isA<Fila>()]);
      expect(entera.remove('modo_soporte'), isEmpty);
      expect(entera.remove('ingreso'), isEmpty);
      expect(entera.remove('equipos_conocidos'), isEmpty);
      expect(_sinCuentaDeClientes(entera),
          _sinCuentaDeClientes(loQueSale(eran)..remove('bitacora')));
      expect(await definiciones(recuperada), await definiciones(vieja));

      final CierreCifrado cierre = CierreCifrado(
        generarAzar: (int bytes) => List<int>.generate(bytes, (int i) => i),
        iteraciones: 10,
        minimoDeIteraciones: 10,
      );
      final Database telefono = await equipoVacio('$carpeta/telefono.db');
      await RestauradorDeLaBaseSqlite(telefono, fabrica: databaseFactoryFfi).ponerEnBaseVacia(
        await cierre.abrir(
            (await cierre.cerrar(await contenidoDe(vieja), 'clave')).archivo, 'clave'),
        asiento: asientoDePrueba(),
        sinUsuarios: true,
      );
      final Tablas quedo = await todoLoQueHay(telefono);
      for (final String tabla in <String>[
        'clientes', 'documentos', 'lineas_documento', 'pagos', 'cuentas_por_cobrar', 'abonos',
        'anulaciones',
      ]) {
        expect(quedo[tabla], eran[tabla], reason: tabla);
      }
      expect(quedo['bitacora']!.sublist(1, 4), eran['bitacora']);
    });
  }
}
