import 'package:sqflite_common/sqlite_api.dart';

import '../../../nucleo/aplicacion/puertos/salida/padron_de_clientes.dart';
import '../../../nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import '../../../nucleo/aplicacion/puertos/salida/transacciones.dart';
import '../../../nucleo/dominio/cliente/buscador_de_clientes.dart';
import '../../../nucleo/dominio/cliente/cliente.dart';
import '../../../nucleo/dominio/cliente/codigo_cliente.dart';
import 'marca_de_tiempo.dart';
import 'versiones_previas.dart';

/// Los clientes del negocio, sobre la base embebida.
class RepositorioClientesSqlite implements RepositorioClientes, PadronDeClientes {
  const RepositorioClientesSqlite(this._db);

  final Database _db;

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    await donde.insert('clientes', <String, Object?>{
      'id': cliente.id,
      'codigo': cliente.codigo.valor,
      'nombre': cliente.nombre,
      'whatsapp': cliente.whatsapp,
      'correo': cliente.correo,
      'creado_en': MarcaDeTiempo.aEnteroObligatorio(cliente.creadoEn),
      'modificado_en': MarcaDeTiempo.aEntero(cliente.modificadoEn),
    });
  }

  /// No toca la columna del código, y el nombre del método lo dice.
  @override
  Future<void> actualizarDatos(
    Cliente cliente, {
    required Cliente leido,
    required UnidadDeTrabajo uow,
  }) async {
    final DatabaseExecutor donde = uow.contexto as DatabaseExecutor;
    final int? modificadoAntes = MarcaDeTiempo.aEntero(leido.modificadoEn);
    final int escritas = await donde.update(
      'clientes',
      <String, Object?>{
        'nombre': cliente.nombre,
        'whatsapp': cliente.whatsapp,
        'correo': cliente.correo,
        'modificado_en': MarcaDeTiempo.aEntero(cliente.modificadoEn),
        'versiones_previas': await VersionesPrevias.sumando(
          leido.marca,
          tabla: 'clientes',
          id: cliente.id,
          donde: donde,
        ),
      },
      where: 'id = ? AND nombre = ? '
          'AND ${leido.whatsapp == null ? 'whatsapp IS NULL' : 'whatsapp = ?'} '
          'AND ${leido.correo == null ? 'correo IS NULL' : 'correo = ?'} '
          'AND ${modificadoAntes == null ? 'modificado_en IS NULL' : 'modificado_en = ?'}',
      whereArgs: <Object?>[
        cliente.id,
        leido.nombre,
        ?leido.whatsapp,
        ?leido.correo,
        ?modificadoAntes,
      ],
    );
    if (escritas > 0) {
      return;
    }
    final Cliente? actual = await _leer(donde, cliente.id);
    if (actual == null) {
      throw ClienteNoEncontrado(cliente.id);
    }
    throw ClienteCambiado(actual);
  }

  @override
  Future<Cliente?> porId(String id) => _leer(_db, id);

  static Future<Cliente?> _leer(DatabaseExecutor donde, String id) async {
    final List<Map<String, Object?>> filas = await donde.query(
      'clientes',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (filas.isEmpty) {
      return null;
    }
    return _desdeFila(filas.first);
  }

  @override
  Future<List<Cliente>> buscar(String texto) async {
    if (!BuscadorDeClientes.hayQueBuscar(texto)) {
      return const <Cliente>[];
    }

    return BuscadorDeClientes(await todos()).buscar(texto);
  }

  @override
  Future<List<Cliente>> todos() async =>
      (await _db.query('clientes')).map(_desdeFila).toList();

  static Cliente _desdeFila(Map<String, Object?> fila) => Cliente(
        id: fila['id']! as String,
        codigo: CodigoCliente(fila['codigo']! as int),
        nombre: fila['nombre']! as String,
        whatsapp: fila['whatsapp'] as String?,
        correo: fila['correo'] as String?,
        creadoEn: MarcaDeTiempo.aFechaObligatoria(fila['creado_en']!),
        modificadoEn: MarcaDeTiempo.aFecha(fila['modificado_en']),
      );
}
