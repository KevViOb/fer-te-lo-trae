import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _alta = DateTime.utc(2026, 8, 20, 9, 0);

const Sesion _gabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

class _RepositorioFalso implements RepositorioClientes {
  _RepositorioFalso([Cliente? inicial]) {
    if (inicial != null) {
      _porId[inicial.id] = inicial;
    }
  }

  final Map<String, Cliente> _porId = <String, Cliente>{};
  int vecesActualizado = 0;

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) async {
    _porId[cliente.id] = cliente;
  }

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) async {
    vecesActualizado++;
    final Cliente? actual = _porId[cliente.id];
    if (actual == null) {
      throw ClienteNoEncontrado(cliente.id);
    }
    if (actual.nombre != leido.nombre ||
        actual.whatsapp != leido.whatsapp ||
        actual.correo != leido.correo) {
      throw ClienteCambiado(actual);
    }
    _porId[cliente.id] = cliente;
  }

  @override

  Future<List<Cliente>> buscar(String texto) =>

      throw UnimplementedError('este doble no busca clientes');

  @override
  Future<Cliente?> porId(String id) async => _porId[id];
}

Cliente _existente() => Cliente(
      id: 'id-cliente',
      codigo: const CodigoCliente(42),
      nombre: 'María Rodríguez',
      whatsapp: '88888888',
      creadoEn: _alta,
    );

Future<PermisoSimple> _permiso(Sesion sesion, Accion accion) async =>
    await ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_alta),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion) as PermisoSimple;

EditarCliente _caso(_RepositorioFalso repositorio, [BitacoraEnMemoria? bitacora]) =>
    EditarCliente(
      repositorio: repositorio,
      bitacora: bitacora ?? BitacoraEnMemoria(),
      ejecutor: EjecutorDeTransacciones(MotorEnMemoria()),
      reloj: RelojFijo(_momentoDeCorregir),
      identificadores: GeneradorEnSecuencia(),
    );

final DateTime _momentoDeCorregir = DateTime.utc(2026, 12, 23, 16);

