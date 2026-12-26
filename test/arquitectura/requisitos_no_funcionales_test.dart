import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

/// Archivos de `lib/` autorizados a hablar por red.
const Set<String> _autorizadosARed = <String>{
  'lib/adaptadores/salida/sincronizacion/busqueda_en_la_red.dart',
  'lib/adaptadores/salida/sincronizacion/conexion_por_red_local.dart',
  'lib/adaptadores/salida/sincronizacion/espera_por_red_local.dart',
  'lib/adaptadores/salida/sincronizacion/red_local.dart',
  'lib/adaptadores/salida/sincronizacion/transporte_por_red_local.dart',
};

/// Señales de que un archivo habla por red.
const List<String> _senalesDeRed = <String>[
  'package:http/',
  'package:dio/',
  'package:web_socket_channel/',
  'HttpClient',
  'Socket.connect',
  'Socket.startConnect',
  'ServerSocket',
  'RawDatagramSocket',
  'InternetAddress',
  'NetworkInterface',
];

/// Las dependencias que el proyecto declara, con el motivo por el que cada una entró registrado en
/// `pubspec.yaml`.
const Set<String> _dependenciasDeclaradas = <String>{
  'flutter',

  'flutter_localizations',
  'cupertino_icons',
  'pdf',
  'printing',
  'sqflite',
  'sqflite_common_ffi',
  'sqflite_common',
  'path_provider',
  'cryptography',
  'local_auth',
  'uuid',
  'flutter_test',

  'archive',

  'file_picker',
  'flutter_lints',
};

List<File> _dartsDeLib() {
  return Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((File f) => f.path.endsWith('.dart'))
      .toList();
}

