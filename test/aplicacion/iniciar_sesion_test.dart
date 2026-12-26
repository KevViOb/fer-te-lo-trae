import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/comprobar_contrasena.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import 'dobles.dart';

const String _contrasena = 'la de Rafael';
final DateTime _ahora = DateTime.utc(2026, 8, 21, 20, 0);

List<int> _salFija(int bytes) => List<int>.filled(bytes, 5);

Future<Usuario> _rafael({
  int intentosFallidos = 0,
  DateTime? bloqueadoHasta,
  ParametrosDeDerivacion parametros = PoliticaContrasena.vigentes,
}) async {
  const List<int> sal = <int>[7, 7, 7, 7];
  final List<int> hash = await DerivadorFalso()
      .derivar(contrasena: _contrasena, sal: sal, parametros: parametros);
  return Usuario(
    id: 'id-rafael',
    nombre: 'rafael',
    rol: Rol.propietario,
    credencial: Credencial(parametros: parametros, sal: sal, hash: hash),
    intentosFallidos: intentosFallidos,
    bloqueadoHasta: bloqueadoHasta,
  );
}

class _Montaje {
  _Montaje(this.caso, this.repositorio, this.bitacora, this.reloj);

  final IniciarSesion caso;
  final RepositorioUsuariosEnMemoria repositorio;
  final BitacoraEnMemoria bitacora;
  final RelojFijo reloj;
}

_Montaje _montar(List<Usuario> usuarios) {
  final RepositorioUsuariosEnMemoria repositorio =
      RepositorioUsuariosEnMemoria(usuarios);
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final RelojFijo reloj = RelojFijo(_ahora);
  return _Montaje(
    IniciarSesion(
      repositorioUsuarios: repositorio,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
      comprobar: ComprobarContrasena(
        usuarios: repositorio,
        bitacora: bitacora,
        reloj: reloj,
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
        derivador: DerivadorFalso(),
        generarSal: _salFija,
      ),
      ingreso: RepositorioIngresoEnMemoria(),
      derivador: DerivadorFalso(),
      generarSal: _salFija,
    ),
    repositorio,
    bitacora,
    reloj,
  );
}

