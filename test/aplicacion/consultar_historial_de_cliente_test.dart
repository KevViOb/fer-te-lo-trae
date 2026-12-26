import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_historial_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/historial_de_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/padron_de_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/compras_de_cliente.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

const Sesion _rafael =
    Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);

Cliente _cliente(int codigo, String nombre, {String? whatsapp}) => Cliente(
      id: 'c-$codigo',
      codigo: CodigoCliente(codigo),
      nombre: nombre,
      whatsapp: whatsapp,
      creadoEn: DateTime.utc(2026, 12, 1),
    );

class _Historial implements HistorialDeCliente {
  final List<String> pedidos = <String>[];

  @override
  Future<List<CompraDeCliente>> de(String clienteId) async {
    pedidos.add(clienteId);
    return const <CompraDeCliente>[];
  }
}

class _Padron implements PadronDeClientes {
  _Padron([this.clientes = const <Cliente>[]]);

  final List<Cliente> clientes;
  int lecturas = 0;

  @override
  Future<List<Cliente>> todos() async {
    lecturas++;
    return clientes;
  }
}

Future<PermisoSimple> _permiso(Accion accion) async => await ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(DateTime.utc(2026, 12, 24)),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(_rafael, accion) as PermisoSimple;

void main() {
  final Cliente ana = _cliente(1, 'Ana Mora', whatsapp: '8888-8888');

  Future<HistorialDeCompras> consultar(_Padron padron, {_Historial? historial}) async =>
      ConsultarHistorialDeCliente(historial: historial ?? _Historial(), padron: padron).ejecutar(
        permiso: await _permiso(Accion.consultarHistorialDeCliente),
        idUsuario: _rafael.idUsuario,
        cliente: ana,
      );

  for (final (String caso, Accion accion, String usuario) in <(String, Accion, String)>[
    ('de otra acción', Accion.consultarCuentasPorCobrar, 'id-rafael'),
    ('de otra persona', Accion.consultarHistorialDeCliente, 'id-gabriela'),
  ]) {
    test('el permiso $caso no sirve, y no se lee nada', () async {
      final _Historial historial = _Historial();
      final _Padron padron = _Padron();

      await expectLater(
        ConsultarHistorialDeCliente(historial: historial, padron: padron).ejecutar(
          permiso: await _permiso(accion),
          idUsuario: usuario,
          cliente: ana,
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(historial.pedidos, isEmpty);
      expect(padron.lecturas, 0);
    });
  }

  test('pide las compras de ese cliente y de ningún otro', () async {
    final _Historial historial = _Historial();
    await consultar(_Padron(), historial: historial);

    expect(historial.pedidos, <String>['c-1']);
  });

  test('avisa del parecido por nombre y por WhatsApp, por código, sin él mismo', () async {
    final HistorialDeCompras h = await consultar(_Padron(<Cliente>[
      _cliente(4, 'Anita', whatsapp: '+506 8888 8888'),
      ana,
      _cliente(3, 'Luis Rojas', whatsapp: '7777-7777'),
      _cliente(2, 'ANA MORÁ'),
    ]));

    expect(h.parecidos.map((Cliente c) => c.id), <String>['c-2', 'c-4']);
  });
}
