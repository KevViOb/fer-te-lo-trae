import 'package:sqflite_common/sqlite_api.dart';

/// Un error de la base sin la sentencia ni sus valores, que `sqflite` pone en el mensaje.
class FalloSinDatos extends DatabaseException {
  FalloSinDatos._(this._codigo) : super('la base contestó ${_codigo ?? 'sin decir por qué'}');

  final int? _codigo;

  static Future<T> de<T>(Future<T> Function() pedir) async {
    try {
      return await pedir();
    } on DatabaseException catch (error, traza) {
      Error.throwWithStackTrace(FalloSinDatos._(error.getResultCode()), traza);
    }
  }

  @override
  int? getResultCode() => _codigo;

  @override
  Object? get result => null;
}