String _relativa(File f) => f.path.replaceAll(r'\', '/');

/// Lo que en [codigo] reescribiría o borraría un asiento, en cualquiera de las formas de SQLite y
/// de sqflite.
List<String> _reescrituras(String codigo) {
  final String junto = codigo.replaceAll(RegExp(r"""(?<=[\s\w)\]])['"]\s*['"](?=[\s\w(\[])"""), '');
  const String tabla = r'(?:[`"\[]?\w+[`"\]]?\s*\.\s*)?[`"\[]?(?:bitacora\b|\$)';
  return <String>[
    for (final String forma in <String>[
      r'\bUPDATE(?:\s+OR\s+\w+)?\s+' + tabla,
      r'\bDELETE\s+FROM\s+' + tabla,
      r'\bDROP\s+TABLE(?:\s+IF\s+EXISTS)?\s+' + tabla,
      r'\bREPLACE\s+INTO\s+' + tabla,
      r'\bALTER\s+TABLE\s+' + tabla + r'(?![`"\]]?\s+ADD\s+COLUMN)',
      r'\bINSERT(?:\s+OR\s+\w+)?\s+INTO\s+' + tabla + r'[^;]*?\bDO\s+UPDATE\b',
      r'\bCREATE\s+TABLE\s+' + tabla + r'[^;]*?\bON\s+CONFLICT\s+REPLACE\b',

      r"""\.(?:insert|update)\(\s*(?:['"]bitacora['"]|[A-Za-z_]\w*\s*,)[^;]*?\bconflictAlgorithm\b""",
      r"""\.(?:update|delete)\(\s*['"]bitacora['"]""",
    ])
      for (final RegExpMatch m in RegExp(forma, caseSensitive: false).allMatches(junto)) m.group(0)!,
  ];
}

void main() {
  group('todo funciona sin conexión, salvo la sincronización', () {
    test('ningún archivo del proyecto habla por red', () {
      final List<String> infractores = <String>[];

      for (final File archivo in _dartsDeLib()) {
        final String ruta = _relativa(archivo);
        if (_autorizadosARed.any(ruta.endsWith)) {
          continue;
        }
        final String codigo = sinComentarios(archivo.readAsStringSync());
        for (final String senal in _senalesDeRed) {
          if (codigo.contains(senal)) {
            infractores.add('$ruta usa $senal');
          }
        }
      }

      expect(
        infractores,
        isEmpty,
        reason: 'El requisito no funcional exige que todas las funciones operen sin conexión. Si esto es el '
            'transporte de sincronización, agregá su archivo a _autorizadosARed; si no, es '
            'una función que dejó de andar en modo avión.\n${infractores.join('\n')}',
      );
    });
  });

  group('la bitácora no se modifica ni se borra desde la aplicación', () {
    test('el puerto solo ofrece asentar', () {
      final String puerto = sinComentarios(
          File('lib/nucleo/aplicacion/puertos/salida/bitacora.dart').readAsStringSync());

      final Iterable<String> metodos = RegExp(r'Future<[^>]*>\s+(\w+)\(')
          .allMatches(puerto)
          .map((RegExpMatch m) => m.group(1)!);

      expect(
        metodos.toSet(),
        <String>{'asentar'},
        reason: 'El puerto Bitacora ganó un método. Si permite modificar o borrar, el requisito no funcional '
            'dejó de cumplirse: una bitácora que se puede editar no es constancia de nada.',
      );
    });

    test('el de lectura solo ofrece leer', () {
      final String puerto = sinComentarios(
          File('lib/nucleo/aplicacion/puertos/salida/registro_de_hechos.dart').readAsStringSync());

      expect(
        RegExp(r'(\w+)\(').allMatches(puerto).map((RegExpMatch m) => m.group(1)).toSet(),
        <String>{'entre', 'valoresDe', 'nombresDePersonas', 'nombresDeClientes'},
      );
      final String adaptador = sinComentarios(
          File('lib/adaptadores/salida/persistencia/registro_de_hechos_sqlite.dart')
              .readAsStringSync());
      expect(
        RegExp(r'_db\s*\.\s*(\w+)').allMatches(adaptador).map((RegExpMatch m) => m.group(1)).toSet(),
        <String>{'rawQuery'},
        reason: 'Este adaptador no tiene por qué escribir.',
      );
    });

    test('ninguna sentencia de lib/ actualiza, borra ni reemplaza asientos', () {
      final List<String> infractores = <String>[];
      final Set<String> actualizadas = <String>{};
      for (final File archivo in _dartsDeLib()) {
        final String codigo = sinComentarios(archivo.readAsStringSync());
        final String ruta = _relativa(archivo);
        infractores.addAll(_reescrituras(codigo).map((String m) => '$ruta: $m'));

        for (final RegExpMatch m in RegExp(r'\.update\(\s*([^,]+),').allMatches(codigo)) {
          actualizadas.add(m.group(1)!.trim());
        }
      }

      expect(infractores, isEmpty, reason: 'La bitácora es de solo inserción.');
      expect(actualizadas, contains("'documentos'"), reason: 'No se encontró ningún update(');
      expect(
        actualizadas.where((String tabla) => !RegExp(r"^'\w+'$").hasMatch(tabla) || tabla == "'bitacora'"),
        isEmpty,
        reason: 'Una tabla que llega en una variable podría ser la bitácora: escribirla a mano.',
      );
    });

    test('la red ve cada forma de reescribir un asiento', () {
      for (final String sentencia in <String>[
        "rawUpdate('UPDATE bitacora SET detalle = ?');",
        "rawUpdate('update or ignore bitacora SET detalle = ?');",
        "rawUpdate('UPDATE OR REPLACE bitacora SET detalle = ?');",
        "rawUpdate('UPDATE OR ROLLBACK main.bitacora SET detalle = ?');",
        "rawUpdate('UPDATE OR ABORT \"bitacora\" SET detalle = ?');",
        "rawUpdate('UPDATE OR FAIL [bitacora] SET detalle = ?');",
        "rawUpdate('UPDATE ' 'bitacora SET detalle = ?');",
        "rawUpdate('UPDATE OR IGNORE \$tabla SET detalle = ?');",
        "rawInsert('INSERT OR REPLACE INTO bitacora (id) VALUES (?)');",
        "rawInsert('REPLACE INTO bitacora (id) VALUES (?)');",
        "rawInsert('INSERT INTO bitacora (id) VALUES (?) ON CONFLICT(id) DO UPDATE SET id = 1');",
        "rawInsert('INSERT INTO bitacora (id) VALUES (?) '\n    'ON CONFLICT DO UPDATE SET id = 1');",
        "rawInsert('INSERT OR IGNORE INTO \$tabla (id) VALUES (?) ON CONFLICT(id) do update SET id = 1');",
        "db.execute('CREATE TABLE bitacora (id TEXT PRIMARY KEY ON CONFLICT REPLACE)');",
        "rawDelete('DELETE FROM main.bitacora');",
        "db.execute('DROP TABLE IF EXISTS bitacora');",
        "db.execute('ALTER TABLE bitacora RENAME TO otra');",
        "db.insert('bitacora', fila, conflictAlgorithm: ConflictAlgorithm.replace);",
        "lote.insert(\"bitacora\", fila, conflictAlgorithm: ConflictAlgorithm.ignore);",
        "db.insert(tabla, fila, conflictAlgorithm: ConflictAlgorithm.replace);",
        "db.update('bitacora', fila, conflictAlgorithm: ConflictAlgorithm.replace);",
        "db.delete('bitacora');",
      ]) {
        expect(_reescrituras(sentencia), isNotEmpty, reason: sentencia);
      }
      for (final String sentencia in <String>[
        "rawInsert('INSERT INTO bitacora (id) VALUES (?)');",
        "db.insert('bitacora', fila);",
        "db.execute('ALTER TABLE bitacora ADD COLUMN valor TEXT');",
        "rawUpdate('UPDATE documentos SET estado = ?');",
        "db.insert('clientes', fila, conflictAlgorithm: ConflictAlgorithm.ignore);",
      ]) {
        expect(_reescrituras(sentencia), isEmpty, reason: sentencia);
      }
    });

    test('ningún archivo actualiza ni borra sobre la tabla bitacora', () {
      final List<String> infractores = <String>[];

      for (final File archivo in _dartsDeLib()) {
        final String codigo = sinComentarios(archivo.readAsStringSync());
        if (!codigo.contains('bitacora')) {
          continue;
        }
        for (final String prohibido in <String>[
          'delete(',
          'rawDelete',
          'rawUpdate',
          'DELETE FROM bitacora',
          'UPDATE bitacora',
        ]) {
          if (codigo.contains(prohibido)) {
            infractores.add('${_relativa(archivo)} usa $prohibido');
          }
        }

        if (_relativa(archivo).endsWith('bitacora_sqlite.dart') &&
            codigo.contains('update(')) {
          infractores.add('${_relativa(archivo)} actualiza la bitácora');
        }
      }

      expect(infractores, isEmpty,
          reason: 'La bitácora es de solo inserción.\n${infractores.join('\n')}');
    });
  });

  group('costo cero en servicios de terceros', () {
    test('las dependencias son exactamente las declaradas', () {
      final List<String> lineas = File('pubspec.yaml').readAsLinesSync();

      bool dentro = false;
      final Set<String> encontradas = <String>{};
      for (final String linea in lineas) {
        if (linea.startsWith('dependencies:') || linea.startsWith('dev_dependencies:')) {
          dentro = true;
          continue;
        }
        if (dentro && linea.isNotEmpty && !linea.startsWith(' ')) {
          dentro = false;
        }
        if (!dentro) {
          continue;
        }
        final RegExpMatch? m = RegExp(r'^  (\w[\w_]*):').firstMatch(linea);
        if (m != null) {
          encontradas.add(m.group(1)!);
        }
      }

      expect(
        encontradas,
        _dependenciasDeclaradas,
        reason: 'Cambió la lista de dependencias. El requisito no funcional exige costo cero: ninguna '
            'librería que suponga un servicio de pago, una cuenta o una cuota. Si la nueva '
            'es gratuita, escribí su motivo en pubspec.yaml y agregala a esta prueba a '
            'propósito — no la agregues solo para que el rojo se vaya.',
      );
    });
  });
}
