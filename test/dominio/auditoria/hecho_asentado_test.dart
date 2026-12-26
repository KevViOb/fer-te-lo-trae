import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

HechoAsentado _hecho(
  String detalle, {
  String tipo = AsientoDeCorreccion.facturaAnulada,
  String? autor,
}) =>
    HechoAsentado(
      id: 'h',
      momento: DateTime.utc(2026, 12, 1),
      tipo: tipo,
      detalle: detalle,
      idAutor: autor,
      equipo: null,
      tieneValores: false,
    );

void main() {
  test('sale entero, aunque imite lo que escribe la aplicación', () {
    final HechoAsentado hecho =
        _hecho('Factura F-0001 anulada. Motivo: Se cobró mal. Motivo: otro. Total nuevo: ₡1');

    expect(hecho.motivo, 'Se cobró mal. Motivo: otro. Total nuevo: ₡1');
    expect(hecho.detalleSinMotivo, 'Factura F-0001 anulada');
  });

  test('sin motivo, o de un tipo que no lo lleva, el detalle queda entero', () {
    for (final HechoAsentado hecho in <HechoAsentado>[
      _hecho('Factura F-0001 anulada'),
      _hecho(''),
      _hecho('Se creó a Ana. Motivo: ninguno', tipo: AsientoDeUsuarios.creado),
    ]) {
      expect(hecho.motivo, isNull);
      expect(hecho.detalleSinMotivo, hecho.detalle);
    }
  });

  test('de qué trata: su documento o su cliente, y nunca lo que diga el motivo', () {
    for (final (String tipo, String detalle, String? trata) in <(String, String, String?)>[
      (AsientoDeCorreccion.facturaAnulada, 'Factura F-0001 anulada. Motivo: era la F-0002', 'F-0001'),
      (AsientoDeCorreccion.facturaAnulada, 'Anulada. Motivo: era la F-0002', null),
      (AsientoDeSincronizacion.cotizacionRepetida, 'C-12345 se vendió dos veces', 'C-12345'),
      (AsientoDeClientes.corregido, '0034', '0034'),
      (AsientoDeSincronizacion.clienteCambiado, 'Cliente 0034: llegó corregido', '0034'),
      (AsientoDeUsuarios.creado, 'Se creó a la colaboradora, Ana', null),
    ]) {
      expect(_hecho(detalle, tipo: tipo).deQueTrata, trata, reason: detalle);
    }
  });

  test('la marca de soporte es el autor, sea cual sea el tipo', () {
    for (final String tipo in <String>[AsientoDeSoporte.entrada, AsientoDeSeguridad.accesoDenegado]) {
      expect(_hecho('x', tipo: tipo, autor: PersonaDelNegocio.soporte.id).enModoSoporte, isTrue);
    }

    expect(
        _hecho('x', tipo: AsientoDeSoporte.activado, autor: PersonaDelNegocio.propietario.id)
            .enModoSoporte,
        isFalse);
    expect(_hecho('x', tipo: AsientoDeSoporte.codigoFallido).enModoSoporte, isFalse);
  });
}
