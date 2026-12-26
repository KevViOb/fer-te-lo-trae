@Timeout(Duration(seconds: 30))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';

import '../dominio/sincronizacion/registros_de_prueba.dart' show asiento;
import 'equipo_sqlite.dart';

AsientoBitacora _uno(String id, {EquipoDelNegocio? equipo}) => AsientoBitacora(
      id: id,
      momento: DateTime.utc(2026, 12, 1),
      tipo: AsientoDeClientes.corregido,
      detalle: '0001',
      equipo: equipo,
    );

Future<Object?> _equipoDe(Database db, String id) async =>
    (await db.query('bitacora', where: 'id = ?', whereArgs: <Object?>[id])).single['equipo'];

void main() {
  setUpAll(sqfliteFfiInit);

  for (final EquipoDelNegocio cual in EquipoDelNegocio.values) {
    test('en ${cual.nombre}, el que instala el equipo ya lo lleva', () async {
      final EquipoSqlite equipo = await EquipoSqlite.nuevo(cual);

      final Map<String, Object?> fila = (await equipo.db.query('bitacora')).single;
      expect(fila['tipo'], AsientoDeInstalacion.dispositivoRegistrado);
      expect(fila['equipo'], cual.clave);
    });
  }

  test('un asiento propio lleva el de acá, dentro y fuera de una transacción', () async {
    final EquipoSqlite equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    final BitacoraSqlite bitacora = BitacoraSqlite(equipo.db);

    await bitacora.asentar(_uno('suelto'));
    await EjecutorDeTransacciones(MotorTransaccionalSqlite(equipo.db))
        .en((UnidadDeTrabajo uow) => bitacora.asentar(_uno('adentro'), uow: uow));

    expect(await _equipoDe(equipo.db, 'suelto'), 'computadora');
    expect(await _equipoDe(equipo.db, 'adentro'), 'computadora');
  });

  test('antes de elegir el equipo queda sin él, y no falla', () async {
    final Database db = await EquipoSqlite.abrir(inMemoryDatabasePath);
    addTearDown(db.close);

    await BitacoraSqlite(db).asentar(_uno('antes'));

    expect(await _equipoDe(db, 'antes'), isNull);
  });

  test('lo que llega queda como venía, y lo propio de sincronizar lleva el de acá', () async {
    final EquipoSqlite pc = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    final AsientoBitacora propio = pc.asientoPropio();

    await pc.almacen.incorporar(
      planDe(
        await pc.almacen.foto(),
        ConjuntoDeRegistros.de(<Registro>[
          asiento(id: 'de-gabriela', equipo: EquipoDelNegocio.celularGabriela),
          asiento(id: 'de-antes'),
        ]),
      ),
      asientos: <AsientoBitacora>[propio],
    );

    expect(await _equipoDe(pc.db, 'de-gabriela'), 'celular_gabriela');
    expect(await _equipoDe(pc.db, 'de-antes'), isNull);
    expect(await _equipoDe(pc.db, propio.id), 'computadora');

    final Map<String, RegistroDeAsiento> salen = (await pc.almacen.foto()).asientos;
    expect(salen['de-gabriela']!.equipo, EquipoDelNegocio.celularGabriela);
    expect(salen['de-antes']!.equipo, isNull);
  });
}
