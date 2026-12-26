import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/comprobar_contrasena.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/revisar_usuario_inicial.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario_inicial.dart';

import 'dobles.dart';
import 'equipo_de_prueba.dart';

const UsuarioInicial _rafael = UsuarioInicial.propietario;
const UsuarioInicial _gabriela = UsuarioInicial.colaboradora;

/// Deja meter algo mientras se deriva, que en un equipo de verdad tarda cerca de un segundo.
class _Derivador extends DerivadorFalso {
  Future<void> Function(String contrasena)? alDerivar;

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) async {
    await alDerivar?.call(contrasena);
    return super.derivar(contrasena: contrasena, sal: sal, parametros: parametros);
  }
}

class _Mundo {
  final RepositorioUsuariosEnMemoria usuarios = RepositorioUsuariosEnMemoria();
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  late final EquipoDePrueba equipo = EquipoDePrueba(
    usuarios: usuarios,
    recuperaciones: RepositorioRecuperacionEnMemoria(),
    bitacora: bitacora,
    motor: MotorEnMemoria(),
    derivador: derivador,
  );
  final _Derivador derivador = _Derivador();

  Future<ResultadoDeUsuarioInicial> entra(UsuarioInicial quien, {String? nombre, String? con}) =>
      equipo.revisarInicial
          .ejecutar(nombre: nombre ?? quien.nombre, contrasena: con ?? quien.contrasena);

  Future<void> conRafael({Duration hace = Duration.zero}) async {
    await equipo.conPropietario();
    usuarios.altaDelPropietarioEn = momentoDePrueba.subtract(hace);
  }
}

