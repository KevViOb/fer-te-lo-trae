import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';

void main() {
  group('parámetros vigentes — medidos, no heredados', () {
    test('son PBKDF2-HMAC-SHA256 con 130 000 iteraciones', () {
      const ParametrosDeDerivacion vigentes = PoliticaContrasena.vigentes;
      expect(vigentes.algoritmo, 'pbkdf2-hmac-sha256');
      expect(vigentes.iteraciones, 130000);
    });
  });

  group('reparametrización', () {
    const ParametrosDeDerivacion viejos =
        ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 100000);

    test('una credencial con menos iteraciones que las vigentes hay que reparametrizarla', () {
      expect(PoliticaContrasena.necesitaReparametrizar(viejos), isTrue);
    });

    test('una credencial con los parámetros vigentes se deja como está', () {
      expect(PoliticaContrasena.necesitaReparametrizar(PoliticaContrasena.vigentes), isFalse);
    });

    test('un algoritmo distinto también hay que reparametrizarlo', () {
      const ParametrosDeDerivacion otro =
          ParametrosDeDerivacion(algoritmo: 'argon2id', iteraciones: 3);
      expect(PoliticaContrasena.necesitaReparametrizar(otro), isTrue);
    });

    test('más iteraciones que las vigentes no se degradan', () {
      const ParametrosDeDerivacion masFuertes =
          ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 400000);
      expect(PoliticaContrasena.necesitaReparametrizar(masFuertes), isFalse,
          reason: 'Bajar el factor de trabajo de una credencial ya guardada sería debilitarla.');
    });
  });

  group('la credencial guarda con qué se produjo', () {
    test('lleva algoritmo, iteraciones, sal y hash', () {
      final Credencial credencial = Credencial(
        parametros: PoliticaContrasena.vigentes,
        sal: const <int>[1, 2, 3, 4],
        hash: const <int>[9, 9, 9],
      );
      expect(credencial.parametros.algoritmo, 'pbkdf2-hmac-sha256');
      expect(credencial.parametros.iteraciones, 130000);
      expect(credencial.sal, isNotEmpty);
      expect(credencial.hash, isNotEmpty);
    });

    test('comparar hashes no se corta en la primera diferencia', () {
      expect(Credencial.coincide(const <int>[1, 2, 3], const <int>[1, 2, 3]), isTrue);
      expect(Credencial.coincide(const <int>[1, 2, 3], const <int>[1, 2, 4]), isFalse);
      expect(Credencial.coincide(const <int>[1, 2, 3], const <int>[1, 2]), isFalse);
      expect(Credencial.coincide(const <int>[], const <int>[]), isTrue);
    });
  });
}
