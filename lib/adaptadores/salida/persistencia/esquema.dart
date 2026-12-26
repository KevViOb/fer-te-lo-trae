import 'package:sqflite_common/sqlite_api.dart';

import 'marca_de_tiempo.dart';
import 'secuencia_de_clientes_sqlite.dart';
import 'versiones_previas.dart';

/// El esquema de la base embebida.
class Esquema {
  const Esquema._();

  static const int version = 21;

  /// Con qué se abre la base, para que la prueba abra con lo mismo que producción.
  static OpenDatabaseOptions get opciones => OpenDatabaseOptions(
        version: version,
        onCreate: crear,
        onUpgrade: migrar,
        onDowngrade: onDatabaseVersionChangeError,
      );

  /// Construye el esquema hasta [version], pasando por todas las migraciones.
  static Future<void> crear(Database db, int version) async {
    await _version1(db);
    await migrar(db, 1, version);
  }

  /// Lo que trajo la versión 1.
  static Future<void> _version1(Database db) async {
    await db.execute('''
      CREATE TABLE usuarios (
        id                TEXT PRIMARY KEY,
        nombre            TEXT NOT NULL UNIQUE,
        rol               TEXT NOT NULL,
        algoritmo         TEXT NOT NULL,
        iteraciones       INTEGER NOT NULL,
        sal               BLOB NOT NULL,
        hash              BLOB NOT NULL,
        intentos_fallidos INTEGER NOT NULL DEFAULT 0,
        bloqueado_hasta   INTEGER
      )
    ''');

    await db.execute('''
      CREATE TABLE bitacora (
        id       TEXT PRIMARY KEY,
        momento  INTEGER NOT NULL,
        autor_id TEXT,
        tipo     TEXT NOT NULL,
        detalle  TEXT NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_bitacora_momento ON bitacora (momento)');
  }

  /// Lleva el esquema de [desde] a [hasta], un escalón por vez.
  static Future<void> migrar(Database db, int desde, int hasta) async {
    if (desde < 2 && hasta >= 2) {
      await _numeracion(db);
    }
    if (desde < 3 && hasta >= 3) {
      await _clientes(db);
    }
    if (desde < 4 && hasta >= 4) {
      await _documentos(db);
    }
    if (desde < 5 && hasta >= 5) {
      await _pagos(db);
    }
    if (desde < 6 && hasta >= 6) {
      await _documentosConVencimiento(db);
    }
    if (desde < 7 && hasta >= 7) {
      await _enlaceConLaCotizacion(db);
    }
    if (desde < 8 && hasta >= 8) {
      await _cuentasPorCobrar(db);
    }
    if (desde < 9 && hasta >= 9) {
      await _abonos(db);
    }
    if (desde < 10 && hasta >= 10) {
      await _indiceDeCuentasPorCliente(db);
    }
    if (desde < 11 && hasta >= 11) {
      await _indiceDeAbonosPorDia(db);
    }
    if (desde < 12 && hasta >= 12) {
      await _autorDelAbono(db);
    }
    if (desde < 13 && hasta >= 13) {
      await _anulaciones(db);
    }
    if (desde < 14 && hasta >= 14) {
      await _montoPorDevolver(db);
    }
    if (desde < 15 && hasta >= 15) {
      await _recuperacionYPropietarioUnico(db);
    }
    if (desde < 16 && hasta >= 16) {
      await _correcciones(db);
    }
    if (desde < 17 && hasta >= 17) {
      await _datosQueSeJuntan(db);
    }
    if (desde < 18 && hasta >= 18) {
      await _equipoDeCadaAsiento(db);
    }
    if (desde < 19 && hasta >= 19) {
      await _modoSoporte(db);
    }
    if (desde < 20 && hasta >= 20) {
      await _ingreso(db);
    }
    if (desde < 21 && hasta >= 21) {
      await _equiposConocidos(db);
    }
  }

  /// La versión 21.
  static Future<void> _equiposConocidos(Database db) =>
      db.execute('CREATE TABLE equipos_conocidos (id TEXT PRIMARY KEY NOT NULL)');

  /// La versión 20.
  static Future<void> _ingreso(Database db) => db.execute('''
      CREATE TABLE ingreso (
        unico             INTEGER PRIMARY KEY CHECK (unico = 1),
        ultimo_usuario_id TEXT,
        con_equipo_id     TEXT,
        contrasena_en     INTEGER,
        CHECK ((con_equipo_id IS NULL) = (contrasena_en IS NULL))
      )
    ''');

  /// La versión 19.
  static Future<void> _modoSoporte(Database db) => db.execute('''
      CREATE TABLE modo_soporte (
        unico             INTEGER PRIMARY KEY CHECK (unico = 1),
        algoritmo         TEXT NOT NULL,
        iteraciones       INTEGER NOT NULL,
        sal               BLOB NOT NULL,
        hash              BLOB NOT NULL,
        activado_en       INTEGER NOT NULL,
        vence_en          INTEGER NOT NULL,
        visto_en          INTEGER NOT NULL,
        intentos_fallidos INTEGER NOT NULL DEFAULT 0,
        bloqueado_hasta   INTEGER
      )
    ''');

  /// La versión 18.
  static Future<void> _equipoDeCadaAsiento(Database db) =>
      db.execute('ALTER TABLE bitacora ADD COLUMN equipo TEXT');

  /// Anota a cuáles versiones reemplazó cada factura corregida o anulada antes de la 17.
  static Future<void> _versionesYaReemplazadas(Database db) async {
    final List<Map<String, Object?>> filas = await db.rawQuery(
      'SELECT id, fecha_hora, corregida_en, estado FROM documentos '
      "WHERE tipo = 'FACTURA' AND (corregida_en IS NOT NULL OR estado = 'ANULADA')",
    );
    for (final Map<String, Object?> fila in filas) {
      final DateTime? corregida = MarcaDeTiempo.aFecha(fila['corregida_en']);
      await db.update(
        'documentos',
        <String, Object?>{
          'versiones_previas': VersionesPrevias.escribir(<DateTime>[
            MarcaDeTiempo.aFechaObligatoria(fila['fecha_hora']!),

            if (fila['estado'] == 'ANULADA') ?corregida,
          ]),
        },
        where: 'id = ?',
        whereArgs: <Object?>[fila['id']],
      );
    }
  }

  /// La versión 17.
  static Future<void> _datosQueSeJuntan(Database db) async {
    await db.execute('ALTER TABLE clientes ADD COLUMN modificado_en INTEGER');
    await db.execute('ALTER TABLE clientes ADD COLUMN versiones_previas TEXT');
    await db.execute('ALTER TABLE documentos ADD COLUMN versiones_previas TEXT');
    await _versionesYaReemplazadas(db);
    await db.execute('ALTER TABLE abonos ADD COLUMN cliente_id TEXT');
    await db.execute(
      'UPDATE abonos SET cliente_id = '
      '(SELECT c.cliente_id FROM cuentas_por_cobrar c WHERE c.id = abonos.cuenta_id)',
    );
    await db.execute(
      'ALTER TABLE cuentas_por_cobrar ADD COLUMN cobrado_de_mas INTEGER NOT NULL DEFAULT 0',
    );
    await db.execute('DROP INDEX idx_documentos_cotizacion_origen');
    await db.execute(
      'CREATE INDEX idx_documentos_cotizacion_origen ON documentos(cotizacion_origen_id)',
    );
  }

  /// La versión 16.
  static Future<void> _correcciones(Database db) async {
    await db.execute('ALTER TABLE documentos ADD COLUMN corregida_en INTEGER');
    await db.execute('ALTER TABLE bitacora ADD COLUMN valor_anterior TEXT');
    await db.execute('ALTER TABLE bitacora ADD COLUMN valor_nuevo TEXT');
  }

  /// La versión 15.
  static Future<void> _recuperacionYPropietarioUnico(Database db) async {
    await db.execute('''
      CREATE TABLE recuperacion (
        unico             INTEGER PRIMARY KEY CHECK (unico = 1),
        algoritmo         TEXT NOT NULL,
        iteraciones       INTEGER NOT NULL,
        sal               BLOB NOT NULL,
        hash              BLOB NOT NULL,
        intentos_fallidos INTEGER NOT NULL DEFAULT 0,
        bloqueado_hasta   INTEGER,
        creada_en         INTEGER NOT NULL
      )
    ''');
    await db.execute(
      "CREATE UNIQUE INDEX idx_usuarios_un_propietario ON usuarios(rol) WHERE rol = 'propietario'",
    );
  }

  /// La versión 14.
  static Future<void> _montoPorDevolver(Database db) async {
    await db.execute('ALTER TABLE anulaciones ADD COLUMN monto_por_devolver INTEGER');
  }

  /// La versión 13.
  static Future<void> _anulaciones(Database db) async {
    await db.execute('''
      CREATE TABLE anulaciones (
        id TEXT PRIMARY KEY,
        documento_id TEXT NOT NULL,
        usuario_id TEXT NOT NULL,
        motivo TEXT NOT NULL,
        fecha_hora INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX idx_anulaciones_documento ON anulaciones(documento_id)',
    );
  }

  /// La versión 12.
  static Future<void> _autorDelAbono(Database db) async {
    await db.execute('ALTER TABLE abonos ADD COLUMN usuario_id TEXT');
  }

  /// La versión 11.
  static Future<void> _indiceDeAbonosPorDia(Database db) async {
    await db.execute('CREATE INDEX idx_abonos_dia_contable ON abonos(dia_contable)');
  }

  /// La versión 10.
  static Future<void> _indiceDeCuentasPorCliente(Database db) async {
    await db.execute(
      'CREATE INDEX idx_cuentas_cliente ON cuentas_por_cobrar(cliente_id)',
    );
  }

  /// La versión 9.
  static Future<void> _abonos(Database db) async {
    await db.execute('''
      CREATE TABLE abonos (
        id                 TEXT    PRIMARY KEY,
        cuenta_id          TEXT    NOT NULL REFERENCES cuentas_por_cobrar(id) ON DELETE CASCADE,
        forma              TEXT    NOT NULL,
        monto              INTEGER NOT NULL,
        efectivo_entregado INTEGER,
        referencia         TEXT,
        fecha_hora         INTEGER NOT NULL,
        dia_contable       TEXT    NOT NULL
      )
    ''');

    await db.execute('CREATE INDEX idx_abonos_cuenta ON abonos(cuenta_id)');
  }

  /// La versión 8.
  static Future<void> _cuentasPorCobrar(Database db) async {
    await db.execute('''
      CREATE TABLE cuentas_por_cobrar (
        id             TEXT PRIMARY KEY,
        documento_id   TEXT NOT NULL,
        cliente_id     TEXT NOT NULL,
        monto_original INTEGER NOT NULL,
        saldo          INTEGER NOT NULL,
        estado         TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX idx_cuentas_documento '
      'ON cuentas_por_cobrar(documento_id)',
    );
  }

  /// La versión 7.
  static Future<void> _enlaceConLaCotizacion(Database db) async {
    await db.execute('ALTER TABLE documentos ADD COLUMN cotizacion_origen_id TEXT');
    await db.execute(
      'CREATE UNIQUE INDEX idx_documentos_cotizacion_origen '
      'ON documentos(cotizacion_origen_id)',
    );
  }

  /// La versión 6.
  static Future<void> _documentosConVencimiento(Database db) async {
    await db.execute('''
      CREATE TABLE documentos_nuevo (
        id               TEXT    PRIMARY KEY,
        tipo             TEXT    NOT NULL,
        serie            TEXT    NOT NULL,
        numero           INTEGER NOT NULL,
        cliente_id       TEXT,
        usuario_id       TEXT    NOT NULL,
        dispositivo_id   TEXT    NOT NULL,
        fecha_hora       INTEGER NOT NULL,
        dia_contable     TEXT,
        estado           TEXT    NOT NULL,
        vence_el         INTEGER,
        subtotal         INTEGER NOT NULL,
        tipo_desc_total  TEXT    NOT NULL,
        valor_desc_total INTEGER NOT NULL,
        monto_desc_total INTEGER NOT NULL,
        total            INTEGER NOT NULL,
        UNIQUE (serie, numero)
      )
    ''');

    await db.execute('''
      INSERT INTO documentos_nuevo (
        id, tipo, serie, numero, cliente_id, usuario_id, dispositivo_id, fecha_hora,
        dia_contable, estado, subtotal, tipo_desc_total, valor_desc_total, monto_desc_total,
        total
      )
      SELECT
        id, tipo, serie, numero, cliente_id, usuario_id, dispositivo_id, fecha_hora,
        dia_contable, estado, subtotal, tipo_desc_total, valor_desc_total, monto_desc_total,
        total
      FROM documentos
    ''');

    await db.execute('DROP TABLE documentos');
    await db.execute('ALTER TABLE documentos_nuevo RENAME TO documentos');

    await db.execute(
      'CREATE INDEX idx_documentos_dia_contable ON documentos(dia_contable)',
    );
  }

  static Future<void> _pagos(Database db) async {
    await db.execute('''
      CREATE TABLE pagos (
        id                 TEXT    PRIMARY KEY,
        documento_id       TEXT    NOT NULL REFERENCES documentos(id) ON DELETE CASCADE,
        orden              INTEGER NOT NULL,
        forma              TEXT    NOT NULL,
        monto              INTEGER NOT NULL,
        efectivo_entregado INTEGER,
        referencia         TEXT,
        fecha_hora         INTEGER NOT NULL,
        UNIQUE (documento_id, orden)
      )
    ''');

    await db.execute('CREATE INDEX idx_pagos_documento ON pagos(documento_id)');
  }

  static Future<void> _documentos(Database db) async {
    await db.execute('''
      CREATE TABLE documentos (
        id               TEXT    PRIMARY KEY,
        tipo             TEXT    NOT NULL,
        serie            TEXT    NOT NULL,
        numero           INTEGER NOT NULL,
        cliente_id       TEXT,
        usuario_id       TEXT    NOT NULL,
        dispositivo_id   TEXT    NOT NULL,
        fecha_hora       INTEGER NOT NULL,
        dia_contable     TEXT    NOT NULL,
        estado           TEXT    NOT NULL,
        subtotal         INTEGER NOT NULL,
        tipo_desc_total  TEXT    NOT NULL,
        valor_desc_total INTEGER NOT NULL,
        monto_desc_total INTEGER NOT NULL,
        total            INTEGER NOT NULL,
        UNIQUE (serie, numero)
      )
    ''');

    await db.execute('''
      CREATE TABLE lineas_documento (
        id              TEXT    PRIMARY KEY,
        documento_id    TEXT    NOT NULL REFERENCES documentos(id) ON DELETE CASCADE,
        orden           INTEGER NOT NULL,
        tipo            TEXT    NOT NULL,
        descripcion     TEXT    NOT NULL,
        talla           TEXT,
        color           TEXT,
        marca           TEXT,
        detalle         TEXT,
        cantidad        INTEGER NOT NULL,
        precio_unitario INTEGER NOT NULL,
        tipo_descuento  TEXT    NOT NULL,
        valor_descuento INTEGER NOT NULL,
        monto_descuento INTEGER NOT NULL,
        subtotal        INTEGER NOT NULL,
        UNIQUE (documento_id, orden)
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_documentos_dia_contable ON documentos(dia_contable)',
    );
    await db.execute(
      'CREATE INDEX idx_lineas_documento ON lineas_documento(documento_id)',
    );
  }

  static Future<void> _clientes(Database db) async {
    await db.execute('''
      CREATE TABLE clientes (
        id        TEXT    PRIMARY KEY,
        codigo    INTEGER NOT NULL UNIQUE,
        nombre    TEXT    NOT NULL,
        whatsapp  TEXT,
        correo    TEXT,
        creado_en INTEGER NOT NULL
      )
    ''');

    final List<Map<String, Object?>> equipo = await db.query(
      'dispositivo',
      columns: <String>['bloque_desde'],
      limit: 1,
    );
    if (equipo.isEmpty) {
      return;
    }

    await db.insert('secuencias', <String, Object?>{
      'serie': SecuenciaDeClientesSqlite.clave,
      'ultimo_asignado': (equipo.first['bloque_desde']! as int) - 1,
    });
  }

  static Future<void> _numeracion(Database db) async {
    await db.execute('''
      CREATE TABLE dispositivo (
        id           TEXT    PRIMARY KEY,
        unico        INTEGER NOT NULL UNIQUE CHECK (unico = 1),
        equipo       TEXT    NOT NULL,
        bloque_desde INTEGER NOT NULL,
        bloque_hasta INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE secuencias (
        serie           TEXT    PRIMARY KEY,
        ultimo_asignado INTEGER NOT NULL
      )
    ''');
  }
}