void main() {
  group('editar conserva el código', () {
    test('cambia los datos y el código sigue siendo el mismo', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(_existente());
      final EditarCliente caso = _caso(repositorio);
      final PermisoSimple permiso = await _permiso(_gabriela, Accion.administrarClientes);

      final Cliente despues = await caso.ejecutar(
        permiso,
        _gabriela.idUsuario,
        _existente(),
        const DatosDeCliente(
          nombre: 'María R. Solano',
          whatsapp: '77777777',
          correo: 'maria@correo.com',
        ),
      );

      expect(despues.codigo, const CodigoCliente(42));
      expect(despues.nombre, 'María R. Solano');
      expect(despues.whatsapp, '77777777');
      expect(repositorio.vecesActualizado, 1);
    });

    test('conserva el identificador y el instante del alta', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(_existente());
      final EditarCliente caso = _caso(repositorio);
      final PermisoSimple permiso = await _permiso(_gabriela, Accion.administrarClientes);

      final Cliente despues = await caso.ejecutar(permiso, _gabriela.idUsuario, _existente(),
          const DatosDeCliente(nombre: 'Otro nombre'));

      expect(despues.id, 'id-cliente');
      expect(despues.creadoEn, _alta);
    });
  });

  group('lo que no se puede hacer', () {
    test('editar un cliente que no existe falla ruidosamente', () async {
      final EditarCliente caso = _caso(_RepositorioFalso());
      final PermisoSimple permiso = await _permiso(_gabriela, Accion.administrarClientes);

      await expectLater(
        caso.ejecutar(permiso, _gabriela.idUsuario, _existente(),
            const DatosDeCliente(nombre: 'Alguien')),
        throwsA(isA<ClienteNoEncontrado>()),
      );
    });

    test('un permiso de otra acción no sirve, y no deja efecto', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(_existente());
      final EditarCliente caso = _caso(repositorio);
      final PermisoSimple ajeno = await _permiso(
        const Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario),
        Accion.consultarCuentasPorCobrar,
      );

      await expectLater(
        caso.ejecutar(ajeno, 'id-rafael', _existente(),
            const DatosDeCliente(nombre: 'Alguien')),
        throwsA(isA<PermisoInvalido>()),
      );

      expect(repositorio.vecesActualizado, 0);
    });

    test('el nombre vacío se rechaza también al editar', () async {
      final _RepositorioFalso repositorio = _RepositorioFalso(_existente());
      final EditarCliente caso = _caso(repositorio);
      final PermisoSimple permiso = await _permiso(_gabriela, Accion.administrarClientes);

      await expectLater(
        caso.ejecutar(permiso, _gabriela.idUsuario, _existente(),
            const DatosDeCliente(nombre: '  ')),
        throwsA(isA<NombreDeClienteVacio>()),
      );

      expect(repositorio.vecesActualizado, 0);
    });
  });

  group('la corrección queda asentada', () {
    Future<PermisoSimple> permiso() => _permiso(_gabriela, Accion.administrarClientes);

    test('con autor, momento y el código, sin los datos del cliente', () async {
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();

      await _caso(_RepositorioFalso(_existente()), bitacora).ejecutar(
        await permiso(),
        _gabriela.idUsuario,
        _existente(),
        const DatosDeCliente(
            nombre: 'Nombre Nuevo', whatsapp: '6000-0000', correo: 'nuevo@correo.example'),
      );

      final AsientoBitacora asiento = bitacora.asientos.single;
      expect(asiento.tipo, 'cliente.corregido');
      expect(asiento.idAutor, _gabriela.idUsuario);
      expect(asiento.momento, _momentoDeCorregir);
      expect(asiento.detalle, '0042');
    });

    test('la marca es la hora de la corrección', () async {
      final Cliente despues = await _caso(_RepositorioFalso(_existente())).ejecutar(
          await permiso(), _gabriela.idUsuario, _existente(), const DatosDeCliente(nombre: 'Otra'));

      expect(despues.modificadoEn, _momentoDeCorregir);
    });

    test('con el reloj atrasado, la marca no retrocede y el asiento dice la hora real', () async {
      final DateTime adelantada = _momentoDeCorregir.add(const Duration(days: 2));
      final Cliente leido = _existente().conDatos(modificadoEn: adelantada);
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();

      final Cliente despues = await _caso(_RepositorioFalso(leido), bitacora).ejecutar(
          await permiso(), _gabriela.idUsuario, leido, const DatosDeCliente(nombre: 'Otra'));

      expect(despues.modificadoEn, adelantada.add(const Duration(milliseconds: 1)));
      expect(bitacora.asientos.single.momento, _momentoDeCorregir);
    });

    test('sin cambios respecto de lo leído ni escribe ni asienta', () async {
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
      final _RepositorioFalso repositorio = _RepositorioFalso(_existente());

      final Cliente despues = await _caso(repositorio, bitacora).ejecutar(
        await permiso(),
        _gabriela.idUsuario,
        _existente(),
        const DatosDeCliente(nombre: ' María  Rodríguez ', whatsapp: '88888888', correo: ''),
      );

      expect(despues.nombre, 'María Rodríguez');
      expect(repositorio.vecesActualizado, 0);
      expect(bitacora.asientos, isEmpty);
    });

    for (final (String campo, DatosDeCliente datos) in <(String, DatosDeCliente)>[
      ('el nombre', const DatosDeCliente(nombre: 'Otra', whatsapp: '88888888')),
      ('el WhatsApp', const DatosDeCliente(nombre: 'María Rodríguez', whatsapp: '')),
      (
        'el correo',
        const DatosDeCliente(
            nombre: 'María Rodríguez', whatsapp: '88888888', correo: 'm@correo.example')
      ),
    ]) {
      test('cambiar solo $campo sí se escribe y se asienta', () async {
        final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
        final _RepositorioFalso repositorio = _RepositorioFalso(_existente());

        await _caso(repositorio, bitacora)
            .ejecutar(await permiso(), _gabriela.idUsuario, _existente(), datos);

        expect(repositorio.vecesActualizado, 1);
        expect(bitacora.asientos, hasLength(1));
      });
    }

    test('si ya no está como se leyó, no se asienta nada', () async {
      final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
      final _RepositorioFalso repositorio =
          _RepositorioFalso(_existente().conDatos(whatsapp: '6000-0000'));

      await expectLater(
        _caso(repositorio, bitacora).ejecutar(await permiso(), _gabriela.idUsuario, _existente(),
            const DatosDeCliente(nombre: 'Otra')),
        throwsA(isA<ClienteCambiado>()),
      );
      expect(bitacora.asientos, isEmpty);
    });
  });
}
