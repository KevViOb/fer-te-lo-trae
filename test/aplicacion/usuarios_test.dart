import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/fallos_de_usuarios.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/preparar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/verificar_recuperacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_usuarios.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/contrasena_de_recuperacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'dobles.dart';
import 'equipo_de_prueba.dart';

/// Anota si cada derivación ocurrió con la transacción abierta.
class _DerivadorQueMira implements DerivadorDeClave {
  _DerivadorQueMira(this._motor);

  final MotorEnMemoria _motor;
  final List<bool> adentro = <bool>[];

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) {
    adentro.add(_motor.abierta);
    return DerivadorFalso().derivar(contrasena: contrasena, sal: sal, parametros: parametros);
  }
}

class _Montaje {
  _Montaje([List<Usuario> iniciales = const <Usuario>[]])
      : usuarios = RepositorioUsuariosEnMemoria(iniciales) {
    derivador = _DerivadorQueMira(motor);
    equipo = EquipoDePrueba(
      usuarios: usuarios,
      recuperaciones: recuperaciones,
      bitacora: bitacora,
      motor: motor,
      derivador: derivador,
    );
  }

  final RepositorioUsuariosEnMemoria usuarios;
  final RepositorioRecuperacionEnMemoria recuperaciones = RepositorioRecuperacionEnMemoria();
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final MotorEnMemoria motor = MotorEnMemoria();
  late final _DerivadorQueMira derivador;
  late final EquipoDePrueba equipo;

  AsientoBitacora get ultimoAsiento => bitacora.asientos.last;
}

