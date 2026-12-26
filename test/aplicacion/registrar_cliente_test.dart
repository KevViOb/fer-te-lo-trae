import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/bloque_de_numeracion.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 0);

/// Anota el orden en que ocurre cada paso, que es lo que hay que verificar.
class _Diario {
  final List<String> pasos = <String>[];
}

class _MotorFalso implements MotorTransaccional {
  _MotorFalso(this._diario, {this.fallaAlConfirmar = false});

  final _Diario _diario;
  final bool fallaAlConfirmar;
  int transaccionesAbiertas = 0;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) async {
    transaccionesAbiertas++;
    _diario.pasos.add('abre transacción');
    try {
      final T resultado = await trabajo('contexto-de-prueba');
      if (fallaAlConfirmar) {
        throw StateError('la transacción falló al confirmar');
      }
      _diario.pasos.add('confirma');
      return resultado;
    } catch (_) {
      _diario.pasos.add('deshace');
      rethrow;
    }
  }
}

class _SecuenciaFalsa implements SecuenciaDeClientes {
  _SecuenciaFalsa(this._diario, {this.agotada = false, int desde = 1})
      : _siguiente = desde;

  final _Diario _diario;
  final bool agotada;
  int _siguiente;
  int vecesPedido = 0;
  UnidadDeTrabajo? uowRecibida;

  @override
  Future<void> iniciar(BloqueDeNumeracion bloque, UnidadDeTrabajo uow) async {
    _siguiente = bloque.desde;
  }

  @override
  Future<ResultadoDeCodigo> siguiente(UnidadDeTrabajo uow) async {
    vecesPedido++;
    uowRecibida = uow;
    _diario.pasos.add('pide código');
    if (agotada) {
      return const TramoDeClientesAgotado(
        'El tramo de códigos de este equipo se agotó. Contacte a quien da soporte.',
      );
    }
    return CodigoAsignado(CodigoCliente(_siguiente++));
  }
}

class _RepositorioFalso implements RepositorioClientes {
  _RepositorioFalso(this._diario);

  final _Diario _diario;
  final List<Cliente> guardados = <Cliente>[];
  final List<Cliente> actualizados = <Cliente>[];
  UnidadDeTrabajo? uowRecibida;

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async {
    _diario.pasos.add('guarda cliente');
    guardados.add(cliente);
    uowRecibida = uow;
  }

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) async {
    actualizados.add(cliente);
  }

  @override

  Future<List<Cliente>> buscar(String texto) =>

      throw UnimplementedError('este doble no busca clientes');

  @override
  Future<Cliente?> porId(String id) async {
    for (final Cliente c in guardados) {
      if (c.id == id) {
        return c;
      }
    }
    return null;
  }
}

/// Arma la cadena real de control de acceso, que es la única fuente de permisos.
ControlDeAcceso _control(RepositorioUsuariosEnMemoria usuarios) => ControlDeAcceso(
      repositorioUsuarios: usuarios,
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );

const Sesion _sesionDeGabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

const Sesion _sesionDeSoporte = Sesion(
  idUsuario: 'id-soporte',
  nombre: 'soporte',
  rol: Rol.soporte,
);

Future<PermisoSimple> _permisoPara(Sesion sesion, Accion accion) async {
  final Permiso permiso = await _control(RepositorioUsuariosEnMemoria()).autorizar(
    sesion,
    accion,
  );
  return permiso as PermisoSimple;
}

class _Escenario {
  _Escenario({bool agotada = false, bool fallaAlConfirmar = false})
      : diario = _Diario() {
    secuencia = _SecuenciaFalsa(diario, agotada: agotada);
    repositorio = _RepositorioFalso(diario);
    motor = _MotorFalso(diario, fallaAlConfirmar: fallaAlConfirmar);
    caso = RegistrarCliente(
      repositorio: repositorio,
      secuencia: secuencia,
      ejecutor: EjecutorDeTransacciones(motor),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
    );
  }

  final _Diario diario;
  late final _SecuenciaFalsa secuencia;
  late final _RepositorioFalso repositorio;
  late final _MotorFalso motor;
  late final RegistrarCliente caso;
}