void main() {
  group('entrar', () {
    test('con la contraseña correcta se abre la sesión con su identidad y su rol', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);

      final ResultadoInicioSesion r =
          await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      expect(r, isA<SesionIniciada>());
      final SesionIniciada iniciada = r as SesionIniciada;
      expect(iniciada.sesion.idUsuario, 'id-rafael');
      expect(iniciada.sesion.rol, Rol.propietario);
    });

    test('uno con el rol o la identidad de soporte no entra: eso sale solo del código',
        () async {
      final Credencial buena = (await _rafael()).credencial;
      for (final (String id, Rol rol) in <(String, Rol)>[
        ('otro', Rol.soporte),
        for (final Rol rol in Rol.values) (PersonaDelNegocio.soporte.id, rol),
      ]) {
        final _Montaje m = _montar(
            <Usuario>[Usuario(id: id, nombre: 'ayuda', rol: rol, credencial: buena)]);

        expect(await m.caso.ejecutar(nombre: 'ayuda', contrasena: _contrasena),
            isA<CredencialInvalida>(),
            reason: '$id, ${rol.name}');
        expect(m.bitacora.porTipo(AsientoDeSeguridad.sesionIniciada), isEmpty);
      }
    });

    test('el inicio queda asentado a nombre de quien entró', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      final Iterable<AsientoBitacora> asientos =
          m.bitacora.porTipo(AsientoDeSeguridad.sesionIniciada);
      expect(asientos, hasLength(1));
      expect(asientos.first.idAutor, 'id-rafael');
      expect(asientos.first.momento, _ahora);
    });

    test('entrar bien reinicia el conteo de intentos fallidos', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael(intentosFallidos: 3)]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      final Usuario guardado = (await m.repositorio.porId('id-rafael'))!;
      expect(guardado.intentosFallidos, 0);
      expect(guardado.bloqueadoHasta, isNull);
    });
  });

  group('el nombre se compara plegado, y la contraseña no', () {
    test('se entra escribiendo el nombre con otras mayúsculas, tildes o espacios', () async {
      for (final String escrito in <String>['Rafael', 'RAFAEL', 'rafaél', '  rafael ']) {
        final _Montaje m = _montar(<Usuario>[await _rafael()]);
        expect(
          await m.caso.ejecutar(nombre: escrito, contrasena: _contrasena),
          isA<SesionIniciada>(),
          reason: 'Con «$escrito»',
        );
      }
    });

    test('la contraseña va tal cual: ni otras mayúsculas, ni tildes, ni espacios', () async {
      for (final String escrita in <String>['LA DE RAFAEL', 'la de Rafaél', ' la de Rafael ']) {
        final _Montaje m = _montar(<Usuario>[await _rafael()]);
        expect(
          await m.caso.ejecutar(nombre: 'rafael', contrasena: escrita),
          isA<CredencialInvalida>(),
          reason: 'Con «$escrita»',
        );
      }
    });
  });

  group('el rechazo no dice qué falló', () {
    test('usuario inexistente y contraseña equivocada dan el mismo resultado', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);

      final ResultadoInicioSesion inexistente =
          await m.caso.ejecutar(nombre: 'nadie', contrasena: _contrasena);
      final ResultadoInicioSesion equivocada =
          await m.caso.ejecutar(nombre: 'rafael', contrasena: 'otra cosa');

      expect(inexistente, isA<CredencialInvalida>());
      expect(equivocada, isA<CredencialInvalida>());
      expect(inexistente.runtimeType, equivocada.runtimeType);
    });

    test('con un nombre inexistente igual se deriva, para no delatar por tiempo', () async {
      final DerivadorContado derivador = DerivadorContado();
      final _Montaje m = _montar(<Usuario>[await _rafael()]);
      final IniciarSesion caso = IniciarSesion(
        repositorioUsuarios: m.repositorio,
        bitacora: m.bitacora,
        reloj: m.reloj,
        identificadores: GeneradorEnSecuencia(),
        comprobar: ComprobarContrasena(
          usuarios: m.repositorio,
          bitacora: m.bitacora,
          reloj: m.reloj,
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(derivador),
          derivador: derivador,
          generarSal: _salFija,
        ),
        ingreso: RepositorioIngresoEnMemoria(),
        derivador: derivador,
        generarSal: _salFija,
      );

      await caso.ejecutar(nombre: 'nadie', contrasena: _contrasena);

      expect(derivador.veces, 1);
    });

    test('el intento con un nombre inexistente queda asentado, sin autor', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);

      await m.caso.ejecutar(nombre: 'nadie', contrasena: 'x');

      final Iterable<AsientoBitacora> asientos =
          m.bitacora.porTipo(AsientoDeSeguridad.intentoFallido);
      expect(asientos, hasLength(1));
      expect(asientos.first.idAutor, isNull);
    });
  });

  group('espera creciente, persistida', () {
    test('cada fallo se cuenta y se guarda', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal');
      await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal');

      expect((await m.repositorio.porId('id-rafael'))!.intentosFallidos, 2);
    });

    test('el asiento se lee bien con uno y con varios fallos', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);
      for (int i = 0; i < 3; i++) {
        await m.caso.ejecutar(nombre: 'rafael', contrasena: 'no es esa');
      }

      expect(
        m.bitacora.porTipo(AsientoDeSeguridad.intentoFallido).map((AsientoBitacora a) => a.detalle),
        <String>[
          'Contraseña incorrecta',
          'Contraseña incorrecta; van 2 seguidas',
          'Contraseña incorrecta; van 3 seguidas',
        ],
      );
    });

    test('antes del quinto fallo no hay bloqueo', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael(intentosFallidos: 3)]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal');

      expect((await m.repositorio.porId('id-rafael'))!.bloqueadoHasta, isNull);
    });

    test('el quinto fallo graba el bloqueo, y por eso sobrevive al reinicio', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael(intentosFallidos: 4)]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal');

      final Usuario guardado = (await m.repositorio.porId('id-rafael'))!;
      expect(guardado.intentosFallidos, 5);
      expect(guardado.bloqueadoHasta, _ahora.add(const Duration(seconds: 30)),
          reason: 'Si el bloqueo viviera en memoria, bastaría cerrar y abrir la aplicación '
              'para saltarse la espera.');
    });

    test('durante el bloqueo no se entra, ni con la contraseña correcta', () async {
      final _Montaje m = _montar(<Usuario>[
        await _rafael(
          intentosFallidos: 5,
          bloqueadoHasta: _ahora.add(const Duration(seconds: 30)),
        ),
      ]);

      final ResultadoInicioSesion r =
          await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      expect(r, isA<AccesoBloqueado>());
      expect((r as AccesoBloqueado).restante, const Duration(seconds: 30));
      expect(m.bitacora.porTipo(AsientoDeSeguridad.accesoBloqueado), hasLength(1));
    });

    test('vencido el bloqueo, la contraseña correcta vuelve a servir', () async {
      final _Montaje m = _montar(<Usuario>[
        await _rafael(
          intentosFallidos: 5,
          bloqueadoHasta: _ahora.subtract(const Duration(seconds: 1)),
        ),
      ]);

      final ResultadoInicioSesion r =
          await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      expect(r, isA<SesionIniciada>());
    });
  });

  group('cinco fallos con el reloj adelantado', () {
    test('al volver la hora se entra, y el conteo sigue donde estaba', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);
      m.reloj.ahora = _ahora.add(const Duration(days: 1200));
      for (int i = 0; i < 5; i++) {
        await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal');
      }
      m.reloj.ahora = _ahora;

      expect(await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal'), isA<CredencialInvalida>());
      final Usuario guardado = (await m.repositorio.porId('id-rafael'))!;
      expect(guardado.intentosFallidos, 6);
      expect(guardado.bloqueadoHasta, _ahora.add(const Duration(minutes: 1)));

      m.reloj.ahora = _ahora.add(const Duration(minutes: 1));
      expect(await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena),
          isA<SesionIniciada>());
    });

    test('la espera más larga que pone la aplicación sigue bloqueando entera', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael(intentosFallidos: 40)]);
      await m.caso.ejecutar(nombre: 'rafael', contrasena: 'mal');

      final ResultadoInicioSesion r =
          await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      expect(r, isA<AccesoBloqueado>());
      expect((r as AccesoBloqueado).restante, Autenticacion.esperaMaxima);
    });
  });

  group('reparametrización silenciosa', () {
    const ParametrosDeDerivacion viejos =
        ParametrosDeDerivacion(algoritmo: 'pbkdf2-hmac-sha256', iteraciones: 100000);

    test('una credencial vieja sigue sirviendo para entrar', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael(parametros: viejos)]);

      final ResultadoInicioSesion r =
          await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      expect(r, isA<SesionIniciada>());
    });

    test('y queda guardada con los parámetros vigentes', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael(parametros: viejos)]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      final Usuario guardado = (await m.repositorio.porId('id-rafael'))!;
      expect(guardado.credencial.parametros, PoliticaContrasena.vigentes,
          reason: 'Es lo que vuelve reversible la decisión: subir las iteraciones no obliga a '
              'que nadie defina su contraseña de nuevo.');
      expect(guardado.credencial.sal, isNot(<int>[7, 7, 7, 7]),
          reason: 'Reparametrizar cambia también la sal.');
    });

    test('una credencial ya vigente se deja intacta', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);

      await m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena);

      expect((await m.repositorio.porId('id-rafael'))!.credencial.sal, <int>[7, 7, 7, 7]);
    });
  });

  group('la bitácora no falla en silencio', () {
    test('si el asiento no se puede escribir, el fallo se propaga', () async {
      final _Montaje m = _montar(<Usuario>[await _rafael()]);
      m.bitacora.falla = true;

      expect(
        () => m.caso.ejecutar(nombre: 'rafael', contrasena: _contrasena),
        throwsA(isA<StateError>()),
        reason: 'Un asiento que se pierde en silencio convierte la bitácora en algo que '
            'parece constancia y no lo es.',
      );
    });
  });
}