void main() {
  group('PrepararRecuperacion', () {
    test('no guarda nada: ni recuperación, ni asiento, ni transacción', () async {
      final _Montaje m = _Montaje();

      final RecuperacionPreparada preparada = await m.equipo.preparar.ejecutar();

      expect(
        preparada.credencial.hash,
        await DerivadorFalso().derivar(
          contrasena: ContrasenaDeRecuperacion.normalizar(preparada.contrasena.presentada),
          sal: preparada.credencial.sal,
          parametros: preparada.credencial.parametros,
        ),
      );
      expect(m.recuperaciones.actual, isNull);
      expect(m.bitacora.asientos, isEmpty);
      expect(m.motor.veces, 0);
    });

    test('cada una es distinta, y ninguna se muestra en su toString', () async {
      final _Montaje m = _Montaje();
      final Set<String> vistas = <String>{};
      for (int i = 0; i < 5; i++) {
        final RecuperacionPreparada preparada = await m.equipo.preparar.ejecutar();
        vistas.add(preparada.contrasena.presentada);
        expect('$preparada', isNot(contains(preparada.contrasena.presentada)));
        expect('$preparada', isNot(contains(preparada.contrasena.paraDerivar)));
      }
      expect(vistas, hasLength(5));
    });
  });

  group('CrearPropietario', () {
    test('quedan el usuario, la recuperación y el asiento, y después entra', () async {
      final _Montaje m = _Montaje();
      final RecuperacionPreparada preparada = await m.equipo.preparar.ejecutar();

      await m.equipo.crearPropietario.ejecutar(
        nombre: 'Rafael',
        contrasena: contrasenaDeRafael,
        recuperacion: preparada,
      );

      final Usuario? rafael = await m.usuarios.propietario();
      expect(rafael?.id, PersonaDelNegocio.propietario.id);
      expect(rafael?.nombre, 'Rafael');
      expect(rafael?.rol, Rol.propietario);
      expect(rafael?.credencial.parametros, PoliticaContrasena.vigentes);
      expect(rafael?.credencial.sal, hasLength(PoliticaContrasena.bytesDeSal));
      expect(m.recuperaciones.actual?.credencial.hash, preparada.credencial.hash);
      expect(m.recuperaciones.actual?.creadaEn, momentoDePrueba);
      expect(await m.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    });

    test('el asiento dice quién y cuándo, y el primero es autor de su propia alta', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();

      expect(m.bitacora.asientos, hasLength(1));
      expect(m.ultimoAsiento.tipo, 'usuario.creado');
      expect(m.ultimoAsiento.idAutor, PersonaDelNegocio.propietario.id);
      expect(m.ultimoAsiento.momento, momentoDePrueba);
      expect(m.ultimoAsiento.detalle, contains('Rafael'));
    });

    test('con cualquier usuario ya creado se rechaza, y no toca nada', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      final Usuario antes = (await m.usuarios.propietario()) ?? _nadie;
      final RecuperacionPreparada otra = await m.equipo.preparar.ejecutar();

      await expectLater(
        m.equipo.crearPropietario.ejecutar(
          nombre: 'Otro',
          contrasena: 'otra contraseña',
          recuperacion: otra,
        ),
        throwsA(isA<YaHayUsuarios>()),
      );

      expect(await m.usuarios.propietario(), same(antes));
      expect(m.recuperaciones.actual?.credencial.hash, isNot(otra.credencial.hash));
      expect(m.bitacora.asientos, hasLength(1));
    });

    test('el nombre se guarda sin espacios en los extremos, y la contraseña tal cual', () async {
      final _Montaje m = _Montaje();
      await m.equipo.crearPropietario.ejecutar(
        nombre: '  Rafael ',
        contrasena: ' con espacios ',
        recuperacion: await m.equipo.preparar.ejecutar(),
      );

      expect((await m.usuarios.propietario())?.nombre, 'Rafael');
      expect(await m.equipo.entra('Rafael', 'con espacios'), isFalse);
      expect(await m.equipo.entra('Rafael', ' con espacios '), isTrue);
    });

    test('un nombre vacío o una contraseña corta se rechazan sin guardar', () async {
      final _Montaje m = _Montaje();
      final RecuperacionPreparada preparada = await m.equipo.preparar.ejecutar();

      for (final String nombre in <String>['', '   ']) {
        await expectLater(
          m.equipo.crearPropietario
              .ejecutar(nombre: nombre, contrasena: contrasenaDeRafael, recuperacion: preparada),
          throwsA(isA<NombreDeUsuarioVacio>()),
        );
      }
      await expectLater(
        m.equipo.crearPropietario
            .ejecutar(nombre: 'Rafael', contrasena: '1234567', recuperacion: preparada),
        throwsA(
          isA<ContrasenaCorta>()
              .having((ContrasenaCorta e) => '$e', 'texto', isNot(contains('1234567'))),
        ),
      );
      expect(await m.usuarios.cantidad(), 0);
      expect(m.motor.veces, 0);
    });
  });

  group('CrearColaboradora', () {
    test('ella entra, con su identidad y su rol, y el autor es el propietario', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      await m.equipo.conColaboradora();

      final Usuario? gabriela = await m.usuarios.porId(PersonaDelNegocio.colaboradora.id);
      expect(gabriela?.nombre, 'Gabriela');
      expect(gabriela?.rol, Rol.colaboradora);
      expect(m.bitacora.asientos, hasLength(2));
      expect(m.ultimoAsiento.tipo, 'usuario.creado');
      expect(m.ultimoAsiento.idAutor, idDeRafael);
      expect(m.ultimoAsiento.momento, momentoDePrueba);
      expect(m.ultimoAsiento.detalle, contains('Gabriela'));
      expect(await m.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
    });

    test('el permiso de otra acción, o el de otra persona, no sirve', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();

      for (final (Accion accion, String quien) in <(Accion, String)>[
        (Accion.anularFactura, idDeRafael),
        (Accion.administrarUsuarios, PersonaDelNegocio.colaboradora.id),
      ]) {
        await expectLater(
          m.equipo.crearColaboradora.ejecutar(
            permiso: await permisoDe(accion),
            idUsuario: quien,
            nombre: 'Gabriela',
            contrasena: contrasenaDeGabriela,
          ),
          throwsA(isA<PermisoInvalido>()),
        );
      }
      expect(await m.usuarios.cantidad(), 1);
    });

    test('una segunda se rechaza, y la que estaba no cambia', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      await m.equipo.conColaboradora();

      await expectLater(
        m.equipo.crearColaboradora.ejecutar(
          permiso: await permisoDe(Accion.administrarUsuarios),
          idUsuario: idDeRafael,
          nombre: 'Ana',
          contrasena: 'otra contraseña',
        ),
        throwsA(isA<ColaboradoraYaExiste>()
            .having((ColaboradoraYaExiste e) => e.nombre, 'nombre', 'Gabriela')),
      );
      expect(await m.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
      expect(await m.usuarios.porNombre('Ana'), isNull);
    });

    test('«rafael», «Rafaél» y « RAFAEL » son Rafael, y se dice', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();

      for (final String nombre in <String>['rafael', 'Rafaél', ' RAFAEL ']) {
        await expectLater(
          m.equipo.crearColaboradora.ejecutar(
            permiso: await permisoDe(Accion.administrarUsuarios),
            idUsuario: idDeRafael,
            nombre: nombre,
            contrasena: contrasenaDeGabriela,
          ),
          throwsA(isA<NombreDeUsuarioRepetido>()
              .having((NombreDeUsuarioRepetido e) => e.nombre, 'nombre', 'Rafael')),
          reason: 'Con «$nombre»',
        );
      }
      expect(await m.usuarios.cantidad(), 1);
    });

    test('un nombre vacío o una contraseña corta se rechazan', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      final PermisoSensible permiso = await permisoDe(Accion.administrarUsuarios);

      await expectLater(
        m.equipo.crearColaboradora.ejecutar(
            permiso: permiso, idUsuario: idDeRafael, nombre: ' ', contrasena: contrasenaDeGabriela),
        throwsA(isA<NombreDeUsuarioVacio>()),
      );
      await expectLater(
        m.equipo.crearColaboradora.ejecutar(
            permiso: permiso, idUsuario: idDeRafael, nombre: 'Gabriela', contrasena: '1234567'),
        throwsA(isA<ContrasenaCorta>()),
      );
      expect(await m.usuarios.cantidad(), 1);
    });
  });

  group('CambiarContrasenaDeColaboradora', () {
    test('entra con la nueva, no con la vieja, y queda sin bloqueo', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      await m.equipo.conColaboradora();
      for (int i = 0; i < 6; i++) {
        await m.equipo.entra('Gabriela', 'no es esta');
      }
      expect(await m.equipo.entra('Gabriela', contrasenaDeGabriela), isFalse,
          reason: 'Tiene que estar bloqueada para que la prueba diga algo.');

      await m.equipo.cambiarContrasena.ejecutar(
        permiso: await permisoDe(Accion.administrarUsuarios),
        idUsuario: idDeRafael,
        contrasena: 'cartera nueva',
      );

      expect(m.ultimoAsiento.tipo, 'usuario.contrasena_cambiada');
      expect(m.ultimoAsiento.idAutor, idDeRafael);
      expect(m.ultimoAsiento.momento, momentoDePrueba);
      expect(m.ultimoAsiento.detalle, contains('Gabriela'));
      expect(await m.equipo.entra('Gabriela', 'cartera nueva'), isTrue);
      expect(await m.equipo.entra('Gabriela', contrasenaDeGabriela), isFalse);
      expect(await m.equipo.entra('Rafael', contrasenaDeRafael), isTrue);
    });

    test('sin colaboradora lo dice, con una corta se rechaza y sin el permiso también', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      final PermisoSensible permiso = await permisoDe(Accion.administrarUsuarios);

      await expectLater(
        m.equipo.cambiarContrasena
            .ejecutar(permiso: permiso, idUsuario: idDeRafael, contrasena: 'cartera nueva'),
        throwsA(isA<SinColaboradora>()),
      );
      await m.equipo.conColaboradora();
      await expectLater(
        m.equipo.cambiarContrasena
            .ejecutar(permiso: permiso, idUsuario: idDeRafael, contrasena: '1234567'),
        throwsA(isA<ContrasenaCorta>()),
      );
      await expectLater(
        m.equipo.cambiarContrasena.ejecutar(
          permiso: await permisoDe(Accion.anularFactura),
          idUsuario: idDeRafael,
          contrasena: 'cartera nueva',
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(await m.equipo.entra('Gabriela', contrasenaDeGabriela), isTrue);
    });
  });

  group('RenovarRecuperacion', () {
    test('la anterior deja de servir, la nueva sirve, y el contador queda en cero', () async {
      final _Montaje m = _Montaje();
      final String vieja = await m.equipo.conPropietario();
      for (int i = 0; i < 5; i++) {
        await m.equipo.verificar.ejecutar('no es esta');
      }
      final RecuperacionPreparada nueva = await m.equipo.preparar.ejecutar();
      final Usuario? antes = await m.usuarios.propietario();

      await m.equipo.renovar.ejecutar(
        permiso: await permisoDe(Accion.administrarUsuarios),
        idUsuario: idDeRafael,
        nueva: nueva,
      );

      expect(m.ultimoAsiento.tipo, 'recuperacion.renovada');
      expect(m.ultimoAsiento.idAutor, idDeRafael);
      expect(m.ultimoAsiento.momento, momentoDePrueba);
      expect(m.recuperaciones.actual?.credencial.hash, nueva.credencial.hash);
      expect(m.recuperaciones.actual?.intentosFallidos, 0);
      expect(m.recuperaciones.actual?.bloqueadoHasta, isNull);
      expect(await m.usuarios.propietario(), same(antes),
          reason: 'Renovar no toca la contraseña del propietario.');
      await m.equipo.verificada(nueva.contrasena.presentada);
      expect(await m.equipo.verificar.ejecutar(vieja), isA<RecuperacionIncorrecta>());
    });

    test('si no había ninguna, la inicia', () async {
      final _Montaje m = _Montaje();
      await m.equipo.conPropietario();
      m.recuperaciones.actual = null;
      final RecuperacionPreparada nueva = await m.equipo.preparar.ejecutar();

      await m.equipo.renovar.ejecutar(
        permiso: await permisoDe(Accion.administrarUsuarios),
        idUsuario: idDeRafael,
        nueva: nueva,
      );

      expect(m.recuperaciones.actual?.credencial.hash, nueva.credencial.hash);
    });

    test('el permiso de otra acción no sirve, y no cambia nada', () async {
      final _Montaje m = _Montaje();
      final String vieja = await m.equipo.conPropietario();

      await expectLater(
        m.equipo.renovar.ejecutar(
          permiso: await permisoDe(Accion.exportarRespaldo),
          idUsuario: idDeRafael,
          nueva: await m.equipo.preparar.ejecutar(),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      await m.equipo.verificada(vieja);
    });
  });

  test('todas las derivaciones ocurren fuera de la transacción', () async {
    final _Montaje m = _Montaje();
    final String recuperacion = await m.equipo.conPropietario();
    await m.equipo.conColaboradora();
    await m.equipo.cambiarContrasena.ejecutar(
      permiso: await permisoDe(Accion.administrarUsuarios),
      idUsuario: idDeRafael,
      contrasena: 'cartera nueva',
    );
    await m.equipo.verificar.ejecutar('no es esta');
    await m.equipo.recuperar.ejecutar(
      verificada: await m.equipo.verificada(recuperacion),
      contrasena: 'zapatos nuevos',
      nueva: await m.equipo.preparar.ejecutar(),
    );

    expect(m.derivador.adentro, List<bool>.filled(8, false));
    expect(m.motor.veces, 5);
  });

  test('dos altas a la vez dan un solo propietario, y la segunda se entera', () async {
    final _Montaje m = _Montaje();
    Future<Object?> alta() async {
      try {
        await m.equipo.conPropietario();
        return null;
      } catch (e) {
        return e;
      }
    }

    final List<Object?> resultados = await Future.wait(<Future<Object?>>[alta(), alta()]);

    expect(resultados.whereType<YaHayUsuarios>(), hasLength(1));
    expect(resultados.whereType<UsuarioRepetido>(), isEmpty);
    expect(await m.usuarios.cantidad(), 1);
  });

  test('dos altas de la colaboradora a la vez dejan una, y la segunda se entera', () async {
    final _Montaje m = _Montaje();
    await m.equipo.conPropietario();
    Future<String> alta() async {
      try {
        await m.equipo.conColaboradora();
        return 'creada';
      } catch (e) {
        return '$e';
      }
    }

    expect(
      await Future.wait(<Future<String>>[alta(), alta()]),
      unorderedEquals(<String>['creada', '${const ColaboradoraYaExiste('Gabriela')}']),
    );
    expect(m.bitacora.porTipo('usuario.creado'), hasLength(2));
  });
}

/// Para que una prueba en rojo falle en su `expect` y no por un nulo.
const Usuario _nadie = Usuario(
  id: '',
  nombre: '',
  rol: Rol.soporte,
  credencial: Credencial(parametros: PoliticaContrasena.vigentes, sal: <int>[], hash: <int>[]),
);
