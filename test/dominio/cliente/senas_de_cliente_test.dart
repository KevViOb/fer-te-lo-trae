import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/cliente/senas_de_cliente.dart';

bool _seParecen(String a, String b, {String? deA, String? deB}) =>
    senasDeCliente(nombre: a, whatsapp: deA)
        .toSet()
        .intersection(senasDeCliente(nombre: b, whatsapp: deB).toSet())
        .isNotEmpty;

void main() {
  test('el mismo nombre sin tildes ni mayúsculas', () {
    expect(_seParecen('Ana Mora', 'ANA MORÁ'), isTrue);
  });

  test('el mismo WhatsApp escrito de dos formas', () {
    expect(_seParecen('Ana', 'Anita', deA: '+506 8888-8888', deB: '88888888'), isTrue);
  });

  test('otro nombre y sin WhatsApp no se parecen', () {
    expect(_seParecen('Ana Mora', 'Luis Mora'), isFalse);
  });

  test('dos sin WhatsApp no se parecen por eso', () {
    expect(senasDeCliente(nombre: 'Ana', whatsapp: ' - '), hasLength(1));
  });
}
