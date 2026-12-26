import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/autorizacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'dobles.dart';

const String _contrasenaDelPropietario = 'la de Rafael';
final DateTime _ahora = DateTime.utc(2026, 8, 21, 20, 0);

Future<Usuario> _propietario() async {
  const List<int> sal = <int>[7, 7, 7, 7];
  final List<int> hash = await DerivadorFalso().derivar(
    contrasena: _contrasenaDelPropietario,
    sal: sal,
    parametros: PoliticaContrasena.vigentes,
  );
  return Usuario(
    id: 'id-rafael',
    nombre: 'rafael',
    rol: Rol.propietario,
    credencial: Credencial(parametros: PoliticaContrasena.vigentes, sal: sal, hash: hash),
  );
}

Future<Usuario> _colaboradora() async {
  const List<int> sal = <int>[3, 3, 3, 3];
  final List<int> hash = await DerivadorFalso().derivar(
    contrasena: 'la de Gabriela',
    sal: sal,
    parametros: PoliticaContrasena.vigentes,
  );
  return Usuario(
    id: 'id-gabriela',
    nombre: 'gabriela',
    rol: Rol.colaboradora,
    credencial: Credencial(parametros: PoliticaContrasena.vigentes, sal: sal, hash: hash),
  );
}

class _Escenario {
  _Escenario(this.control, this.segundoFactor, this.bitacora, this.repositorio);

  final ControlDeAcceso control;
  final SegundoFactorFalso segundoFactor;
  final BitacoraEnMemoria bitacora;
  final RepositorioUsuariosEnMemoria repositorio;
}

Future<_Escenario> _montar(ResultadoSegundoFactor respuesta) async {
  final SegundoFactorFalso segundoFactor = SegundoFactorFalso(respuesta);
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final RepositorioUsuariosEnMemoria repositorio = RepositorioUsuariosEnMemoria(
    <Usuario>[await _propietario(), await _colaboradora()],
  );
  return _Escenario(
    ControlDeAcceso(
      repositorioUsuarios: repositorio,
      segundoFactor: segundoFactor,
      bitacora: bitacora,
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ),
    segundoFactor,
    bitacora,
    repositorio,
  );
}

Sesion _sesionPropietario() =>
    const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);

Sesion _sesionColaboradora() =>
    const Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

