import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/copia_automatica.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../dobles.dart';
import '../dobles_de_respaldos.dart';
import 'datos_de_dos_equipos.dart';
import 'equipos_que_sincronizan.dart';

class _Copiadora {
  _Copiadora(EquipoDelNegocio equipo) {
    caso = CopiaAutomatica(
      dispositivos: DispositivoFijo(equipo),
      lector: LectorFijo(<String>[]),
      copias: copias,
      bitacora: bitacora,
      reloj: RelojFijo(DateTime.utc(2026, 12, 24)),
      identificadores: GeneradorEnSecuencia(),
    );
  }

  final CopiasEnMemoria copias = CopiasEnMemoria();
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  late final CopiaAutomatica caso;
}

Lado _lado(EquipoDelNegocio cual, _Copiadora copiadora) => Lado(cual,
    cual == EquipoDelNegocio.computadora ? deLaComputadora() : delCelular(),
    copia: copiadora.caso);

CopiaDeSincronizacion _copiaDe(ResultadoDeSincronizacion r) => (r as SincronizacionGuardada).copia;

void main() {
  late _Copiadora enLaPc;
  late _Copiadora enElCelular;
  late Lado pc;
  late Lado celular;

  setUp(() {
    enLaPc = _Copiadora(EquipoDelNegocio.computadora);
    enElCelular = _Copiadora(EquipoDelNegocio.celularGabriela);
    pc = _lado(EquipoDelNegocio.computadora, enLaPc);
    celular = _lado(EquipoDelNegocio.celularGabriela, enElCelular);
  });

  for (final bool pcEmpieza in <bool>[true, false]) {
    test('copia solo en la computadora, ${pcEmpieza ? '' : 'no '}habiendo empezado',
        () async {
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          pcEmpieza ? await sincronizar(pc, celular) : await sincronizar(celular, pc);

      expect(_copiaDe(pcEmpieza ? a : b), CopiaDeSincronizacion.guardada);
      expect(_copiaDe(pcEmpieza ? b : a), CopiaDeSincronizacion.noCorresponde);
      expect(enLaPc.copias.guardadas, hasLength(1));
      expect(enElCelular.copias.guardadas, isEmpty);
    });
  }

  test('la hace aunque sincronice la colaboradora', () async {
    final Cable cable = Cable();
    final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular,
        empiezo: true, persona: PersonaDelNegocio.colaboradora);
    final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);

    expect(_copiaDe(await a.resultado), CopiaDeSincronizacion.guardada);
    await b.resultado;
  });

  test('si falla, la sincronización sigue siendo completa y lo dice', () async {
    enLaPc.copias.falloAlGuardar = const CopiaSinGuardar();

    final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
        await sincronizar(pc, celular);

    expect(a, isA<SincronizacionCompleta>());
    expect(b, isA<SincronizacionCompleta>());
    expect(_copiaDe(a), CopiaDeSincronizacion.fallida);
    expect(enLaPc.bitacora.asientos.single.tipo, 'respaldo.copia_fallida');
  });

  test('el otro termina sin esperar la copia, y salir de la pantalla no la corta', () async {
    final Completer<void> soltar = Completer<void>();
    enLaPc.copias.antesDeGuardar = () => soltar.future;
    final Cable cable = Cable();
    final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
    final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);
    final List<PasoDeSincronizacion> enElTelefono = <PasoDeSincronizacion>[];
    b.avance.listen((AvanceDeSincronizacion v) => enElTelefono.add(v.paso));
    ResultadoDeSincronizacion? dePc;
    unawaited(a.resultado.then((ResultadoDeSincronizacion r) => dePc = r));

    expect(await b.resultado.timeout(const Duration(seconds: 5)), isA<SincronizacionCompleta>());
    expect(dePc, isNull);
    expect(a.avanceActual.paso, PasoDeSincronizacion.copiando);
    expect(enElTelefono, isNot(contains(PasoDeSincronizacion.copiando)));
    expect(a.sePuedeCancelar, isFalse);
    await a.cancelar();
    cable.cortar();
    soltar.complete();

    expect(_copiaDe(await a.resultado), CopiaDeSincronizacion.guardada);
    expect(enLaPc.copias.guardadas, hasLength(1));
  });

  test('si el otro no pudo guardar, la computadora igual copia', () async {
    celular.almacen.falla = const LoPropioCambio();

    final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular);

    expect(a, isA<GuardadoSoloAqui>());
    expect(_copiaDe(a), CopiaDeSincronizacion.guardada);
  });

  test('si no se sabe del otro, la computadora igual copia', () async {
    final Cable cable = Cable();
    cable.enElMedio = (int lado, mensaje) {
      if (lado == 1 && celular.almacen.incorporaciones > 0) {
        cable.cortar();
        return const [];
      }
      return [mensaje];
    };

    final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular, cable: cable);

    expect(a, isA<GuardadoSinConfirmar>());
    expect(_copiaDe(a), CopiaDeSincronizacion.guardada);
  });

  test('si la computadora no guardó, no hay copia', () async {
    pc.almacen.falla = const LoPropioCambio();

    final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular);

    expect(a, isA<CambioLoGuardado>());
    expect(enLaPc.copias.guardadas, isEmpty);
  });
}