void main() {
  group('el alta guarda y numera', () {
    test('el primer cliente recibe el primer código y queda guardado', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      final Cliente cliente = await e.caso.ejecutar(
        permiso,
        _sesionDeGabriela.idUsuario,
        const DatosDeCliente(nombre: 'María Rodríguez', whatsapp: '88888888'),
      );

      expect(cliente.codigo, const CodigoCliente(1));
      expect(cliente.nombre, 'María Rodríguez');
      expect(cliente.creadoEn, _ahora);
      expect(e.repositorio.guardados, hasLength(1));
    });

    test('el siguiente recibe el código inmediatamente posterior', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      await e.caso.ejecutar(permiso, _sesionDeGabriela.idUsuario,
          const DatosDeCliente(nombre: 'Primera'));
      final Cliente segundo = await e.caso.ejecutar(
          permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: 'Segundo'));

      expect(segundo.codigo, const CodigoCliente(2));
    });

    test('el código y el guardado comparten la misma transacción', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      await e.caso.ejecutar(
          permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: 'Alguien'));

      expect(e.motor.transaccionesAbiertas, 1);
      expect(
        e.diario.pasos,
        <String>['abre transacción', 'pide código', 'guarda cliente', 'confirma'],
      );
      expect(e.repositorio.uowRecibida, same(e.secuencia.uowRecibida),
          reason: 'Si no es la misma unidad, no comparten suerte y el requisito no funcional deja de valer.');
    });

    test('el identificador entra por el puerto, no lo fabrica la entidad', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      final Cliente cliente = await e.caso.ejecutar(
          permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: 'Alguien'));

      expect(cliente.id, 'id-1');
    });
  });

  group('quién puede', () {
    test('el rol soporte no obtiene permiso para administrar clientes', () async {
      final Permiso permiso = await _control(RepositorioUsuariosEnMemoria()).autorizar(
        _sesionDeSoporte,
        Accion.administrarClientes,
      );

      expect(permiso, isA<Denegado>());
    });

    test('propietario y colaboradora obtienen un permiso simple, sin segundo factor',
        () async {
      for (final Sesion sesion in <Sesion>[
        _sesionDeGabriela,
        const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
      ]) {
        final Permiso permiso = await _control(RepositorioUsuariosEnMemoria()).autorizar(
          sesion,
          Accion.administrarClientes,
        );
        expect(permiso, isA<PermisoSimple>(),
            reason: 'Administrar clientes no exige segundo factor: no mueve dinero. Que no '
                'lo exija es tan parte de la regla como que lo exijan las otras siete.');
      }
    });
  });

  group('el permiso llega por parámetro y se verifica', () {
    test('un permiso otorgado para otra acción no sirve, y no deja efecto', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple ajeno = await _permisoPara(
        const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
        Accion.consultarCuentasPorCobrar,
      );

      await expectLater(
        e.caso.ejecutar(ajeno, 'id-rafael', const DatosDeCliente(nombre: 'Alguien')),
        throwsA(isA<PermisoInvalido>()),
      );

      expect(e.repositorio.guardados, isEmpty);
      expect(e.secuencia.vecesPedido, 0);
      expect(e.motor.transaccionesAbiertas, 0,
          reason: 'El permiso se verifica antes de cualquier efecto: si la transacción se '
              'abrió, el rechazo llegó tarde.');
    });

    test('un permiso otorgado a otra persona no sirve, y no deja efecto', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple deGabriela =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      await expectLater(
        e.caso.ejecutar(deGabriela, 'id-rafael', const DatosDeCliente(nombre: 'Alguien')),
        throwsA(isA<PermisoInvalido>()),
      );

      expect(e.repositorio.guardados, isEmpty);
      expect(e.secuencia.vecesPedido, 0);
    });
  });

  group('lo que no se completa no deja rastro', () {
    test('el nombre vacío se rechaza antes de abrir la transacción', () async {
      final _Escenario e = _Escenario();
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      await expectLater(
        e.caso.ejecutar(
            permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: '   ')),
        throwsA(isA<NombreDeClienteVacio>()),
      );

      expect(e.motor.transaccionesAbiertas, 0,
          reason: 'Abrir una transacción para descubrir que el nombre está vacío es trabajo '
              'tirado, y en algunas implementaciones deja el contador tocado.');
      expect(e.secuencia.vecesPedido, 0);
    });

    test('el tramo agotado rechaza el alta y no guarda nada', () async {
      final _Escenario e = _Escenario(agotada: true);
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      await expectLater(
        e.caso.ejecutar(
            permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: 'Alguien')),
        throwsA(isA<SinCodigosDisponibles>()),
      );

      expect(e.repositorio.guardados, isEmpty);
    });

    test('el motivo del agotamiento no promete ampliar el rango', () async {
      final _Escenario e = _Escenario(agotada: true);
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      try {
        await e.caso.ejecutar(
            permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: 'Alguien'));
        fail('Debió rechazar el alta');
      } on SinCodigosDisponibles catch (error) {
        expect(error.motivo.toLowerCase(), isNot(contains('ampliar')));
        expect(error.motivo.toLowerCase(), contains('soporte'));
      }
    });

    test('si la transacción falla al confirmar, no queda cliente', () async {
      final _Escenario e = _Escenario(fallaAlConfirmar: true);
      final PermisoSimple permiso =
          await _permisoPara(_sesionDeGabriela, Accion.administrarClientes);

      await expectLater(
        e.caso.ejecutar(
            permiso, _sesionDeGabriela.idUsuario, const DatosDeCliente(nombre: 'Alguien')),
        throwsA(isA<StateError>()),
      );

      expect(e.diario.pasos.last, 'deshace');
    });
  });
}
