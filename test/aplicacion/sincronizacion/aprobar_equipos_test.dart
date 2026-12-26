import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/sincronizar_datos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/creador_de_credenciales.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../dobles.dart';
import '../equipo_de_prueba.dart';
import 'datos_de_dos_equipos.dart';
import 'equipos_que_sincronizan.dart';

const EquipoDelNegocio _computadora = EquipoDelNegocio.computadora;
const EquipoDelNegocio _celular = EquipoDelNegocio.celularGabriela;

Future<Permiso> _si() => permisoDe(Accion.aprobarEquipo);
Future<Permiso> _no() async => const Denegado('La contraseña no es correcta');

/// Un equipo que no sincronizó nunca con nadie, y donde el propietario aprueba salvo que se diga
/// otra cosa.
Lado _nuevo(EquipoDelNegocio cual, Iterable<Registro> registros,
        {Future<Permiso> Function()? aprobar, Duration? paraAprobar}) =>
    Lado(cual, registros,
        conoceALosOtros: false,
        aprobar: aprobar ?? _si,
        paraAprobar: paraAprobar ?? const Duration(seconds: 10));

/// Los tipos de mensaje que salieron por un extremo.
List<int> _tipos(Extremo extremo) =>
    <int>[for (final Uint8List uno in extremo.mandados) uno.first];

/// Ni índice ni registros.
void _noSalioNada(Cable cable) {
  for (final Extremo extremo in <Extremo>[cable.a, cable.b]) {
    expect(_tipos(extremo), everyElement(isIn(const <int>[1, 2, 3, 11, 12, 13])));
  }
}

void _nadaEntro(Lado lado) {
  expect(lado.almacen.incorporaciones, 0);
  expect(lado.almacen.conocidos, isEmpty);
}

List<(String, String)> _anotado(Lado lado) => <(String, String)>[
      for (final AsientoBitacora a in lado.bitacora.asientos) (a.tipo, a.detalle),
    ];

