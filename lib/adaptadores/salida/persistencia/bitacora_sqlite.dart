import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/bitacora.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'marca_de_tiempo.dart';

/// La bitácora sobre la base embebida.
class BitacoraSqlite implements Bitacora {
  const BitacoraSqlite(this._db);

  final Database _db;

  @override
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow}) async {
    await insertarPropio(uow == null ? _db : uow.contexto as DatabaseExecutor, asiento);
  }

  /// Escribe algo que pasó en este equipo, y dice en cuál.
  static Future<void> insertarPropio(DatabaseExecutor donde, AsientoBitacora asiento) async {
    await donde.rawInsert(
      'INSERT INTO bitacora '
      '(id, momento, autor_id, tipo, detalle, valor_anterior, valor_nuevo, equipo) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, (SELECT equipo FROM dispositivo LIMIT 1))',
      <Object?>[
        asiento.id,
        MarcaDeTiempo.aEnteroObligatorio(asiento.momento),
        asiento.idAutor,
        asiento.tipo,
        asiento.detalle,
        asiento.valorAnterior,
        asiento.valorNuevo,
      ],
    );
  }

  /// Escribe un asiento que llegó de otro equipo, por la transacción del almacén de sincronización.
  static Future<void> insertar(DatabaseExecutor donde, AsientoBitacora asiento) async {
    await donde.insert('bitacora', <String, Object?>{
      'id': asiento.id,
      'momento': MarcaDeTiempo.aEnteroObligatorio(asiento.momento),
      'autor_id': asiento.idAutor,
      'tipo': asiento.tipo,
      'detalle': asiento.detalle,
      'valor_anterior': asiento.valorAnterior,
      'valor_nuevo': asiento.valorNuevo,
      'equipo': asiento.equipo?.clave,
    });
  }
}
