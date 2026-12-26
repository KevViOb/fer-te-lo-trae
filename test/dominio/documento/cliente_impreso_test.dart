import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';

Cliente _cliente({required int codigo, required String nombre}) => Cliente(
      id: 'uuid-que-el-papel-no-imprime',
      codigo: CodigoCliente(codigo),
      nombre: nombre,
      creadoEn: DateTime.utc(2026, 9, 14, 15),
    );

void main() {
  group('ClienteImpreso — el código y el nombre, ya presentados', () {
    test('el código sale con sus ceros, como en la pantalla', () {
      final ClienteImpreso impreso = ClienteImpreso.de(_cliente(codigo: 7, nombre: 'Ana Pérez'));

      expect(impreso.codigo, '0007');
    });

    test('el nombre sale tal como quedó registrado, con sus tildes', () {
      final ClienteImpreso impreso =
          ClienteImpreso.de(_cliente(codigo: 8001, nombre: 'José Muñoz'));

      expect(impreso.nombre, 'José Muñoz');
      expect(impreso.codigo, '8001');
    });
  });
}
