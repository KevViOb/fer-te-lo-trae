@Timeout(Duration(seconds: 60))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/estado_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/estado_de_respaldos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/sistema_del_equipo_io.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_diagnostico.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/contenido_de_respaldo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/estado_del_equipo.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import 'base_sembrada.dart';
import 'equipo_con_soporte.dart';

class _Sistema implements SistemaDelEquipo {
  const _Sistema();

  @override
  String get versionDeLaAplicacion => '9.8.7';

  @override
  String get sistema => 'windows 11';
}

class _CopiasQueFallan implements AlmacenDeCopias {
  @override
  Future<List<CopiaGuardada>> listar() async => throw FileSystemException('no', 'C:/Users/rafael/x');

  @override
  Future<void> guardar(ContenidoDeRespaldo contenido) => throw UnimplementedError();

  @override
  Future<ContenidoDeRespaldo> leer(CopiaGuardada copia) => throw UnimplementedError();
}

void main() {
  setUpAll(sqfliteFfiInit);

  late RelojFijo reloj;
  late EquipoConSoporte equipo;
  late Directory carpeta;
  late Sesion soporte;

  Future<void> empezar({bool sembrada = true}) async {
    carpeta = carpetaTemporal();
    reloj = RelojFijo(unDia);
    equipo = await EquipoConSoporte.en('${carpeta.path}/base.db', reloj);
    soporte = await equipo.adentro(await equipo.activado());
    if (sembrada) {
      await equipo.db.delete('bitacora');
      await sembrar(equipo.db);
    }
  }

  ConsultarDiagnostico caso({AlmacenDeCopias? copias}) => ConsultarDiagnostico(
        guardia: equipo.guardia,
        base: EstadoDeLaBaseSqlite(equipo.db),
        sistema: const _Sistema(),
        copias: copias ?? CopiasEnCarpeta(Directory('${carpeta.path}/respaldos')),
        respaldos: EstadoDeRespaldosSqlite(equipo.db),
        bitacora: equipo.bitacora,
        reloj: reloj,
        identificadores: equipo.identificadores,
      );

  Future<Diagnostico> ver({AlmacenDeCopias? copias}) async => caso(copias: copias).ejecutar(
        permiso: await equipo.permisoDe(soporte, Accion.diagnosticar),
        idUsuario: soporte.idUsuario,
      );

  Future<String> texto({AlmacenDeCopias? copias}) async => caso().copiar(
        await ver(copias: copias),
        permiso: await equipo.permisoDe(soporte, Accion.diagnosticar),
        idUsuario: soporte.idUsuario,
      );

  String fecha(DateTime momento) {
    final DateTime m = momento.toLocal();
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dos(m.day)}/${dos(m.month)}/${m.year} ${dos(m.hour)}:${dos(m.minute)}';
  }

  test('dice cómo está el equipo, entero, y se copia lo mismo que se ve', () async {
    await empezar();
    final DateTime sincronizo = unDia.subtract(const Duration(days: 2));
    final DateTime respaldo = unDia.subtract(const Duration(days: 1));
    for (final (String id, String tipo, DateTime cuando, String? de)
        in <(String, String, DateTime, String?)>[
      ('s1', AsientoDeSincronizacion.datosPasados, sincronizo, 'computadora'),
      ('s2', AsientoDeSincronizacion.datosPasados, unDia, 'celular_gabriela'),
      ('r1', AsientoDeRespaldo.guardado, respaldo, 'computadora'),
    ]) {
      await equipo.db.insert('bitacora', <String, Object?>{
        'id': id,
        'momento': cuando.millisecondsSinceEpoch,
        'tipo': tipo,
        'detalle': 'x',
        'equipo': de,
      });
    }
    final CopiasEnCarpeta copias = CopiasEnCarpeta(Directory('${carpeta.path}/respaldos'));
    await copias.guardar(await contenidoDe(equipo.db, conAcceso: true));
    await copias.guardar(await contenidoDe(equipo.db, conAcceso: true));

    final Diagnostico diagnostico = await ver();

    final int bytes = File('${carpeta.path}/base.db').lengthSync();
    expect(
      diagnostico.renglones.map((RenglonDeDiagnostico r) => '${r.que}: ${r.valor}'),
      <String>[
        'Versión de la aplicación: 9.8.7',
        'Sistema: windows 11',
        'Versión de la base: 21',
        'Revisión de la base: Sin daños',
        'Tamaño de la base: ${(bytes / 1024).round()} KB',
        'Equipo: 8000 a 9999',
        'Última factura: F-8003',
        'Última cotización: C-8000',
        'Último código de cliente: 8001',
        'Facturas: 3',
        'Cotizaciones: 1',
        'Clientes: 2',
        'Cuentas por cobrar: 1',
        'Abonos: 1',
        'Anulaciones: 1',
        'Usuarios: 1',

        'Hechos en el registro: 7',
        'Copias en el equipo: 2, la última del ${fecha(unDia)}',
        'Último respaldo: ${fecha(respaldo)}',
        'Última sincronización: ${fecha(sincronizo)}',
      ],
    );
    expect(
      await caso().copiar(
        diagnostico,
        permiso: await equipo.permisoDe(soporte, Accion.diagnosticar),
        idUsuario: soporte.idUsuario,
      ),
      diagnostico.renglones.map((RenglonDeDiagnostico r) => '${r.que}: ${r.valor}').join('\n'),
    );
  });

  test('ni un nombre, ni un teléfono, ni un monto de los que hay en la base', () async {
    await empezar();
    const Map<String, List<String>> deAlguien = <String, List<String>>{
      'usuarios': <String>['nombre'],
      'clientes': <String>['nombre', 'whatsapp', 'correo'],
      'documentos': <String>['subtotal', 'total'],
      'lineas_documento': <String>['descripcion', 'precio_unitario', 'subtotal'],
      'pagos': <String>['monto', 'efectivo_entregado', 'referencia'],
      'cuentas_por_cobrar': <String>['monto_original', 'saldo'],
      'abonos': <String>['monto', 'referencia'],
      'anulaciones': <String>['motivo'],
      'bitacora': <String>['detalle'],
    };
    final Set<String> datos = <String>{
      for (final MapEntry<String, List<String>> tabla in deAlguien.entries)
        for (final Fila fila in await equipo.db.query(tabla.key))
          for (final String columna in tabla.value)
            if (fila[columna] != null) '${fila[columna]}'.toLowerCase(),
    };
    expect(datos, containsAll(<String>['rafael', '87654321', '45678', 'zoraida güell 🌸']));

    final String salio = (await texto()).toLowerCase();

    expect(salio, contains('facturas: 3'));
    for (final String dato in datos) {
      expect(salio, isNot(contains(dato)));
    }
  });

  test('recién instalada dice que no hay, y no que falló', () async {
    await empezar(sembrada: false);

    final String salio = await texto();

    expect(salio, contains('Equipo: Sin elegir'));
    expect(salio, contains('Copias en el equipo: Ninguna'));
    expect(salio, contains('Último respaldo: Ninguno'));
    expect(salio, contains('Última sincronización: Ninguna'));
    expect(salio, isNot(contains('Última factura')));
    expect(salio, isNot(contains('No se pudo leer')));
  });

  test('sin haber vendido, los números dicen que todavía ninguno', () async {
    await empezar();
    await equipo.db.update('secuencias', <String, Object?>{'ultimo_asignado': 7999});

    final String salio = await texto();

    expect(salio, contains('Última factura: Ninguna'));
    expect(salio, contains('Última cotización: Ninguna'));
    expect(salio, contains('Último código de cliente: Ninguno'));
  });

  test('lo que no se puede leer se dice, y no esconde lo demás ni muestra la ruta', () async {
    await empezar();
    await equipo.db.execute('DROP TABLE abonos');

    final String salio = await texto(copias: _CopiasQueFallan());

    expect(salio, contains('Copias en el equipo: No se pudo leer'));
    expect(salio, contains('Cuánto hay guardado: No se pudo leer'));
    expect(salio, contains('Última factura: F-8003'));
    expect(salio, isNot(contains('Users')));
    expect(salio, isNot(contains('Abonos')));
  });

  test('una copia que no se deja leer se cuenta aparte', () async {
    await empezar();
    final CopiasEnCarpeta copias = CopiasEnCarpeta(Directory('${carpeta.path}/respaldos'));
    await copias.guardar(await contenidoDe(equipo.db, conAcceso: true));
    await copias.guardar(await contenidoDe(equipo.db, conAcceso: true));
    final List<FileSystemEntity> archivos = Directory('${carpeta.path}/respaldos').listSync();
    (archivos.first as File).writeAsBytesSync(<int>[1, 2, 3]);

    expect(await texto(), contains('Copias en el equipo: 2, y 1 no se puede leer'));
  });

  test('una base dañada se dice', () async {
    await empezar();
    final EstadoDeLaBaseSqlite base = EstadoDeLaBaseSqlite(equipo.db);
    expect(await base.estaSana(), isTrue);

    final int pagina = (await equipo.db.rawQuery(
        "SELECT rootpage FROM sqlite_master WHERE name = 'clientes'")).single['rootpage']! as int;
    final int largo =
        (await equipo.db.rawQuery('PRAGMA page_size')).single.values.single! as int;
    await equipo.db.close();
    final RandomAccessFile archivo =
        File('${carpeta.path}/base.db').openSync(mode: FileMode.append)
          ..setPositionSync((pagina - 1) * largo)
          ..writeFromSync(List<int>.filled(largo, 0xee));
    archivo.closeSync();
    equipo = EquipoConSoporte(await abrirEn('${carpeta.path}/base.db'), reloj, marca: 'b');

    expect(await EstadoDeLaBaseSqlite(equipo.db).estaSana(), isFalse);
  });

  group('la puerta', () {
    test('mirar y copiar dejan cada uno su asiento, a nombre de soporte', () async {
      await empezar();
      await texto();

      final List<Fila> asientos = await equipo.asientos();
      expect(asientos.map((Fila f) => f['tipo']),
          <String>['soporte.diagnostico_visto', 'soporte.diagnostico_copiado']);
      expect(asientos.map((Fila f) => f['autor_id']).toSet(),
          <Object?>{PersonaDelNegocio.soporte.id});
    });

    test('con el permiso y lo visto en la mano, al caducar ya no se ve ni se copia', () async {
      await empezar();
      final PermisoConcedido permiso = await equipo.permisoDe(soporte, Accion.diagnosticar);
      final Diagnostico visto = await ver();
      reloj.ahora = unDia.add(const Duration(hours: 72));

      final Matcher terminado = throwsA(isA<SoporteTerminado>());
      await expectLater(
          caso().ejecutar(permiso: permiso, idUsuario: soporte.idUsuario), terminado);
      await expectLater(
          caso().copiar(visto, permiso: permiso, idUsuario: soporte.idUsuario), terminado);
      expect(await equipo.asientos('soporte.diagnostico%'), hasLength(1));
    });

    test('exige el permiso de diagnosticar, y es de quien lo usa', () async {
      await empezar();
      final PermisoConcedido otro = await equipo.permisoDe(soporte, Accion.consultarBitacora);
      final PermisoConcedido bueno = await equipo.permisoDe(soporte, Accion.diagnosticar);
      final Diagnostico visto = await ver();

      final Matcher invalido = throwsA(isA<PermisoInvalido>());
      await expectLater(caso().ejecutar(permiso: otro, idUsuario: soporte.idUsuario), invalido);
      await expectLater(caso().ejecutar(permiso: bueno, idUsuario: idDeRafael), invalido);
      await expectLater(
          caso().copiar(visto, permiso: otro, idUsuario: soporte.idUsuario), invalido);
      expect(await equipo.autorizar(rafaelAdentro, Accion.diagnosticar), isA<Denegado>());
      expect(await equipo.autorizar(gabrielaAdentro, Accion.diagnosticar), isA<Denegado>());
    });

    test('si no se puede asentar, no se ve', () async {
      await empezar();
      await equipo.db.execute('''
        CREATE TRIGGER sin_asiento BEFORE INSERT ON bitacora
        BEGIN SELECT RAISE(ABORT, 'no'); END''');

      await expectLater(ver(), throwsA(isA<DatabaseException>()));
    });
  });

  test('la versión de la aplicación es la de pubspec.yaml, y el sistema no dice cómo se llama el equipo',
      () {
    final String declarada = RegExp(r'^version: (\S+)', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())!
        .group(1)!;
    const SistemaDelEquipoIo sistema = SistemaDelEquipoIo();

    expect(sistema.versionDeLaAplicacion, declarada);
    expect(sistema.sistema, contains(Platform.operatingSystem));
    expect(sistema.sistema.toLowerCase(),
        isNot(contains(Platform.localHostname.toLowerCase())));
  });
}
