import 'package:local_auth/local_auth.dart';

import '../../../nucleo/aplicacion/puertos/salida/segundo_factor.dart';

/// El segundo factor sobre `local_auth` 3.0.2.
class SegundoFactorLocalAuth implements SegundoFactor {
  SegundoFactorLocalAuth([LocalAuthentication? autenticacionLocal])
      : _local = autenticacionLocal ?? LocalAuthentication();

  final LocalAuthentication _local;

  @override
  Future<bool> disponible() => _local.isDeviceSupported();

  @override
  Future<ResultadoSegundoFactor> solicitar(String motivo) async {
    try {
      if (!await _local.isDeviceSupported()) {
        return ResultadoSegundoFactor.noConfigurado;
      }

      final bool concedido = await _local.authenticate(
        localizedReason: motivo,
        biometricOnly: false,
      );

      return concedido
          ? ResultadoSegundoFactor.concedido
          : ResultadoSegundoFactor.negado;
    } on LocalAuthException catch (error) {
      return _traducir(error.code);
    }
  }

  /// La tabla de traducción.
  ResultadoSegundoFactor _traducir(LocalAuthExceptionCode codigo) {
    return switch (codigo) {
      LocalAuthExceptionCode.noCredentialsSet ||
      LocalAuthExceptionCode.noBiometricsEnrolled ||
      LocalAuthExceptionCode.noBiometricHardware =>
        ResultadoSegundoFactor.noConfigurado,

      LocalAuthExceptionCode.temporaryLockout ||
      LocalAuthExceptionCode.biometricLockout ||
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
        ResultadoSegundoFactor.bloqueadoTemporalmente,

      LocalAuthExceptionCode.uiUnavailable =>
        ResultadoSegundoFactor.bloqueadoTemporalmente,

      _ => ResultadoSegundoFactor.negado,
    };
  }
}