void main() {
  group('las iniciales', () {
    test('cumplen la misma regla que cualquiera, son distintas y se reconocen sin mayúsculas', () {
      for (final UsuarioInicial inicial in UsuarioInicial.todos) {
        expect(PoliticaContrasena.alcanzaElMinimo(inicial.contrasena), isTrue);
        expect(inicial.esSuContrasena(' ${inicial.contrasena.toUpperCase()} '), isTrue);
      }
      expect(_rafael.esSuContrasena(_gabriela.contrasena), isFalse);
      expect(_gabriela.esSuContrasena(_rafael.contrasena), isFalse);
      expect(UsuarioInicial.llamado(' gabriela '), _gabriela);
      expect(UsuarioInicial.llamado('soporte'), isNull);
    });

    test('ni cambiándole los guiones, los espacios o las tildes', () {
      final String inicial = _rafael.contrasena;
      for (final String casi in <String>[
        inicial.replaceAll('-', ''),
        inicial.replaceAll('-', ' '),
        inicial.replaceAll('-', '\u2011'),
        inicial.replaceFirst('e', 'é'),
        inicial.replaceFirst('e', 'e\u0301'),
        '$inicial\u200b',
      ]) {
        expect(() => PoliticaContrasena.exigir(casi), throwsA(isA<ContrasenaInicial>()), reason: casi);
      }
      PoliticaContrasena.exigir('$inicial 27');
    });

    test('ninguna puede quedar como contraseña de nadie, se ponga por donde se ponga', () async {
      final _Mundo m = _Mundo();
      await m.conRafael();
      for (final UsuarioInicial inicial in UsuarioInicial.todos) {
        final String mala = inicial.contrasena.toUpperCase();
        for (final Future<void> Function() poner in <Future<void> Function()>[
          () async => m.equipo.crearPropietario.ejecutar(
              nombre: 'Rafael', contrasena: mala, recuperacion: await m.equipo.preparar.ejecutar()),
          () async => m.equipo.crearColaboradora.ejecutar(
              permiso: await permisoDe(Accion.administrarUsuarios),
              idUsuario: idDeRafael,
              nombre: 'Gabriela',
              contrasena: mala),
          () async => m.equipo.cambiarContrasena.ejecutar(
              permiso: await permisoDe(Accion.administrarUsuarios),
              idUsuario: idDeRafael,
              contrasena: mala),
          () => m.equipo.estrenar.ejecutar(inicial: _gabriela.contrasena, contrasena: mala),
          () => m.equipo.cambiarLaMia
              .ejecutar(idUsuario: idDeRafael, actual: contrasenaDeRafael, nueva: mala),
        ]) {
          await expectLater(poner(), throwsA(isA<ContrasenaInicial>()));
        }
      }
      expect(await m.usuarios.cantidad(), 1);
      expect(await m.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    });
  });

  group('revisar la inicial', () {
    test('Rafael entra con la suya y no se guarda nada', () async {
      final _Mundo m = _Mundo();

      final ResultadoDeUsuarioInicial resultado = await m.entra(_rafael, nombre: 'rafael ');

      expect((resultado as TocaPonerLaSuya).quien, _rafael);
      expect(await m.usuarios.cantidad(), 0);
      expect(m.bitacora.asientos, isEmpty);
    });

    test('una vez puesta la propia, la inicial ya no sirve', () async {
      final _Mundo m = _Mundo();
      await m.conRafael();

      expect(await m.entra(_rafael), isA<NoEsLaInicial>());
      expect(await m.equipo.entra('Rafael', _rafael.contrasena), isFalse);
    });

    test('lo que no es la inicial sigue por el ingreso de siempre', () async {
      final _Mundo m = _Mundo();

      expect(await m.entra(_rafael, con: 'otra cosa'), isA<NoEsLaInicial>());
      expect(await m.entra(_rafael, con: _gabriela.contrasena), isA<NoEsLaInicial>());
      expect(await m.entra(_rafael, nombre: 'alguien'), isA<NoEsLaInicial>());
    });

    test('Gabriela no entra antes que Rafael', () async {
      expect(await _Mundo().entra(_gabriela), isA<PrimeroElPropietario>());
    });

    test('la de Gabriela sirve siete días desde que Rafael entró', () async {
      for (final (Duration hace, Type esperado) in <(Duration, Type)>[
        (Duration.zero, TocaPonerLaSuya),
        (UsuarioInicial.vigencia - const Duration(seconds: 1), TocaPonerLaSuya),
        (UsuarioInicial.vigencia, InicialVencida),
        (const Duration(days: -2), InicialVencida),
      ]) {
        final _Mundo m = _Mundo();
        await m.conRafael(hace: hace);
        expect((await m.entra(_gabriela)).runtimeType, esperado, reason: '$hace');
      }
    });

    test('si no consta cuándo entró Rafael, está vencida, y queda anotado', () async {
      final _Mundo m = _Mundo();
      await m.equipo.conPropietario();

      expect(await m.entra(_gabriela), isA<InicialVencida>());

      final AsientoBitacora asiento = m.bitacora.porTipo(AsientoDeSeguridad.intentoFallido).single;
      expect(asiento.detalle, 'La contraseña inicial de Gabriela ya no sirve en este equipo');
      expect(asiento.idAutor, isNull);
    });
  });

  group('la colaboradora pone la suya', () {
    test('se crea con su identidad, entra con ella y queda en la bitácora', () async {
      final _Mundo m = _Mundo();
      await m.conRafael();

      await m.equipo.estrenar
          .ejecutar(inicial: _gabriela.contrasena, contrasena: contrasenaDeGabriela);

      expect(await m.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
      expect(await m.entra(_gabriela), isA<NoEsLaInicial>());
      final AsientoBitacora asiento = m.bitacora.porTipo(AsientoDeUsuarios.creado).last;
      expect(asiento.idAutor, PersonaDelNegocio.colaboradora.id);
      expect(asiento.detalle, 'Gabriela entró por primera vez y puso su contraseña');
    });

    test('el caso de uso vuelve a revisar: no alcanza con llamarlo', () async {
      final _Mundo sinRafael = _Mundo();
      final _Mundo vencida = _Mundo();
      await vencida.conRafael(hace: UsuarioInicial.vigencia);
      final _Mundo equivocada = _Mundo();
      await equivocada.conRafael();
      final _Mundo yaTiene = _Mundo();
      await yaTiene.conRafael();
      await yaTiene.equipo.conColaboradora();

      for (final (_Mundo m, String inicial) in <(_Mundo, String)>[
        (sinRafael, _gabriela.contrasena),
        (vencida, _gabriela.contrasena),
        (equivocada, 'no es la inicial'),
        (yaTiene, _gabriela.contrasena),
      ]) {
        final int antes = await m.usuarios.cantidad();
        await expectLater(
          m.equipo.estrenar.ejecutar(inicial: inicial, contrasena: 'sandalias rojas'),
          throwsA(isA<LaInicialNoSirve>()),
        );
        expect(await m.usuarios.cantidad(), antes);
      }
      expect(await yaTiene.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
    });

    test('una corta se rechaza', () async {
      final _Mundo m = _Mundo();
      await m.conRafael();

      await expectLater(m.equipo.estrenar.ejecutar(inicial: _gabriela.contrasena, contrasena: 'corta'),
          throwsA(isA<ContrasenaCorta>()));
    });
  });

  group('cambiar la propia', () {
    const String nueva = 'sandalias rojas';

    test('exige la de ahora, y lo anota sin las contraseñas', () async {
      final _Mundo m = _Mundo();
      await m.conRafael();

      expect(
          await m.equipo.cambiarLaMia
              .ejecutar(idUsuario: idDeRafael, actual: 'no es esa', nueva: nueva),
          isA<ContrasenaIncorrecta>());
      expect(await m.equipo.entra('Rafael', contrasenaDeRafael), isTrue);

      expect(
          await m.equipo.cambiarLaMia
              .ejecutar(idUsuario: idDeRafael, actual: contrasenaDeRafael, nueva: nueva),
          isA<ContrasenaCorrecta>());
      expect(await m.equipo.entra('Rafael', nueva), isTrue);
      expect(await m.equipo.entra('Rafael', contrasenaDeRafael), isFalse);

      final AsientoBitacora asiento =
          m.bitacora.porTipo(AsientoDeUsuarios.contrasenaCambiada).single;
      expect(asiento.idAutor, idDeRafael);
      expect(asiento.detalle, 'Rafael cambió su contraseña');
    });

    test('si se la cambian mientras tanto, gana la otra', () async {
      final _Mundo m = _Mundo();
      await m.conRafael();
      await m.equipo.conColaboradora();
      final PermisoSensible permiso = await permisoDe(Accion.administrarUsuarios);
      m.derivador.alDerivar = (String cual) async {
        if (cual == nueva) {
          m.derivador.alDerivar = null;
          await m.equipo.cambiarContrasena
              .ejecutar(permiso: permiso, idUsuario: idDeRafael, contrasena: 'puesta por Rafael');
        }
      };

      expect(
          await m.equipo.cambiarLaMia.ejecutar(
              idUsuario: PersonaDelNegocio.colaboradora.id, actual: contrasenaDeGabriela, nueva: nueva),
          isA<ContrasenaIncorrecta>());

      expect(await m.equipo.entra('Gabriela', 'puesta por Rafael'), isTrue);
      expect(await m.equipo.entra('Gabriela', nueva), isFalse);
    });

    test('soporte no tiene una que cambiar', () async {
      await expectLater(
        _Mundo().equipo.cambiarLaMia.ejecutar(
            idUsuario: PersonaDelNegocio.soporte.id, actual: 'cualquiera', nueva: nueva),
        throwsA(isA<UsuarioInexistente>()),
      );
    });
  });
}