void main() {
  group('el rol se resuelve primero, en el caso de uso y no en la pantalla', () {
    test('sin permiso se deniega, y ni siquiera se pide el segundo factor', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);

      final Permiso permiso =
          await e.control.autorizar(_sesionColaboradora(), Accion.anularFactura);

      expect(permiso, isA<Denegado>());
      expect(e.segundoFactor.vecesSolicitado, 0,
          reason: 'Pedir la huella a quien no tiene el rol le diría que la operación existe '
              'y que solo le falta un paso.');
    });

    test('con permiso y sin exigencia de segundo factor, permiso simple', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);

      final Permiso permiso = await e.control
          .autorizar(_sesionColaboradora(), Accion.emitirFacturaYCotizacion);

      expect(permiso, isA<PermisoSimple>());
      expect(e.segundoFactor.vecesSolicitado, 0);
    });
  });

  group('el segundo factor, después del rol', () {
    test('concedido: permiso sensible, con su usuario y su acción', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);

      final Permiso permiso =
          await e.control.autorizar(_sesionPropietario(), Accion.anularFactura);

      expect(permiso, isA<PermisoSensible>());
      final PermisoSensible sensible = permiso as PermisoSensible;
      expect(sensible.idUsuario, 'id-rafael');
      expect(sensible.accion, Accion.anularFactura);
      expect(sensible.medio, MedioDeVerificacion.biometria);
      expect(e.segundoFactor.vecesSolicitado, 1);
    });

    test('negado o cancelado: se confirma con la contraseña del propietario, y se asienta',
        () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.negado);

      final Permiso permiso = await e.control.autorizar(
        _sesionPropietario(),
        Accion.anularFactura,
        pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario,
      );

      expect((permiso as PermisoSensible).medio, MedioDeVerificacion.contrasenaDelPropietario);
      expect(e.bitacora.porTipo(AsientoDeSeguridad.caminoAlternativo).single.detalle,
          startsWith('No se confirmó con el equipo: '));
    });

    test('cancelar no es una puerta sin límite: las equivocadas cuentan y al quinto hay espera',
        () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.negado);
      Future<Permiso> con(String? escrita) => e.control.autorizar(
          _sesionPropietario(), Accion.consultarCierreYReportes,
          pedirContrasenaDelPropietario: () async => escrita);

      expect(await con(null), isA<Denegado>(), reason: 'cancelar los dos no concede');
      for (int i = 0; i < 5; i++) {
        expect(await con('no es esa'), isA<Denegado>());
      }

      expect(await con(_contrasenaDelPropietario), isA<Denegado>());
      expect(e.bitacora.porTipo(AsientoDeSeguridad.accesoBloqueado), hasLength(1));
    });
  });

  group('camino alternativo de la decisión', () {
    test('sin biometría y con la contraseña correcta: procede y queda asentado', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.noConfigurado);

      final Permiso permiso = await e.control.autorizar(
        _sesionPropietario(),
        Accion.anularFactura,
        pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario,
      );

      expect(permiso, isA<PermisoSensible>());
      expect((permiso as PermisoSensible).medio,
          MedioDeVerificacion.contrasenaDelPropietario);
      expect(e.bitacora.porTipo(AsientoDeSeguridad.caminoAlternativo), hasLength(1),
          reason: 'El requisito pide que el uso de la alternativa quede en la bitácora.');
      expect(permiso, isNot(isA<Denegado>()),
          reason: 'La decisión dice que la operación no queda bloqueada.');
    });

    test('sin biometría y con la contraseña equivocada: se deniega', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.noConfigurado);

      final Permiso permiso = await e.control.autorizar(
        _sesionPropietario(),
        Accion.anularFactura,
        pedirContrasenaDelPropietario: () async => 'no es esa',
      );

      expect(permiso, isA<Denegado>());
    });

    test('sin biometría y sin nadie que provea contraseña: se deniega', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.noConfigurado);

      final Permiso permiso =
          await e.control.autorizar(_sesionPropietario(), Accion.anularFactura);

      expect(permiso, isA<Denegado>(),
          reason: 'Nunca se omite la verificación.');
    });

    test('ninguna sesión de colaboradora alcanza el camino alternativo', () async {
      final Set<Accion> exigen = Accion.values.where(const PoliticaSegundoFactor().exige).toSet();
      expect(exigen.where((Accion a) => const Autorizacion().puede(Rol.colaboradora, a)),
          <Accion>[Accion.aprobarEquipo]);
      for (final Accion accion in exigen.difference(<Accion>{Accion.aprobarEquipo})) {
        final _Escenario e = await _montar(ResultadoSegundoFactor.noConfigurado);
        bool pidieronContrasena = false;

        final Permiso permiso = await e.control.autorizar(
          _sesionColaboradora(),
          accion,
          pedirContrasenaDelPropietario: () async {
            pidieronContrasena = true;
            return _contrasenaDelPropietario;
          },
        );

        expect(permiso, isA<Denegado>(), reason: 'accion: ${accion.name}');
        expect(pidieronContrasena, isFalse, reason: 'accion: ${accion.name}');
      }
    });
  });

  group('el permiso dice para quién y para qué', () {
    test('verificarlo contra otra acción falla', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
      final PermisoSensible permiso = await e.control
          .autorizar(_sesionPropietario(), Accion.anularFactura) as PermisoSensible;

      expect(
        () => permiso.exigirPara(Accion.consultarCierreYReportes, 'id-rafael'),
        throwsA(isA<PermisoInvalido>()),
        reason: 'Un permiso genérico convertiría «probé mi huella para anular una venta» '
            'en «puedo además entrar al cierre de caja».',
      );
    });

    test('verificarlo contra otro usuario falla', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
      final PermisoSensible permiso = await e.control
          .autorizar(_sesionPropietario(), Accion.anularFactura) as PermisoSensible;

      expect(
        () => permiso.exigirPara(Accion.anularFactura, 'id-gabriela'),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('verificarlo contra lo suyo no falla', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
      final PermisoSensible permiso = await e.control
          .autorizar(_sesionPropietario(), Accion.anularFactura) as PermisoSensible;

      expect(() => permiso.exigirPara(Accion.anularFactura, 'id-rafael'), returnsNormally);
    });
  });

  pruebasDeLasDecisionesNuevas();

  group('la cadena, para las operaciones sensibles', () {
    test('ninguna produce un permiso sensible sin haber resuelto el segundo factor',
        () async {
      for (final Accion accion
          in Accion.values.where(const PoliticaSegundoFactor().exige)) {
        final _Escenario e = await _montar(ResultadoSegundoFactor.negado);
        final Permiso permiso = await e.control.autorizar(_sesionPropietario(), accion);
        expect(permiso, isA<Denegado>(), reason: 'accion: ${accion.name}');
      }
    });

    test('ninguna acción exenta produce un permiso sensible', () async {
      for (final Accion accion
          in Accion.values.where((Accion a) => !const PoliticaSegundoFactor().exige(a))) {
        final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
        final Permiso permiso = await e.control.autorizar(_sesionPropietario(), accion);
        expect(permiso, isNot(isA<PermisoSensible>()), reason: 'accion: ${accion.name}');
      }
    });
  });
}