Future<void> _hasta(bool Function() que) async {
  for (int i = 0; i < 400 && !que(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(que(), isTrue);
}

void main() {
  for (final bool empiezaLaComputadora in <bool>[true, false]) {
    final String como = empiezaLaComputadora ? 'se conecta' : 'espera';

    /// Los dos a la vez, con la computadora de un lado o del otro.
    Future<(ResultadoDeSincronizacion, ResultadoDeSincronizacion)> entre(Lado pc, Lado celular,
        {Cable? cable}) async {
      if (empiezaLaComputadora) {
        return sincronizar(pc, celular, cable: cable);
      }
      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(celular, pc, cable: cable);
      return (b, a);
    }

    group('la computadora con datos $como', () {
      test('la pide cada uno, también el celular vacío, y pasa todo', () async {
        final Lado pc = _nuevo(_computadora, deLaComputadora());
        final Lado celular = _nuevo(_celular, const <Registro>[]);

        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) = await entre(pc, celular);

        expect(a, isA<SincronizacionCompleta>());
        expect(b, isA<SincronizacionCompleta>());
        expect((pc.pedidas, celular.pedidas), (1, 1));
        expect(celular.almacen.guardado.ventas, isNotEmpty);
      });

      test('la segunda vez no se pide en ninguno', () async {
        final Lado pc = _nuevo(_computadora, deLaComputadora());
        final Lado celular = _nuevo(_celular, const <Registro>[]);
        await entre(pc, celular);
        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) = await entre(pc, celular);

        expect(a, isA<SincronizacionCompleta>());
        expect(b, isA<SincronizacionCompleta>());
        expect((pc.pedidas, celular.pedidas), (1, 1));
      });

      test('si los dos tienen datos, la pide cada uno', () async {
        final Lado pc = _nuevo(_computadora, deLaComputadora());
        final Lado celular = _nuevo(_celular, delCelular());

        final (ResultadoDeSincronizacion a, _) = await entre(pc, celular);

        expect(a, isA<SincronizacionCompleta>());
        expect((pc.pedidas, celular.pedidas), (1, 1));
        expect(pc.almacen.huella, celular.almacen.huella);
      });

      test('si no se aprueba en el que está vacío, tampoco pasa nada ni se recuerda', () async {
        final Cable cable = Cable();
        final Lado pc = _nuevo(_computadora, deLaComputadora());
        final Lado celular = _nuevo(_celular, const <Registro>[], aprobar: _no);

        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
            await entre(pc, celular, cable: cable);

        expect(a, isA<ElOtroNoAprobo>());
        expect(b, isA<NoSeAproboAqui>());
        _noSalioNada(cable);
        _nadaEntro(pc);
        _nadaEntro(celular);
      });

      test('con la contraseña mal no sale nada, y los dos lo dicen', () async {
        final Cable cable = Cable();
        final Lado pc = _nuevo(_computadora, deLaComputadora(), aprobar: _no);
        final Lado celular = _nuevo(_celular, delCelular());

        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
            await entre(pc, celular, cable: cable);

        expect(a, isA<NoSeAproboAqui>());
        expect((a as NoSeAproboAqui).porQue, 'La contraseña no es correcta');
        expect(b, isA<ElOtroNoAprobo>());
        _noSalioNada(cable);
        _nadaEntro(pc);
        _nadaEntro(celular);
      });

      test('mientras no se contesta no sale nada, ni lo del que ya aprobó', () async {
        final Completer<Permiso> contesta = Completer<Permiso>();
        final Cable cable = Cable();
        final Lado pc = _nuevo(_computadora, deLaComputadora(), aprobar: () => contesta.future);
        final Lado celular = _nuevo(_celular, delCelular());
        final SincronizacionEnCurso dePc = await arrancar(
            pc, empiezaLaComputadora ? cable.a : cable.b, celular,
            empiezo: empiezaLaComputadora);
        final SincronizacionEnCurso delCel = await arrancar(
            celular, empiezaLaComputadora ? cable.b : cable.a, pc,
            empiezo: !empiezaLaComputadora);

        await _hasta(() => delCel.avanceActual.paso == PasoDeSincronizacion.esperandoAprobacion);
        expect(dePc.avanceActual.paso, PasoDeSincronizacion.aprobando);
        expect(dePc.sePuedeCancelar, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        _noSalioNada(cable);

        contesta.complete(await _si());
        expect(await dePc.resultado, isA<SincronizacionCompleta>());
        expect(await delCel.resultado, isA<SincronizacionCompleta>());
      });

      test('si nadie contesta se corta sola', () async {
        final Cable cable = Cable();
        final Lado pc = _nuevo(_computadora, deLaComputadora(),
            aprobar: () => Completer<Permiso>().future,
            paraAprobar: const Duration(milliseconds: 100));
        final Lado celular = _nuevo(_celular, const <Registro>[]);

        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
            await entre(pc, celular, cable: cable);

        expect((a as NoSeAproboAqui).porQue, 'Nadie contestó a tiempo');
        expect(b, isA<ElOtroNoAprobo>());
        _noSalioNada(cable);
        _nadaEntro(pc);
        expect(_anotado(pc).last.$2, endsWith('Nadie contestó a tiempo'));
      });

      test('cancelar mientras se pide también se lo dice al otro', () async {
        final Cable cable = Cable();
        final Completer<Permiso> contesta = Completer<Permiso>();
        final Lado pc = _nuevo(_computadora, deLaComputadora(), aprobar: () => contesta.future);
        final Lado celular = _nuevo(_celular, const <Registro>[]);
        final SincronizacionEnCurso dePc = await arrancar(
            pc, empiezaLaComputadora ? cable.a : cable.b, celular,
            empiezo: empiezaLaComputadora);
        final SincronizacionEnCurso delCel = await arrancar(
            celular, empiezaLaComputadora ? cable.b : cable.a, pc,
            empiezo: !empiezaLaComputadora);
        await _hasta(() => dePc.avanceActual.paso == PasoDeSincronizacion.aprobando);

        await dePc.cancelar();

        expect(await dePc.resultado, isA<SincronizacionCancelada>());
        expect(await delCel.resultado, isA<ElOtroNoAprobo>());

        contesta.complete(await _si());
        await _hasta(() => pc.bitacora.asientos.isNotEmpty);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(_anotado(pc), <(String, String)>[
          (
            AsientoDeSincronizacion.equipoNoAprobado,
            'No se aprobó Celular de Gabriela, donde estaba Gabriela. Se canceló'
          ),
        ]);
        _noSalioNada(cable);
        _nadaEntro(pc);
      });

      test('el que ya aprobó puede cancelar mientras espera, y el otro deja de pedir', () async {
        final Cable cable = Cable();
        final Lado pc = _nuevo(_computadora, deLaComputadora(),
            aprobar: () => Completer<Permiso>().future);
        final Lado celular = _nuevo(_celular, const <Registro>[]);
        final SincronizacionEnCurso dePc = await arrancar(
            pc, empiezaLaComputadora ? cable.a : cable.b, celular,
            empiezo: empiezaLaComputadora);
        final SincronizacionEnCurso delCel = await arrancar(
            celular, empiezaLaComputadora ? cable.b : cable.a, pc,
            empiezo: !empiezaLaComputadora);
        await _hasta(
            () => delCel.avanceActual.paso == PasoDeSincronizacion.esperandoAprobacion);

        await delCel.cancelar();

        expect(await delCel.resultado, isA<SincronizacionCancelada>());
        expect(await dePc.resultado.timeout(const Duration(seconds: 2)), isA<ElOtroCancelo>());
        expect(_anotado(pc).single.$2, endsWith('. Se canceló en el otro equipo'));
        _noSalioNada(cable);
      });

      test('si se corta mientras se pide, se dice eso y se deja de pedir', () async {
        final Cable cable = Cable();
        final Lado pc = _nuevo(_computadora, deLaComputadora(),
            aprobar: () => Completer<Permiso>().future);
        final Lado celular = _nuevo(_celular, const <Registro>[]);
        final SincronizacionEnCurso dePc = await arrancar(
            pc, empiezaLaComputadora ? cable.a : cable.b, celular,
            empiezo: empiezaLaComputadora);
        await arrancar(celular, empiezaLaComputadora ? cable.b : cable.a, pc,
            empiezo: !empiezaLaComputadora);
        await _hasta(() => dePc.avanceActual.paso == PasoDeSincronizacion.aprobando);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        cable.cortar();

        expect(await dePc.resultado.timeout(const Duration(seconds: 2)),
            isA<SeCortoLaSincronizacion>());
        expect(_anotado(pc).single.$2, endsWith('. Se cortó la conexión'));
      });

      test('si el otro no lo aprueba, acá se deja de pedir', () async {
        final Lado pc = _nuevo(_computadora, deLaComputadora(),
            aprobar: () => Completer<Permiso>().future);
        final Lado celular = _nuevo(_celular, delCelular(), aprobar: _no);

        final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) = await entre(pc, celular);

        expect(a, isA<ElOtroNoAprobo>());
        expect(b, isA<NoSeAproboAqui>());
        expect(_anotado(pc).single.$2, endsWith('. El otro equipo no aprobó éste'));
      });
    });
  }

  test('el que pregunta corta antes que el que espera', () {
    expect(SincronizarDatos.paraAprobarDeSiempre, const Duration(minutes: 3));
    expect(SincronizarDatos.paraAprobarDeSiempre, lessThan(SincronizarDatos.plazoDeSiempre));
  });

  test('se asienta con quién y si se aprobó', () async {
    final Lado pc = _nuevo(_computadora, deLaComputadora());
    await sincronizar(pc, _nuevo(_celular, const <Registro>[]));
    final Lado otraPc = _nuevo(_computadora, deLaComputadora(), aprobar: _no);
    await sincronizar(otraPc, _nuevo(_celular, const <Registro>[]));

    expect(_anotado(pc), <(String, String)>[
      (
        AsientoDeSincronizacion.equipoAprobado,
        'Se aprobó Celular de Gabriela, donde estaba Gabriela'
      ),
    ]);
    expect(pc.bitacora.asientos.single.idAutor, PersonaDelNegocio.propietario.id);
    expect(_anotado(otraPc), <(String, String)>[
      (
        AsientoDeSincronizacion.equipoNoAprobado,
        'No se aprobó Celular de Gabriela, donde estaba Gabriela. La contraseña no es correcta'
      ),
    ]);
  });

  for (final (String como, Future<Permiso> Function() contesta) in <(String, Future<Permiso> Function())>[
    ('se vencen', () => Completer<Permiso>().future),
    ('dicen que no', _no),
  ]) {
    test('si los dos $como a la vez, terminan enseguida y no esperan la despedida', () async {
      const Duration poco = Duration(milliseconds: 100);
      final Cable cable = Cable();
      final Lado pc =
          _nuevo(_computadora, deLaComputadora(), aprobar: contesta, paraAprobar: poco);
      final Lado celular =
          _nuevo(_celular, const <Registro>[], aprobar: contesta, paraAprobar: poco);

      final (ResultadoDeSincronizacion a, ResultadoDeSincronizacion b) =
          await sincronizar(pc, celular, cable: cable).timeout(const Duration(seconds: 3));

      expect(<ResultadoDeSincronizacion>[a, b],
          everyElement(anyOf(isA<NoSeAproboAqui>(), isA<ElOtroNoAprobo>())));
      expect(<ResultadoDeSincronizacion>[a, b], contains(isA<NoSeAproboAqui>()));
      _noSalioNada(cable);
    });
  }

  test('lo que llegue mientras se pide, y no sea un abandono, la termina ahí', () async {
    final Cable cable = Cable();
    final Lado pc = _nuevo(_computadora, deLaComputadora(),
        aprobar: () => Completer<Permiso>().future);
    final Lado celular = _nuevo(_celular, const <Registro>[]);
    final SincronizacionEnCurso dePc = await arrancar(pc, cable.a, celular, empiezo: true);
    final SincronizacionEnCurso delCel = await arrancar(celular, cable.b, pc, empiezo: false);
    await _hasta(() => delCel.avanceActual.paso == PasoDeSincronizacion.esperandoAprobacion);

    await cable.b.enviar(Uint8List.fromList(<int>[5]));

    expect(await dePc.resultado.timeout(const Duration(seconds: 2)), isA<LoRecibidoIlegible>());
    _nadaEntro(pc);
  });

  test('aprobado y sin poder asentarlo, no sale nada', () async {
    final Cable cable = Cable();
    final Lado pc = _nuevo(_computadora, deLaComputadora())..bitacora.falla = true;
    final SincronizacionEnCurso a =
        await arrancar(pc, cable.a, _nuevo(_celular, const <Registro>[]), empiezo: true);
    final SincronizacionEnCurso b = await arrancar(
        _nuevo(_celular, const <Registro>[]), cable.b, pc,
        empiezo: false);

    await expectLater(a.resultado, throwsStateError);
    expect(await b.resultado, isNot(isA<SincronizacionGuardada>()));
    _noSalioNada(cable);
  });

  test('otra instalación es otro equipo', () async {
    final Lado pc = _nuevo(_computadora, deLaComputadora());
    pc.almacen.conocidos.add(Lado.instalacionDe(EquipoDelNegocio.celularRafael));

    await sincronizar(pc, _nuevo(_celular, const <Registro>[]));

    expect(pc.pedidas, 1);
  });

  for (final int cortarEn in <int>[5, 6]) {
    test('aprobado y cortado en el mensaje $cortarEn, se vuelve a pedir', () async {
      final Lado pc = _nuevo(_computadora, deLaComputadora());
      final Lado celular = _nuevo(_celular, const <Registro>[]);
      final Cable cable = Cable()..cortarEn = cortarEn;

      final (ResultadoDeSincronizacion a, _) = await sincronizar(pc, celular, cable: cable);

      expect(a, isA<SeCortoLaSincronizacion>());
      expect(_anotado(pc).single.$1, AsientoDeSincronizacion.equipoAprobado);
      _nadaEntro(pc);
      expect((await sincronizar(pc, celular)).$1, isA<SincronizacionCompleta>());
      expect(pc.pedidas, 2);
    });
  }

  test('dos equipos vacíos también la piden, una sola vez', () async {
    final Lado pc = _nuevo(_computadora, const <Registro>[]);
    final Lado celular = _nuevo(_celular, const <Registro>[]);

    expect((await sincronizar(pc, celular)).$1, isA<SincronizacionCompleta>());
    expect((await sincronizar(pc, celular)).$1, isA<SincronizacionCompleta>());
    expect((pc.pedidas, celular.pedidas), (1, 1));
  });

  test('si uno solo olvidó al otro, la pide ése y no el que lo recuerda', () async {
    final Lado pc = _nuevo(_computadora, deLaComputadora());
    final Lado celular = _nuevo(_celular, delCelular());
    pc.almacen.conocidos.add(Lado.instalacionDe(_celular));

    expect((await sincronizar(pc, celular)).$1, isA<SincronizacionCompleta>());
    expect((pc.pedidas, celular.pedidas), (0, 1));
  });

  test('el permiso de otra acción no aprueba, y no sale nada', () async {
    final Cable cable = Cable();
    final Lado pc = _nuevo(_computadora, deLaComputadora(),
        aprobar: () => permisoDe(Accion.administrarUsuarios));
    final Lado celular = _nuevo(_celular, const <Registro>[]);
    final SincronizacionEnCurso a = await arrancar(pc, cable.a, celular, empiezo: true);
    final SincronizacionEnCurso b = await arrancar(celular, cable.b, pc, empiezo: false);

    await expectLater(a.resultado, throwsA(isA<PermisoInvalido>()));
    await b.resultado;
    _noSalioNada(cable);
  });

  group('la contraseña', () {
    late RepositorioUsuariosEnMemoria usuarios;
    late SegundoFactorFalso factor;
    late RelojFijo reloj;

    setUp(() async {
      factor = SegundoFactorFalso(ResultadoSegundoFactor.concedido);
      reloj = RelojFijo(momentoDePrueba);
      usuarios = RepositorioUsuariosEnMemoria(<Usuario>[
        Usuario(
          id: PersonaDelNegocio.propietario.id,
          nombre: 'Rafael',
          rol: PersonaDelNegocio.propietario.rol,
          credencial: await CreadorDeCredenciales(
            derivador: DerivadorFalso(),
            generarSal: (int bytes) => List<int>.filled(bytes, 1),
          ).desde(contrasenaDeRafael),
        ),
      ]);
    });

    Future<Permiso> pedir(PersonaDelNegocio quien, String escrita) => ControlDeAcceso(
          repositorioUsuarios: usuarios,
          segundoFactor: factor,
          bitacora: BitacoraEnMemoria(),
          reloj: reloj,
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ).autorizar(Sesion(idUsuario: quien.id, nombre: 'quien sea', rol: quien.rol),
            Accion.aprobarEquipo,
            pedirContrasenaDelPropietario: () async => escrita);

    test('soporte no puede ni con la contraseña del propietario', () async {
      expect(await pedir(PersonaDelNegocio.soporte, contrasenaDeRafael), isA<Denegado>());
    });

    for (final PersonaDelNegocio quien in <PersonaDelNegocio>[
      PersonaDelNegocio.propietario,
      PersonaDelNegocio.colaboradora,
    ]) {
      test('con ${quien.name} adentro sirve solo la del propietario, y nunca la huella',
          () async {
        expect(await pedir(quien, contrasenaDeRafael), isA<PermisoSensible>());
        expect(await pedir(quien, contrasenaDeGabriela), isA<Denegado>());
        expect(factor.vecesSolicitado, 0);
      });
    }

    test('tras cinco malas hay que esperar, aunque después sea la buena', () async {
      for (int i = 0; i < 5; i++) {
        await pedir(PersonaDelNegocio.colaboradora, 'otra cosa');
      }
      expect(
          await pedir(PersonaDelNegocio.colaboradora, contrasenaDeRafael),
          isA<Denegado>().having((Denegado d) => d.motivo, 'motivo',
              'Demasiados intentos. Espere antes de volver a probar'));
    });
  });
}
