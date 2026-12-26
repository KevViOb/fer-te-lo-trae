import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _leer(String ruta) {
  final File archivo = File(ruta);
  expect(
    archivo.existsSync(),
    isTrue,
    reason: 'No existe $ruta. El andamiaje de plataforma está incompleto.',
  );
  return archivo.readAsStringSync();
}

void main() {
  group('hallazgo 1 — tipografía empotrada para el símbolo del colón', () {
    test('los dos pesos de Noto Sans están en el repositorio', () {
      for (final String nombre in <String>['NotoSans-Regular.ttf', 'NotoSans-Bold.ttf']) {
        final File fuente = File('assets/tipografias/$nombre');
        expect(fuente.existsSync(), isTrue, reason: 'Falta assets/tipografias/$nombre');
        expect(
          fuente.lengthSync(),
          greaterThan(100000),
          reason: '$nombre parece truncada o es un marcador de posición.',
        );
      }
    });

    test('la licencia OFL acompaña a la fuente, como la propia licencia exige', () {
      final String ofl = _leer('assets/tipografias/OFL.txt');

      expect(
        ofl,
        contains('The Noto Project Authors'),
        reason: 'El OFL.txt no es el de la distribución oficial de Noto Sans.',
      );
      expect(ofl, contains('SIL OPEN FONT LICENSE Version 1.1'));
      expect(ofl, contains('PERMISSION & CONDITIONS'));
    });

    test('pubspec declara la familia y la carpeta como recurso', () {
      final String pubspec = _leer('pubspec.yaml');
      expect(pubspec, contains('assets/tipografias/'));
      expect(pubspec, contains('family: Noto Sans'));
      expect(pubspec, contains('assets/tipografias/NotoSans-Regular.ttf'));
      expect(pubspec, contains('assets/tipografias/NotoSans-Bold.ttf'));
    });
  });

  group('hallazgo 2 — MainActivity tiene que ser un FragmentActivity', () {
    test('extiende FlutterFragmentActivity y no FlutterActivity', () {
      final String actividad =
          _leer('android/app/src/main/kotlin/cr/fertelotrae/facturacion/MainActivity.kt');

      expect(
        actividad,
        contains('FlutterFragmentActivity()'),
        reason: 'El BiometricPrompt de la decisión es un fragmento y exige un anfitrión que '
            'sea FragmentActivity. Con FlutterActivity el segundo factor falla con '
            'uiUnavailable sin decir por qué.',
      );
      expect(
        actividad.contains(': FlutterActivity()'),
        isFalse,
        reason: 'Volvió la clase base que genera flutter create.',
      );
    });
  });

  group('sin capturas donde se ve la contraseña de recuperación', () {
    test('MainActivity pone y quita FLAG_SECURE por el canal que usa Dart', () {
      final String actividad =
          _leer('android/app/src/main/kotlin/cr/fertelotrae/facturacion/MainActivity.kt');
      final String adaptador =
          _leer('lib/adaptadores/salida/sistema/bloqueo_de_capturas.dart');

      for (final String acordado in <String>[
        'cr.fertelotrae.facturacion/capturas',
      ]) {
        expect(actividad, contains(acordado));
        expect(adaptador, contains(acordado));
      }

      for (final (String metodo, String efecto) in <(String, String)>[
        ('bloquear', 'addFlags'),
        ('permitir', 'clearFlags'),
      ]) {
        expect(
          actividad,
          matches(RegExp('"$metodo"\\s*->\\s*\\{[^}]*\\b$efecto\\('
              r'WindowManager\.LayoutParams\.FLAG_SECURE\)')),
          reason: '"$metodo" tiene que llamar a $efecto',
        );
      }
    });
  });

  group('la pantalla encendida mientras se muestra el código', () {
    test('MainActivity pone y quita FLAG_KEEP_SCREEN_ON por su propio canal', () {
      final String actividad =
          _leer('android/app/src/main/kotlin/cr/fertelotrae/facturacion/MainActivity.kt');
      final String adaptador = _leer('lib/adaptadores/salida/sistema/pantalla_encendida.dart');

      expect(actividad, contains('cr.fertelotrae.facturacion/pantalla'));
      expect(adaptador, contains('cr.fertelotrae.facturacion/pantalla'));

      for (final (String metodo, String efecto) in <(String, String)>[
        ('mantener', 'addFlags'),
        ('soltar', 'clearFlags'),
      ]) {
        expect(
          actividad,
          matches(RegExp('"$metodo"\\s*->\\s*\\{[^}]*\\b$efecto\\('
              r'WindowManager\.LayoutParams\.FLAG_KEEP_SCREEN_ON\)')),
          reason: '"$metodo" tiene que llamar a $efecto',
        );
      }
    });
  });

  group('la base fuera de la copia automática de Google', () {
    const String manifiesto = 'android/app/src/main/AndroidManifest.xml';

    /// Los lugares donde una aplicación puede guardar algo.
    const List<String> dominios = <String>[
      'root',
      'file',
      'database',
      'sharedpref',
      'external',
      'device_root',
      'device_file',
      'device_database',
      'device_sharedpref',
    ];

    /// El bloque `<nombre>…</nombre>` de [xml].
    String bloque(String xml, String nombre) {
      final RegExpMatch? encontrado =
          RegExp('<$nombre>(.*?)</$nombre>', dotAll: true).firstMatch(xml);
      expect(encontrado, isNotNull, reason: 'Falta el bloque $nombre');
      return encontrado!.group(1)!;
    }

    void excluyeTodo(String cuerpo, String donde) {
      for (final String dominio in dominios) {
        expect(cuerpo, contains('<exclude domain="$dominio" path="." />'),
            reason: '$donde deja afuera de la exclusión a $dominio');
      }
      expect(cuerpo, isNot(contains('<include')), reason: donde);
    }

    test('la copia está apagada y el manifiesto apunta a las dos reglas', () {
      final String contenido = _leer(manifiesto);

      expect(contenido, contains('android:allowBackup="false"'));
      expect(contenido, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
      expect(contenido, contains('android:fullBackupContent="@xml/backup_rules"'));
    });

    test('desde Android 12 no se copia nada a la nube ni a otro equipo', () {
      final String reglas = _leer('android/app/src/main/res/xml/data_extraction_rules.xml');

      excluyeTodo(bloque(reglas, 'cloud-backup'), 'la copia en la nube');
      excluyeTodo(bloque(reglas, 'device-transfer'), 'la transferencia entre equipos');
    });

    test('hasta Android 11 tampoco', () {
      final String reglas = _leer('android/app/src/main/res/xml/backup_rules.xml');

      excluyeTodo(bloque(reglas, 'full-backup-content'), 'la copia automática');
    });
  });

  group('hallazgo 3 — el permiso de red va en el manifiesto principal', () {
    test('INTERNET está declarado en src/main y no solo en src/debug', () {
      final String manifiesto = _leer('android/app/src/main/AndroidManifest.xml');

      expect(
        manifiesto,
        contains('android.permission.INTERNET'),
        reason: 'Sin este permiso en el manifiesto principal la sincronización funciona '
            'en pruebas y falla en el APK de release que se le entrega al cliente.',
      );
    });
  });

  group('hallazgo 4 — el tráfico en claro se habilita de forma acotada', () {
    test('la aplicación apunta a network_security_config', () {
      final String manifiesto = _leer('android/app/src/main/AndroidManifest.xml');

      expect(manifiesto, contains('android:networkSecurityConfig="@xml/network_security_config"'));
      expect(
        manifiesto.contains('android:usesCleartextTraffic="true"'),
        isFalse,
        reason: 'Ese atributo abre el tráfico en claro contra cualquier destino, incluido '
            'internet. La política va en el archivo de configuración, que cierra por '
            'omisión y abre solo donde hace falta.',
      );
    });

    test('la política cierra por omisión', () {
      final String politica = _leer('android/app/src/main/res/xml/network_security_config.xml');

      expect(politica, contains('<base-config cleartextTrafficPermitted="false"'));
      expect(politica, contains('cleartextTrafficPermitted="true"'));
    });
  });

  group('minSdkVersion fijado en 24', () {
    test('está escrito como literal y no heredado de flutter.minSdkVersion', () {
      final String gradle = _leer('android/app/build.gradle.kts');

      expect(
        RegExp(r'minSdk\s*=\s*24').hasMatch(gradle),
        isTrue,
        reason: 'Heredar flutter.minSdkVersion deja que el piso se mueva solo al '
            'actualizar el SDK. 24 es Android 7.0 y quedó verificado en la sección 13.4.',
      );
    });
  });

  group('identificador de la aplicación', () {
    test('es cr.fertelotrae.facturacion, en applicationId y en namespace', () {
      final String gradle = _leer('android/app/build.gradle.kts');

      expect(
        gradle,
        contains('applicationId = "cr.fertelotrae.facturacion"'),
        reason: 'Cambiar el applicationId después de instalar hace que Android trate la '
            'aplicación como otra distinta: se instala al lado, con datos vacíos, y los '
            'datos anteriores quedan huérfanos.',
      );
      expect(gradle, contains('namespace = "cr.fertelotrae.facturacion"'));
      expect(gradle.contains('com.example'), isFalse);
    });
  });
}
