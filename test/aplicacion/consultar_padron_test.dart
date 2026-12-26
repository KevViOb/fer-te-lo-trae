import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_padron.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/padron_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

const Sesion _gabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

class _Padron implements PadronDeClientes {
  int lecturas = 0;

  @override
  Future<List<Cliente>> todos() async {
    lecturas++;
    return <Cliente>[
      Cliente(
        id: 'id-cliente',
        codigo: const CodigoCliente(1),
        nombre: 'Ana',
        creadoEn: DateTime.utc(2026, 12, 23),
      ),
    ];
  }
}

Future<PermisoSimple> _permiso(Accion accion) async => await ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(DateTime.utc(2026, 12, 23)),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(_gabriela, accion) as PermisoSimple;

void main() {
  test('con el permiso de administrar clientes devuelve el padrón', () async {
    final _Padron padron = _Padron();

    final List<Cliente> todos = await ConsultarPadron(padron).ejecutar(
      permiso: await _permiso(Accion.administrarClientes),
      idUsuario: _gabriela.idUsuario,
    );

    expect(todos.map((Cliente c) => c.nombre), <String>['Ana']);
  });

  test('el permiso de otra acción no sirve, y no se lee nada', () async {
    final _Padron padron = _Padron();

    await expectLater(
      ConsultarPadron(padron).ejecutar(
        permiso: await _permiso(Accion.consultarFacturas),
        idUsuario: _gabriela.idUsuario,
      ),
      throwsA(isA<PermisoInvalido>()),
    );
    expect(padron.lecturas, 0);
  });

  test('el permiso de otra persona no sirve, y no se lee nada', () async {
    final _Padron padron = _Padron();

    await expectLater(
      ConsultarPadron(padron).ejecutar(
        permiso: await _permiso(Accion.administrarClientes),
        idUsuario: 'id-otra-persona',
      ),
      throwsA(isA<PermisoInvalido>()),
    );
    expect(padron.lecturas, 0);
  });
}
