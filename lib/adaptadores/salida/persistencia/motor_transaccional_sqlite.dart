import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';

/// Abre una transacción de SQLite y corre el trabajo adentro.
class MotorTransaccionalSqlite implements MotorTransaccional {
  const MotorTransaccionalSqlite(this._db);

  final Database _db;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) =>
      _db.transaction<T>((Transaction txn) => trabajo(txn));
}
