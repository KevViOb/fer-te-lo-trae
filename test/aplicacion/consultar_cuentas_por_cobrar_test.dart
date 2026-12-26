import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_cuentas_por_cobrar.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_de_la_deuda.dart';
import 'package:fertelotrae/nucleo/dominio/credito/cuenta_por_cobrar.dart';
import 'package:fertelotrae/nucleo/dominio/credito/deuda_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 6, 15, 0);

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);
const Sesion _soporte = Sesion(idUsuario: 'id-soporte', nombre: 'soporte', rol: Rol.soporte);

DeudaDeCliente _deuda(String id, String nombre, int saldo, {int cuentas = 1}) => DeudaDeCliente(
      clienteId: id,
      codigo: const CodigoCliente(8000),
      nombre: nombre,
      saldo: Colones.de(saldo),
      cuentas: cuentas,
    );

/// El doble del puerto.
class _Cuentas implements RepositorioCuentasPorCobrar {
  _Cuentas({this.deudores = const <DeudaDeCliente>[], this.detalle = const <CuentaDeLaDeuda>[]});

  final List<DeudaDeCliente> deudores;
  final List<CuentaDeLaDeuda> detalle;
  final List<String> consultados = <String>[];

  @override
  Future<List<Abono>> abonosDe(String documentoId) async =>
      const <Abono>[];

  @override
  Future<List<DeudaDeCliente>> quienesDeben() async => deudores;

  @override
  Future<List<CuentaDeLaDeuda>> deudaDe(String clienteId) async {
    consultados.add(clienteId);
    return detalle;
  }

