import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const String _res = 'android/app/src/main/res';

/// Ancho, y qué parte de los píxeles es del turquesa de la mariposa.
Future<(int, double)> _mirar(Uint8List png) async {
  final ui.Image imagen = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
  final ByteData puntos = (await imagen.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
  int turquesa = 0;
  for (int i = 0; i < puntos.lengthInBytes; i += 4) {
    final int r = puntos.getUint8(i), g = puntos.getUint8(i + 1), b = puntos.getUint8(i + 2);
    if (puntos.getUint8(i + 3) > 200 && r < 130 && g > 170 && b > 150) {
      turquesa++;
    }
  }
  return (imagen.width, turquesa / (imagen.width * imagen.height));
}

void main() {
  const Map<String, int> densidades = <String, int>{
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };

  test('Android: el ícono adaptativo va en dos capas', () {
    final String xml = File('$_res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
    expect(xml, contains('<background android:drawable="@color/ic_launcher_background"'));
    expect(xml, contains('<foreground android:drawable="@mipmap/ic_launcher_foreground"'));
    expect(File('$_res/values/ic_launcher_background.xml').readAsStringSync(),
        contains('#000000'));
  });

  test('Android: la aplicación usa ese ícono, y no el del sistema', () {
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains('android:icon="@mipmap/ic_launcher"'));
  });

  test('Android: en cada densidad, la mariposa en el de respaldo y en la capa de adelante',
      () async {
    for (final MapEntry<String, int> d in densidades.entries) {
      for (final (String nombre, int lado) in <(String, int)>[
        ('ic_launcher', d.value),
        ('ic_launcher_foreground', d.value * 9 ~/ 4),
      ]) {
        final File archivo = File('$_res/mipmap-${d.key}/$nombre.png');
        final (int ancho, double turquesa) = await _mirar(archivo.readAsBytesSync());
        expect(ancho, lado, reason: archivo.path);

        expect(turquesa, greaterThan(0.1), reason: archivo.path);
      }
    }
  });

  test('Windows: el .ico trae sus tamaños, todos con la mariposa', () async {
    final Uint8List bytes = File('windows/runner/resources/app_icon.ico').readAsBytesSync();
    final ByteData ico = ByteData.sublistView(bytes);
    final int cuantos = ico.getUint16(4, Endian.little);
    final List<int> lados = <int>[];
    for (int i = 0; i < cuantos; i++) {
      final int entrada = 6 + 16 * i;
      final int lado = bytes[entrada] == 0 ? 256 : bytes[entrada];
      lados.add(lado);
      final int largo = ico.getUint32(entrada + 8, Endian.little);
      final int desde = ico.getUint32(entrada + 12, Endian.little);
      final (int ancho, double turquesa) =
          await _mirar(bytes.sublist(desde, desde + largo));
      expect(ancho, lado);
      expect(turquesa, greaterThan(0.1), reason: 'el de $lado');
    }
    expect(lados..sort(), <int>[16, 24, 32, 48, 64, 128, 256]);
  });
}
