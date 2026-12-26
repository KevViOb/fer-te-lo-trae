import 'dart:io';

import '../../../nucleo/aplicacion/puertos/salida/estado_del_equipo.dart';

/// `SistemaDelEquipo` con lo que dice el sistema operativo.
class SistemaDelEquipoIo implements SistemaDelEquipo {
  const SistemaDelEquipoIo();

  /// La de `pubspec.yaml`, que en la aplicación instalada no se puede leer.
  static const String version = '1.0.0+1';

  @override
  String get versionDeLaAplicacion => version;

  /// Nunca `Platform.localHostname`.
  @override
  String get sistema => '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
}
