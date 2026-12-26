library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

import 'base_sembrada.dart';

void main() {
  late Database db;

  setUpAll(sqfliteFfiInit);
  setUp(() async => db = await equipoVacio(inMemoryDatabasePath, desde: 5000, hasta: 7999));

  Future<void> adelantar(int numero, [SerieDeNumeracion serie = SerieDeNumeracion.facturas]) =>
      EjecutorDeTransacciones(MotorTransaccionalSqlite(db)).en(
          (UnidadDeTrabajo uow) => SecuenciaDeDocumentosSqlite(db).adelantarHasta(serie, numero, uow));

  Future<ResultadoDeNumeracion> siguiente() =>
      EjecutorDeTransacciones(MotorTransaccionalSqlite(db)).en((UnidadDeTrabajo uow) =>
          SecuenciaDeDocumentosSqlite(db).siguiente(SerieDeNumeracion.facturas, uow));

  test('el siguiente sale después de ése, y las otras cuentas no se mueven', () async {
    await adelantar(5120);
    expect(((await siguiente()) as NumeroAsignado).numero.valor, 5121);
    expect(await cuentasDe(db), <String, int>{'factura': 5121, 'cotizacion': 4999, 'cliente': 4999});
  });

  test('nunca retrocede', () async {
    await adelantar(5120);
    await adelantar(5119);
    expect((await cuentasDe(db))['factura'], 5120);
  });

  test('en los bordes del tramo sirve, y afuera lanza sin tocar nada', () async {
    await adelantar(5000, SerieDeNumeracion.cotizaciones);
    for (final int ajeno in <int>[4999, 8000, 0, -1]) {
      await expectLater(adelantar(ajeno), throwsA(isA<NumeroFueraDelTramo>()));
    }
    expect(await cuentasDe(db), <String, int>{'factura': 4999, 'cotizacion': 5000, 'cliente': 4999});
    await adelantar(7999);
    expect(await siguiente(), isA<TramoAgotadoDelTodo>());
  });

  test('sin equipo elegido, o sin su cuenta, lanza', () async {
    await db.delete('secuencias', where: "serie = 'factura'");
    await expectLater(adelantar(5001), throwsA(isA<DispositivoNoRegistrado>()));
    await db.delete('dispositivo');
    await expectLater(adelantar(5001), throwsA(isA<DispositivoNoRegistrado>()));
  });
}
