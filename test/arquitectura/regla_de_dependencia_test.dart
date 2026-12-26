import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

/// Raíz del núcleo, relativa al directorio del paquete, que es desde donde corre `flutter test`.
const String _rutaNucleo = 'lib/nucleo';

/// Prefijos de `dart:` que el núcleo no puede tocar.
const List<String> _dartProhibidas = <String>[
  'dart:io',
  'dart:ui',
  'dart:isolate',
  'dart:ffi',
  'dart:html',
  'dart:js',
  'dart:js_interop',
  'dart:mirrors',
];

/// Paquetes que el núcleo no puede importar, con el motivo que se muestra al fallar.
const Map<String, String> _paquetesProhibidos = <String, String>{
  'package:flutter/': 'el núcleo no conoce la interfaz',
  'package:flutter_localizations/': 'el núcleo no conoce la interfaz',
  'package:sqflite': 'la base embebida se alcanza por RepositorioDocumentos',
  'package:sqlite3': 'la base embebida se alcanza por RepositorioDocumentos',
  'package:pdf/': 'el documento imprimible se alcanza por GeneradorPDF',
  'package:printing/': 'el documento imprimible se alcanza por GeneradorPDF',
  'package:path_provider': 'las rutas del sistema se alcanzan por AlmacenRespaldo',
  'package:local_auth': 'el segundo factor es un mecanismo de plataforma, no una regla',
  'package:cryptography/': 'el cifrado del respaldo vive en el adaptador de respaldo',

  'package:uuid': 'el identificador entra por GeneradorIdentificadores',
};

/// Extrae el destino de cada `import` o `export` de un archivo de Dart.
Iterable<String> _destinosImportados(String fuente) sync* {
  final RegExp directiva = RegExp(
    '''^\\s*(?:import|export)\\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  for (final RegExpMatch coincidencia in directiva.allMatches(fuente)) {
    yield coincidencia.group(1)!;
  }
}

/// Devuelve el motivo por el que [destino] no puede aparecer en el núcleo, o `null` si es una
/// dependencia legítima.
String? _motivoDeRechazo(String destino) {
  for (final String prohibida in _dartProhibidas) {
    if (destino == prohibida || destino.startsWith('$prohibida/')) {
      return 'ata el núcleo a un entorno de ejecución concreto';
    }
  }

  if (destino.startsWith('package:fertelotrae/adaptadores/') ||
      RegExp(r'(^|/)adaptadores/').hasMatch(destino)) {
    return 'la dependencia apunta hacia adentro: es el adaptador el que conoce al núcleo';
  }

  for (final MapEntry<String, String> entrada in _paquetesProhibidos.entries) {
    if (destino.startsWith(entrada.key)) {
      return entrada.value;
    }
  }

  return null;
}

void main() {
  group('regla de dependencia del núcleo', () {
    late List<File> archivosDelNucleo;

    setUpAll(() {
      final Directory nucleo = Directory(_rutaNucleo);
      expect(
        nucleo.existsSync(),
        isTrue,
        reason: 'No se encontró $_rutaNucleo. `flutter test` corre desde la raíz del '
            'paquete; si esta prueba no la ve, el andamiaje está incompleto.',
      );

      archivosDelNucleo = nucleo
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();

      expect(archivosDelNucleo, isNotEmpty, reason: 'Este inventario vino vacío, así que el recorrido de abajo no miró ni un archivo y '
            'la prueba habría pasado sin comprobar nada. Es la lección: una prueba que no puede '
            'fallar no es evidencia de nada.');
    });

    test('ningún archivo del núcleo importa un adaptador, Flutter ni el sistema', () {
      final List<String> infracciones = <String>[];

      for (final File archivo in archivosDelNucleo) {
        final String ruta = archivo.path.replaceAll(r'\', '/');
        for (final String destino
            in _destinosImportados(sinComentarios(archivo.readAsStringSync()))) {
          final String? motivo = _motivoDeRechazo(destino);
          if (motivo != null) {
            infracciones.add('$ruta  ->  $destino\n      $motivo');
          }
        }
      }

      expect(
        infracciones,
        isEmpty,
        reason: 'El núcleo dejó de ser independiente. Lo que este archivo necesita se pide '
            'por un puerto de nucleo/aplicacion/puertos/salida/ y lo implementa un '
            'adaptador.\n\n${infracciones.join('\n')}\n',
      );
    });

    test('la estructura de la sección 2.3 de la arquitectura está completa', () {
      const List<String> carpetasEsperadas = <String>[
        'lib/nucleo/dominio/documento',
        'lib/nucleo/dominio/linea',
        'lib/nucleo/dominio/descuento',
        'lib/nucleo/dominio/pago',
        'lib/nucleo/dominio/cliente',
        'lib/nucleo/dominio/caja',
        'lib/nucleo/dominio/auditoria',
        'lib/nucleo/dominio/valor',
        'lib/nucleo/aplicacion/casos',
        'lib/nucleo/aplicacion/puertos/salida',
        'lib/nucleo/seguridad',

        'lib/adaptadores/entrada',
        'lib/adaptadores/salida/persistencia',
        'lib/adaptadores/salida/pdf',
        'lib/adaptadores/salida/comprobante',
        'lib/adaptadores/salida/sincronizacion',
        'lib/adaptadores/salida/respaldo',
      ];

      final List<String> faltantes = carpetasEsperadas
          .where((String ruta) => !Directory(ruta).existsSync())
          .toList();

      expect(
        faltantes,
        isEmpty,
        reason: 'Faltan carpetas de la estructura acordada:\n${faltantes.join('\n')}',
      );
    });
  });
}
