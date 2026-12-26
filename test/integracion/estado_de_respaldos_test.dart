import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/estado_de_respaldos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/estado_de_respaldos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';

import 'equipo_sqlite.dart';

/// El equipo se instala el 1 de diciembre a las 10.
final DateTime _instalacion = DateTime(2026, 12, 1, 10).toUtc();

void main() {
  setUpAll(sqfliteFfiInit);

  late EquipoSqlite equipo;
  int cuantos = 0;

  setUp(() async => equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora));

  AsientoBitacora asiento(String tipo, Duration despues, {EquipoDelNegocio? de}) => AsientoBitacora(
        id: 'a-${cuantos++}',
        momento: _instalacion.add(despues),
        tipo: tipo,
        detalle: 'Un hecho ficticio',
        equipo: de,
      );

  /// Uno que pasó acá.
  Future<void> propio(String tipo, Duration despues) =>
      BitacoraSqlite(equipo.db).asentar(asiento(tipo, despues));

  /// Uno que llegó de otro lado, con el equipo que traiga.
  Future<void> ajeno(String tipo, Duration despues, EquipoDelNegocio? de) =>
      BitacoraSqlite.insertar(equipo.db, asiento(tipo, despues, de: de));

  Future<ResumenDeRespaldos> resumen() => EstadoDeRespaldosSqlite(equipo.db).resumen();

  const Duration una = Duration(hours: 1);

  test('recién instalado: el aviso está pendiente y no hay respaldo', () async {
    final ResumenDeRespaldos r = await resumen();

    expect(r.avisoPendiente, isTrue);
    expect(r.ultimoSacado, isNull);
  });

  test('sincronizar o decir que el equipo es nuevo lo apaga', () async {
    for (final String tipo in <String>[
      AsientoDeSincronizacion.datosPasados,
      AsientoDeInstalacion.equipoNuevo,
    ]) {
      final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora, nombre: tipo);
      await BitacoraSqlite(otro.db).asentar(asiento(tipo, una));

      expect((await EstadoDeRespaldosSqlite(otro.db).resumen()).avisoPendiente, isFalse,
          reason: tipo);
    }
  });

  test('restaurar y recuperar una copia lo vuelven a encender, hasta sincronizar otra vez',
      () async {
    for (final String tipo in <String>[
      AsientoDeRespaldo.restaurado,
      AsientoDeRespaldo.baseRecuperada,
    ]) {
      final EquipoSqlite otro = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora, nombre: tipo);
      final BitacoraSqlite bitacora = BitacoraSqlite(otro.db);
      Future<bool> pendiente() async =>
          (await EstadoDeRespaldosSqlite(otro.db).resumen()).avisoPendiente;
      await bitacora.asentar(asiento(AsientoDeSincronizacion.datosPasados, una));

      await bitacora.asentar(asiento(tipo, una * 2));
      expect(await pendiente(), isTrue, reason: tipo);

      await bitacora.asentar(asiento(AsientoDeSincronizacion.datosPasados, una * 3));
      expect(await pendiente(), isFalse, reason: tipo);
    }
  });

  test('lo de otro equipo, o de no se sabe cuál, no apaga ni enciende nada', () async {
    await ajeno(AsientoDeInstalacion.equipoNuevo, una, EquipoDelNegocio.celularRafael);
    await ajeno(AsientoDeSincronizacion.datosPasados, una, null);
    await ajeno(AsientoDeRespaldo.guardado, una, EquipoDelNegocio.celularRafael);
    expect((await resumen()).avisoPendiente, isTrue);
    expect((await resumen()).ultimoSacado, isNull);

    await propio(AsientoDeSincronizacion.datosPasados, una * 2);
    await ajeno(AsientoDeInstalacion.dispositivoRegistrado, una * 3, EquipoDelNegocio.celularRafael);
    expect((await resumen()).avisoPendiente, isFalse);
  });

  test('con la hora atrasada, restaurar igual enciende el aviso', () async {
    await propio(AsientoDeSincronizacion.datosPasados, una);
    await propio(AsientoDeRespaldo.restaurado, -una * 24 * 2000);

    expect((await resumen()).avisoPendiente, isTrue);
  });

  test('con la hora adelantada al instalar, sincronizar ya en hora lo apaga', () async {
    await propio(AsientoDeRespaldo.restaurado, una * 24 * 1500);
    await propio(AsientoDeSincronizacion.datosPasados, una);

    expect((await resumen()).avisoPendiente, isFalse);
  });

  test('los de antes de reinstalar que llegan al sincronizar no lo prenden', () async {
    final EquipoSqlite telefono = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
    for (final String tipo in <String>[
      AsientoDeInstalacion.dispositivoRegistrado,
      AsientoDeRespaldo.restaurado,
    ]) {
      await BitacoraSqlite.insertar(
          telefono.db, asiento(tipo, una * 500, de: EquipoDelNegocio.computadora));
    }
    expect((await resumen()).avisoPendiente, isTrue);

    final PlanDeFusion plan =
        planDe(await equipo.almacen.foto(), await telefono.almacen.foto());
    await equipo.almacen.incorporar(plan, asientos: <AsientoBitacora>[
      asiento(AsientoDeSincronizacion.datosPasados, una),
    ]);

    expect(plan.asientos, isNotEmpty);
    expect((await resumen()).avisoPendiente, isFalse);
  });

  test('el último respaldo de este equipo es el último guardado', () async {
    await propio(AsientoDeRespaldo.guardado, una);
    await propio(AsientoDeRespaldo.guardado, una * 3);
    await ajeno(AsientoDeRespaldo.guardado, una * 5, EquipoDelNegocio.celularGabriela);

    expect((await resumen()).ultimoSacado, _instalacion.add(una * 3));
  });

  test('uno sacado que no se llegó a guardar no cuenta', () async {
    await propio(AsientoDeRespaldo.sacado, una);

    expect((await resumen()).ultimoSacado, isNull,
        reason: 'la aplicación se pudo cerrar con el diálogo abierto');
  });

  group('falta el último número', () {
    setUp(() async {
      for (final Rol rol in Rol.values) {
        await equipo.db.insert('usuarios', <String, Object?>{
          'id': rol.name,
          'nombre': rol.name,
          'rol': rol.name,
          'algoritmo': 'x',
          'iteraciones': 1,
          'sal': Uint8List(1),
          'hash': Uint8List(1),
        });
      }
    });

    Future<void> entra(Rol rol, Duration despues) =>
        BitacoraSqlite(equipo.db).asentar(AsientoBitacora(
          id: 'a-${cuantos++}',
          momento: _instalacion.add(despues),
          tipo: AsientoDeSeguridad.sesionIniciada,
          detalle: 'Inició sesión',
          idAutor: rol.name,
        ));
    Future<bool> falta() async => (await resumen()).faltaElUltimoNumero;

    test('un equipo que no restauró nada no lo pide, aunque no haya sincronizado', () async {
      await entra(Rol.propietario, una);

      expect((await resumen()).avisoPendiente, isTrue);
      expect(await falta(), isFalse);
    });

    for (final String tipo in <String>[
      AsientoDeRespaldo.restaurado,
      AsientoDeRespaldo.baseRecuperada,
    ]) {
      test('tras $tipo, en el primer ingreso del propietario y no en el segundo', () async {
        await entra(Rol.propietario, Duration.zero);
        await propio(tipo, una);
        await entra(Rol.colaboradora, una * 2);
        await entra(Rol.colaboradora, una * 3);
        expect(await falta(), isTrue);

        await entra(Rol.propietario, una * 4);
        expect(await falta(), isTrue, reason: 'es el ingreso que se está haciendo');

        await entra(Rol.propietario, una * 5);
        expect(await falta(), isFalse);
      });
    }

    for (final String tipo in <String>[
      AsientoDeRespaldo.numeracionAjustada,
      AsientoDeSincronizacion.datosPasados,
      AsientoDeInstalacion.equipoNuevo,
    ]) {
      test('después de $tipo ya no falta', () async {
        await propio(AsientoDeRespaldo.restaurado, una);
        await propio(tipo, una * 2);

        expect(await falta(), isFalse);
      });
    }

    test('lo de otro equipo no cuenta', () async {
      await ajeno(AsientoDeRespaldo.restaurado, una, EquipoDelNegocio.celularRafael);
      expect(await falta(), isFalse);

      await propio(AsientoDeRespaldo.restaurado, una);
      await ajeno(AsientoDeRespaldo.numeracionAjustada, una * 2, EquipoDelNegocio.celularRafael);
      expect(await falta(), isTrue);
    });
  });

  test('sin equipo elegido no hay aviso ni respaldo', () async {
    await equipo.db.delete('dispositivo');

    expect((await resumen()).avisoPendiente, isFalse);
  });
}
