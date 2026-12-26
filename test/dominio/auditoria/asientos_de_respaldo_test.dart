import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';

const List<String> _nuevos = <String>[
  AsientoDeRespaldo.sacado,
  AsientoDeRespaldo.guardado,
  AsientoDeRespaldo.sinGuardar,
  AsientoDeRespaldo.restaurado,
  AsientoDeRespaldo.baseRecuperada,
  AsientoDeRespaldo.copiaFallida,
  AsientoDeRespaldo.numeracionAjustada,
  AsientoDeInstalacion.equipoNuevo,
];

void main() {
  test('restaurar, recuperar y ajustar entran en «Cambios»; los otros cinco, no', () {
    expect(_nuevos.where(tiposDeCambio.contains).toSet(), <String>{
      'respaldo.restaurado',
      'respaldo.base_recuperada',
      'respaldo.numeracion_ajustada',
    });
  });

  test('los ocho viajan al otro equipo', () {
    for (final String tipo in _nuevos) {
      expect(RegistroDeAsiento.viaja(tipo), isTrue, reason: tipo);
    }
  });
}
