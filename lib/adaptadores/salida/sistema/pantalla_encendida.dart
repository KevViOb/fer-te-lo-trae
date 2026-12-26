import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Impide que Android apague solo la pantalla, poniendo y quitando `FLAG_KEEP_SCREEN_ON` desde
/// `MainActivity`.
class PantallaEncendida {
  /// El mismo nombre que declara `MainActivity.kt`.
  static const MethodChannel canal = MethodChannel('cr.fertelotrae.facturacion/pantalla');

  Future<void> pedir(bool encendida) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    await canal.invokeMethod<void>(encendida ? 'mantener' : 'soltar');
  }
}