  @override
  Future<void> anular(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no anula cuentas');
  @override
  Future<void> abrir(CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no abre cuentas');
  @override
  Future<Colones> saldoDe(String clienteId) =>
      throw UnimplementedError('este doble no consolida un saldo');
  @override
  Future<CuentaPorCobrar?> cuentaDeFactura(String documentoId) =>
      throw UnimplementedError('este doble no busca por factura');
  @override
  Future<void> registrarAbono(Abono abono, CuentaPorCobrar cuenta, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no registra abonos');
}

Future<Permiso> _autorizar(Sesion sesion) async {
  final ControlDeAcceso control = ControlDeAcceso(
    repositorioUsuarios: RepositorioUsuariosEnMemoria(),
    segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
    bitacora: BitacoraEnMemoria(),
    reloj: RelojFijo(_ahora),
    identificadores: GeneradorEnSecuencia(),
    autenticacion: Autenticacion(DerivadorFalso()),
  );
  return control.autorizar(sesion, Accion.consultarCuentasPorCobrar);
}

Future<PermisoSimple> _permiso(Sesion sesion) async =>
    await _autorizar(sesion) as PermisoSimple;

void main() {
  group('ConsultarCuentasPorCobrar — el permiso', () {
    test('se exige antes de leer nada, en quienesDeben', () async {
      final _Cuentas cuentas = _Cuentas(deudores: <DeudaDeCliente>[_deuda('a', 'Ana', 1000)]);
      final ConsultarCuentasPorCobrar caso = ConsultarCuentasPorCobrar(cuentas);

      await expectLater(
        caso.quienesDeben(permiso: await _permiso(_rafael), idUsuario: 'otro-usuario'),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('se exige también en deudaDe, y no se consulta a nadie', () async {
      final _Cuentas cuentas = _Cuentas();
      final ConsultarCuentasPorCobrar caso = ConsultarCuentasPorCobrar(cuentas);

      await expectLater(
        caso.deudaDe(
          permiso: await _permiso(_rafael),
          idUsuario: 'otro-usuario',
          clienteId: 'id-ana',
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(cuentas.consultados, isEmpty);
    });

    test('el propietario puede', () async {
      expect(await _autorizar(_rafael), isA<PermisoSimple>());
    });

    test('la colaboradora NO puede: la fila es de propietario solamente', () async {
      expect(await _autorizar(_gabriela), isA<Denegado>());
    });

    test('soporte tampoco: es el mínimo privilegio del desarrollador', () async {
      expect(await _autorizar(_soporte), isA<Denegado>());
    });

    test('NO exige segundo factor, y la política lo dice', () async {
      expect(
        const PoliticaSegundoFactor().exige(Accion.consultarCuentasPorCobrar),
        isFalse,
        reason: 'Si algún día se decide que sí, tiene que ser una decisión y no un descuido: '
            'esta prueba la vuelve visible.',
      );
      expect(await _autorizar(_rafael), isA<PermisoSimple>());
    });
  });

  group('ConsultarCuentasPorCobrar — lo que devuelve', () {
    test('devuelve los deudores tal como el repositorio los ordenó', () async {
      final _Cuentas cuentas = _Cuentas(deudores: <DeudaDeCliente>[
        _deuda('b', 'Bea', 90000),
        _deuda('a', 'Ana', 30000),
      ]);

      final List<DeudaDeCliente> deudores = await ConsultarCuentasPorCobrar(cuentas)
          .quienesDeben(permiso: await _permiso(_rafael), idUsuario: 'id-rafael');

      expect(deudores.map((DeudaDeCliente d) => d.nombre).toList(), <String>['Bea', 'Ana']);
    });

    test('sin nadie debiendo devuelve la lista vacía', () async {
      expect(
        await ConsultarCuentasPorCobrar(_Cuentas())
            .quienesDeben(permiso: await _permiso(_rafael), idUsuario: 'id-rafael'),
        isEmpty,
      );
    });

    test('pregunta por el cliente pedido y devuelve lo que trajo', () async {
      final CuentaDeLaDeuda cuenta = CuentaDeLaDeuda(
        cuentaId: 'cxc-1',
        facturaId: 'f-1',
        numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
        fechaHora: _ahora,
        montoOriginal: Colones.de(45000),
        saldo: Colones.de(30000),
        abonos: const <Abono>[],
      );
      final _Cuentas cuentas = _Cuentas(detalle: <CuentaDeLaDeuda>[cuenta]);

      final List<CuentaDeLaDeuda> detalle = await ConsultarCuentasPorCobrar(cuentas).deudaDe(
        permiso: await _permiso(_rafael),
        idUsuario: 'id-rafael',
        clienteId: 'id-bea',
      );

      expect(cuentas.consultados, <String>['id-bea']);
      expect(detalle.single.numero.presentado, 'F-8001');
    });
  });

  group('ConsultarCuentasPorCobrar — el total por cobrar', () {
    test('es la suma de lo listado', () {
      expect(
        ConsultarCuentasPorCobrar.totalPorCobrar(<DeudaDeCliente>[
          _deuda('a', 'Ana', 30000),
          _deuda('b', 'Bea', 90000),
          _deuda('c', 'Caro', 5000),
        ]),
        Colones.de(125000),
      );
    });

    test('sin deudores el total es cero, no un nulo', () {
      expect(
        ConsultarCuentasPorCobrar.totalPorCobrar(const <DeudaDeCliente>[]),
        Colones.cero,
      );
    });

    test('sale de la MISMA lista que se muestra, y ahí está la garantía', () async {
      final _Cuentas cuentas = _Cuentas(deudores: <DeudaDeCliente>[
        _deuda('a', 'Ana', 30000),
        _deuda('b', 'Bea', 90000),
      ]);

      final List<DeudaDeCliente> deudores = await ConsultarCuentasPorCobrar(cuentas)
          .quienesDeben(permiso: await _permiso(_rafael), idUsuario: 'id-rafael');

      expect(
        ConsultarCuentasPorCobrar.totalPorCobrar(deudores),
        deudores.fold<Colones>(Colones.cero, (Colones s, DeudaDeCliente d) => s + d.saldo),
      );
    });
  });

  group('CuentaDeLaDeuda — lo abonado se deriva', () {
    test('es el original menos el saldo, y no la suma de los abonos', () {
      final CuentaDeLaDeuda c = CuentaDeLaDeuda(
        cuentaId: 'cxc-1',
        facturaId: 'f-1',
        numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8001),
        fechaHora: _ahora,
        montoOriginal: Colones.de(45000),
        saldo: Colones.de(30000),
        abonos: const <Abono>[],
      );

      expect(
        c.abonado,
        Colones.de(15000),
        reason: 'La lista de abonos está vacía a propósito: si `abonado` los sumara, esto daría '
            'cero y la pantalla diría que no pagó nada sobre una deuda que sí bajó.',
      );
    });
  });
}
