import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Impide capturar la pantalla en Android, poniendo y quitando `FLAG_SECURE` desde `MainActivity`.
class BloqueoDeCapturas {
  /// El mismo nombre que declara `MainActivity.kt`.
  static const MethodChannel canal = MethodChannel('cr.fertelotrae.facturacion/capturas');

  int _quienes = 0;

  Future<void> pedir(bool bloquear) async {
    _quienes += bloquear ? 1 : -1;
    if (defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    await canal.invokeMethod<void>(_quienes > 0 ? 'bloquear' : 'permitir');
  }
}
