import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';

import 'package:fertelotrae/adaptadores/salida/seguridad/segundo_factor_local_auth.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';

class _Sistema extends Fake implements LocalAuthentication {
  _Sistema({this.puede = true, this.confirma = false, this.falla});

  final bool puede;
  final bool confirma;
  final LocalAuthExceptionCode? falla;

  @override
  Future<bool> isDeviceSupported() async => puede;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<Object?>? authMessages,
    bool biometricOnly = false,
    bool sensitiveTransaction = true,
    bool persistAcrossBackgrounding = false,
  }) async {
    if (falla case final LocalAuthExceptionCode codigo) {
      throw LocalAuthException(code: codigo);
    }
    return confirma;
  }
}

Future<ResultadoSegundoFactor> _pedir(_Sistema sistema) =>
    SegundoFactorLocalAuth(sistema).solicitar('probar');

void main() {
  test('el sí y el no del sistema, y el equipo sin huella ni PIN', () async {
    expect(await _pedir(_Sistema(confirma: true)), ResultadoSegundoFactor.concedido);
    expect(await _pedir(_Sistema()), ResultadoSegundoFactor.negado);
    expect(await _pedir(_Sistema(puede: false, confirma: true)),
        ResultadoSegundoFactor.noConfigurado);
  });

  test('cada código de error, y ninguno concede', () async {
    const Set<LocalAuthExceptionCode> sinConfigurar = <LocalAuthExceptionCode>{
      LocalAuthExceptionCode.noCredentialsSet,
      LocalAuthExceptionCode.noBiometricsEnrolled,
      LocalAuthExceptionCode.noBiometricHardware,
    };

    const Set<LocalAuthExceptionCode> bloqueados = <LocalAuthExceptionCode>{
      LocalAuthExceptionCode.temporaryLockout,
      LocalAuthExceptionCode.biometricLockout,
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable,
      LocalAuthExceptionCode.uiUnavailable,
    };
    for (final LocalAuthExceptionCode codigo in LocalAuthExceptionCode.values) {
      expect(
        await _pedir(_Sistema(falla: codigo)),
        sinConfigurar.contains(codigo)
            ? ResultadoSegundoFactor.noConfigurado
            : bloqueados.contains(codigo)
                ? ResultadoSegundoFactor.bloqueadoTemporalmente
                : ResultadoSegundoFactor.negado,
        reason: codigo.name,
      );
    }
  });
}
