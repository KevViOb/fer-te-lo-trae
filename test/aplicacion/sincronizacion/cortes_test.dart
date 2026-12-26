import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/conversacion_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';

import 'datos_de_dos_equipos.dart';
import 'equipos_que_sincronizan.dart';

typedef _Datos = ({List<Registro> pc, List<Registro> celular, bool confirma});

final Map<String, _Datos> _casos = <String, _Datos>{
  'con pocos mensajes': (pc: deLaComputadora(), celular: delCelular(), confirma: false),
  'con confirmaciones en el medio': (
    pc: <Registro>[...deLaComputadora(), ...bitacoraGrande('pc', cuantos: 2200, cada: 200)],
    celular: <Registro>[...delCelular(), ...bitacoraGrande('cel', cuantos: 2200, cada: 200)],
    confirma: true,
  ),
};

(Lado, Lado) _lados(_Datos datos) => (
      Lado(EquipoDelNegocio.computadora, datos.pc, huella: const HuellaBarata()),
      Lado(EquipoDelNegocio.celularGabriela, datos.celular, huella: const HuellaBarata()),
    );

void main() {
  for (final MapEntry<String, _Datos> caso in _casos.entries) {
    group(caso.key, () {
      late String juntos;
      late List<int> cuantos;

      setUpAll(() async {
        final (Lado pc, Lado celular) = _lados(caso.value);
        final Cable cable = Cable();
        await sincronizar(pc, celular, cable: cable);
        juntos = pc.almacen.huella;
        expect(celular.almacen.huella, juntos);
        for (final Extremo extremo in <Extremo>[cable.a, cable.b]) {
          final Extremo otro = extremo == cable.a ? cable.b : cable.a;
          expect(
            otro.mandados.any((Uint8List m) => m.first == Mensaje.seguir.numero),
            caso.value.confirma,
          );
        }
        cuantos = <int>[cable.a.mandados.length, cable.b.mandados.length];
      });

      for (final Corte corte in Corte.values) {
        for (final int lado in <int>[0, 1]) {
          test('corte ${corte.name} en cada mensaje del lado $lado', () async {
            final Set<Type> vistos = <Type>{};
            final Set<(int, int)> reintentados = <(int, int)>{};
            for (int i = 1; i <= cuantos[lado]; i++) {
              final (Lado pc, Lado celular) = _lados(caso.value);
              final Cable cable = Cable()
                ..cortarEn = i
                ..ladoQueCorta = lado
                ..corte = corte;
              final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
                  await sincronizar(pc, celular, cable: cable);
              final String donde = 'mensaje $i de ${cuantos[lado]}: $a, $b';

              for (final (Lado uno, ResultadoDeSincronizacion dijo)
                  in <(Lado, ResultadoDeSincronizacion)>[(pc, a), (celular, b)]) {
                if (dijo is SincronizacionGuardada) {
                  expect(uno.almacen.huella, juntos, reason: donde);
                  expect(uno.almacen.asientos, isNotEmpty, reason: donde);
                } else {
                  expect(uno.almacen.incorporaciones, 0, reason: donde);
                  expect(uno.almacen.asientos, isEmpty, reason: donde);
                }
                vistos.add(dijo.runtimeType);
              }
              if (a is SincronizacionCompleta) {
                expect(b, isA<SincronizacionGuardada>(), reason: donde);
              }
              if (b is SincronizacionCompleta) {
                expect(a, isA<SincronizacionGuardada>(), reason: donde);
              }
              if (a is GuardadoSoloAqui) {
                expect(b, isNot(isA<SincronizacionGuardada>()), reason: donde);
              }

              final (int, int) quedo = (pc.almacen.incorporaciones, celular.almacen.incorporaciones);
              if (!reintentados.add(quedo) && caso.value.confirma) {
                continue;
              }

              final (ResultadoDeSincronizacion otraA, ResultadoDeSincronizacion otraB) =
                  await sincronizar(pc, celular);
              expect(otraA, isA<SincronizacionCompleta>(), reason: donde);
              expect(otraB, isA<SincronizacionCompleta>(), reason: donde);
              expect(pc.almacen.huella, juntos, reason: donde);
              expect(celular.almacen.huella, juntos, reason: donde);
            }
            expect(vistos, contains(SeCortoLaSincronizacion));
          });
        }
      }

      test('los finales que un corte puede dejar aparecen', () async {
        final Set<String> finales = <String>{};
        for (final int lado in <int>[0, 1]) {
          for (int i = 1; i <= cuantos[lado]; i++) {
            final (Lado pc, Lado celular) = _lados(caso.value);
            final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) = await sincronizar(
              pc,
              celular,
              cable: Cable()
                ..cortarEn = i
                ..ladoQueCorta = lado
                ..corte = Corte.enCamino,
            );
            finales.add('${a.runtimeType} ${b.runtimeType}');
          }
        }
        expect(finales, contains('GuardadoSinConfirmar SeCortoLaSincronizacion'));
        expect(finales, contains('GuardadoSinConfirmar SincronizacionCompleta'));
      });
    });
  }
}