void pruebasDeLasDecisionesNuevas() {
  group('sacar y restaurar un respaldo piden la contraseña del propietario', () {
    const List<Accion> deRespaldo = <Accion>[Accion.exportarRespaldo, Accion.restaurarRespaldo];

    test('responda lo que responda el equipo, ni se le pregunta ni basta sin la contraseña',
        () async {
      for (final Accion accion in deRespaldo) {
        for (final ResultadoSegundoFactor respuesta in ResultadoSegundoFactor.values) {
          final _Escenario e = await _montar(respuesta);

          expect(await e.control.autorizar(_sesionPropietario(), accion), isA<Denegado>(),
              reason: '${accion.name} ${respuesta.name}');
          expect(e.segundoFactor.vecesSolicitado, 0,
              reason: 'La huella y el PIN del equipo pueden ser los de la colaboradora.');
        }
      }
    });

    test('con la contraseña correcta se concede, y con otra no', () async {
      for (final Accion accion in deRespaldo) {
        final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);

        expect(
          await e.control.autorizar(_sesionPropietario(), accion,
              pedirContrasenaDelPropietario: () async => 'no es esa'),
          isA<Denegado>(),
        );
        final Permiso permiso = await e.control.autorizar(_sesionPropietario(), accion,
            pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario);

        expect((permiso as PermisoSensible).medio, MedioDeVerificacion.contrasenaDelPropietario);
        expect(permiso.accion, accion);
        expect(e.segundoFactor.vecesSolicitado, 0);
        expect(e.bitacora.porTipo(AsientoDeSeguridad.contrasenaDelPropietario), hasLength(1));
      }
    });

    test('son nueve las operaciones que lo exigen, con la de la decisión', () async {
      final Set<Accion> exigen =
          Accion.values.where(const PoliticaSegundoFactor().exige).toSet();
      expect(exigen.length, 9);
      expect(exigen, contains(Accion.aprobarEquipo));
      expect(exigen, contains(Accion.exportarRespaldo));
      expect(exigen, contains(Accion.administrarUsuarios));
      expect(exigen, contains(Accion.exportarVentas));
    });
  });

  group('administrar los usuarios pide siempre la contraseña del propietario', () {
    Future<Permiso> pedir(_Escenario e, Future<String?> Function()? contrasena) =>
        e.control.autorizar(_sesionPropietario(), Accion.administrarUsuarios,
            pedirContrasenaDelPropietario: contrasena);

    test('responda lo que responda el equipo, sin la contraseña no se concede y no se lo consulta',
        () async {
      for (final ResultadoSegundoFactor respuesta in ResultadoSegundoFactor.values) {
        final _Escenario e = await _montar(respuesta);

        expect(await pedir(e, null), isA<Denegado>(), reason: respuesta.name);
        expect(await pedir(e, () async => null), isA<Denegado>(), reason: respuesta.name);

        expect(e.segundoFactor.vecesSolicitado, 0, reason: respuesta.name);
        expect((await e.repositorio.propietario())?.intentosFallidos, 0,
            reason: 'Cancelar no es equivocarse.');
      }
    });

    test('con la contraseña se concede, y el asiento dice con qué se confirmó', () async {
      for (final ResultadoSegundoFactor respuesta in ResultadoSegundoFactor.values) {
        final _Escenario e = await _montar(respuesta);

        final Permiso permiso = await pedir(e, () async => _contrasenaDelPropietario);

        expect(permiso, isA<PermisoSensible>(), reason: respuesta.name);
        expect((permiso as PermisoSensible).medio, MedioDeVerificacion.contrasenaDelPropietario);
        expect(permiso.accion, Accion.administrarUsuarios);
        expect(e.segundoFactor.vecesSolicitado, 0);
        final AsientoBitacora asiento = e.bitacora.asientos.single;
        expect(asiento.tipo, 'segundo_factor.contrasena_del_propietario');
        expect(asiento.idAutor, 'id-rafael');
        expect(asiento.detalle, startsWith('Esta acción siempre pide la contraseña: '));
        expect(asiento.detalle, contains('administrar los usuarios'));
        expect(asiento.detalle.toLowerCase(), isNot(contains('biometr')),
            reason: 'Al equipo no se le preguntó nada.');
        expect(asiento.detalle, isNot(contains(_contrasenaDelPropietario)));
      }
    });

    test('las equivocadas cuentan en el contador del propietario, y al quinto hay espera',
        () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
      for (int i = 0; i < 5; i++) {
        expect(await pedir(e, () async => 'no es esa'), isA<Denegado>());
      }

      expect((await e.repositorio.propietario())?.intentosFallidos, 5);
      expect((await e.repositorio.propietario())?.bloqueadoHasta,
          _ahora.add(const Duration(seconds: 30)));
      expect(await pedir(e, () async => _contrasenaDelPropietario), isA<Denegado>());
      expect(e.bitacora.porTipo(AsientoDeSeguridad.intentoFallido), hasLength(5));
      expect(e.bitacora.porTipo(AsientoDeSeguridad.accesoBloqueado), hasLength(1));
      expect(e.bitacora.asientos.first.detalle,
          'Contraseña del propietario incorrecta para administrar los usuarios');
      expect(e.bitacora.asientos[2].detalle,
          'Contraseña del propietario incorrecta para administrar los usuarios; van 3 seguidas');
      for (final AsientoBitacora asiento in e.bitacora.asientos) {
        expect(asiento.detalle, contains('para administrar los usuarios'));
        expect(asiento.detalle.toLowerCase(), isNot(contains('alternativo')),
            reason: 'Para esta acción la contraseña no es la alternativa: es lo que se pide.');
      }
    });

    test('a la colaboradora se la rechaza por el rol, sin pedirle nada', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
      bool pidieron = false;

      final Permiso permiso = await e.control.autorizar(
        _sesionColaboradora(),
        Accion.administrarUsuarios,
        pedirContrasenaDelPropietario: () async {
          pidieron = true;
          return _contrasenaDelPropietario;
        },
      );

      expect(permiso, isA<Denegado>());
      expect(pidieron, isFalse);
    });

    test('las otras cuatro siguen por la huella, y no piden contraseña', () async {
      final Set<Accion> porHuella = <Accion>{};
      for (final Accion accion in Accion.values.where(const PoliticaSegundoFactor().exige)) {
        final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);
        final Permiso permiso = await e.control.autorizar(_sesionPropietario(), accion);
        if (permiso is PermisoSensible && permiso.medio == MedioDeVerificacion.biometria) {
          expect(e.segundoFactor.vecesSolicitado, 1);
          porHuella.add(accion);
        }
      }
      expect(porHuella, <Accion>{
        Accion.anularFactura,
        Accion.editarFacturaEmitida,
        Accion.consultarCierreYReportes,
        Accion.exportarVentas,
      });
    });
  });

  group('el bloqueo temporal no es un camino barato', () {
    test('conduce al camino alternativo, que igual exige la contraseña del dueño', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.bloqueadoTemporalmente);

      final Permiso permiso = await e.control.autorizar(
        _sesionPropietario(),
        Accion.anularFactura,
        pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario,
      );

      expect(permiso, isA<PermisoSensible>());
      expect((permiso as PermisoSensible).medio,
          MedioDeVerificacion.contrasenaDelPropietario);
    });

    test('sin la contraseña correcta no pasa, aunque la biometría esté bloqueada', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.bloqueadoTemporalmente);

      expect(
        await e.control.autorizar(
          _sesionPropietario(),
          Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => 'no es esa',
        ),
        isA<Denegado>(),
      );
    });

    test('cada contraseña equivocada cuenta, y a los cinco fallos hay espera', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.bloqueadoTemporalmente);

      for (int i = 0; i < 5; i++) {
        await e.control.autorizar(
          _sesionPropietario(),
          Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => 'no es esa',
        );
      }

      final Usuario propietario = (await e.repositorio.porId('id-rafael'))!;
      expect(propietario.intentosFallidos, 5);
      expect(propietario.bloqueadoHasta, isNotNull);
    });

    test('durante la espera, ni la contraseña correcta sirve', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.bloqueadoTemporalmente);

      for (int i = 0; i < 5; i++) {
        await e.control.autorizar(
          _sesionPropietario(),
          Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => 'no es esa',
        );
      }

      final Permiso permiso = await e.control.autorizar(
        _sesionPropietario(),
        Accion.anularFactura,
        pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario,
      );

      expect(permiso, isA<Denegado>(),
          reason: 'La biometría tiene su propio límite. Si el respaldo no tiene el suyo, '
              'el respaldo se vuelve el camino barato.');
    });

    test('acertar la contraseña reinicia el contador', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.bloqueadoTemporalmente);

      await e.control.autorizar(_sesionPropietario(), Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => 'no es esa');
      await e.control.autorizar(_sesionPropietario(), Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario);

      expect((await e.repositorio.porId('id-rafael'))!.intentosFallidos, 0);
    });

    test('las dos condiciones se asientan distinto, para que provocarla deje rastro',
        () async {
      final _Escenario permanente = await _montar(ResultadoSegundoFactor.noConfigurado);
      await permanente.control.autorizar(_sesionPropietario(), Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario);

      final _Escenario transitorio =
          await _montar(ResultadoSegundoFactor.bloqueadoTemporalmente);
      await transitorio.control.autorizar(_sesionPropietario(), Accion.anularFactura,
          pedirContrasenaDelPropietario: () async => _contrasenaDelPropietario);

      final String detallePermanente = permanente.bitacora
          .porTipo(AsientoDeSeguridad.caminoAlternativo)
          .single
          .detalle;
      final String detalleTransitorio = transitorio.bitacora
          .porTipo(AsientoDeSeguridad.caminoAlternativo)
          .single
          .detalle;

      expect(detallePermanente, contains('no tiene huella ni rostro configurados'));
      expect(detalleTransitorio, contains('La huella o el rostro quedaron bloqueados por intentos fallidos'));
      expect(detallePermanente, isNot(detalleTransitorio));
    });
  });

  group('el rechazo por rol, sin segundo factor', () {
    test('a quien no tiene el rol le contesta el motivo y lo asienta una vez', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);

      final String? motivo =
          await e.control.rechazoPorRol(_sesionColaboradora(), Accion.anularFactura);

      expect(motivo, 'Su rol no permite esta operación');
      expect(e.bitacora.porTipo(AsientoDeSeguridad.accesoDenegado), hasLength(1));
      expect(e.segundoFactor.vecesSolicitado, 0);
    });

    test('a quien sí lo tiene no le contesta nada, ni pide la huella ni asienta', () async {
      final _Escenario e = await _montar(ResultadoSegundoFactor.concedido);

      final String? motivo =
          await e.control.rechazoPorRol(_sesionPropietario(), Accion.anularFactura);

      expect(motivo, isNull);
      expect(e.bitacora.asientos, isEmpty);
      expect(e.segundoFactor.vecesSolicitado, 0);
    });
  });
}
