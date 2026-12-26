import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/producir_papel.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/generador_pdf.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/credito/abono.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/abonos_impresos.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cliente_impreso.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_electronico.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 9, 14, 15, 30);

final Cliente _ana = Cliente(
  id: 'uuid-ana',
  codigo: const CodigoCliente(7),
  nombre: 'Ana Pérez',
  creadoEn: _ahora,
);

final Cliente _alberto = Cliente(
  id: 'uuid-alberto',
  codigo: const CodigoCliente(12),
  nombre: 'Alberto Rojas Solano',
  creadoEn: _ahora,
);

Factura _factura({
  String? clienteId,
  String id = 'f-1',
  EstadoDeFactura estado = EstadoDeFactura.emitida,
}) =>
    Factura(
      id: id,
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 8000),
      fechaHora: _ahora,
      diaContable: DiaContable.deEmision(_ahora),
      clienteId: clienteId,
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: <LineaDocumento>[
        LineaProducto(
          id: 'l-1',
          orden: 1,
          descripcion: 'Tenis',
          cantidad: 1,
          precioUnitario: Colones.de(30000),
          descuento: const SinDescuento(),
        ),
      ],
      descuentoTotal: const SinDescuento(),
      estado: estado,
      pagos: const <Pago>[],
    );

/// Anota qué cliente recibió, y nada más.
class _Generador implements GeneradorPDF {
  final List<ClienteImpreso?> recibidos = <ClienteImpreso?>[];
  final List<AbonosImpresos?> abonosRecibidos = <AbonosImpresos?>[];

  @override
  Future<Uint8List> generar(
    Documento documento,
    ClienteImpreso? cliente,
    AbonosImpresos? abonos,
  ) async {
    recibidos.add(cliente);
    abonosRecibidos.add(abonos);
    return Uint8List.fromList(<int>[37, 80, 68, 70]);
  }
}

/// El padrón del equipo.
class _Clientes implements RepositorioClientes {
  _Clientes(Iterable<Cliente> conocidos)
      : _porId = <String, Cliente>{
          for (final Cliente cliente in conocidos) cliente.id: cliente,
        };

  final Map<String, Cliente> _porId;
  final List<String> consultados = <String>[];

  @override
  Future<Cliente?> porId(String id) async {
    consultados.add(id);
    return _porId[id];
  }

  @override
  Future<void> guardar(Cliente cliente, UnidadDeTrabajo uow) =>
      throw UnimplementedError('este doble no da de alta clientes');

  @override
  Future<void> actualizarDatos(Cliente cliente,
          {required Cliente leido, required UnidadDeTrabajo uow}) =>
      throw UnimplementedError('este doble no edita clientes');

  @override
  Future<List<Cliente>> buscar(String texto) =>
      throw UnimplementedError('este doble no busca clientes');
}

void main() {
  group('producir el papel — el cliente se resuelve en el núcleo', () {
    late _Generador generador;
    late _Clientes clientes;
    late ProducirPapelDeFactura papel;

    setUp(() {
      generador = _Generador();
      clientes = _Clientes(<Cliente>[_ana, _alberto]);
      papel = ProducirPapelDeFactura(
        pdf: generador,
        clientes: clientes,
        cuentas: CuentasDelPapel(),
        reloj: RelojFijo(_ahora),
      );
    });

    test('sin cliente, el generador recibe null y el padrón no se consulta', () async {
      await papel.de(_factura());

      expect(generador.recibidos, <ClienteImpreso?>[null]);
      expect(clientes.consultados, isEmpty);
    });

    test('con cliente, el generador recibe el código y el nombre de ese cliente', () async {
      await papel.de(_factura(clienteId: 'uuid-alberto'));

      expect(clientes.consultados, <String>['uuid-alberto']);
      final ClienteImpreso? recibido = generador.recibidos.single;
      expect(recibido, isNotNull, reason: 'El papel de una venta con cliente tiene que nombrarlo.');
      expect(recibido!.nombre, 'Alberto Rojas Solano');
      expect(recibido.codigo, '0012');
    });

    test('un cliente que este equipo no tiene lanza ClienteAusente, y no se genera nada', () async {
      await expectLater(
        papel.de(_factura(clienteId: 'uuid-que-no-esta')),
        throwsA(
          isA<ClienteAusente>().having(
            (ClienteAusente fallo) => fallo.clienteId,
            'clienteId',
            'uuid-que-no-esta',
          ),
        ),
      );
      expect(generador.recibidos, isEmpty);
    });
  });

  group('producir el papel — los abonos de la factura', () {
    Abono abono(int monto) => Abono(
          pago: PagoElectronico(
            id: 'a-$monto',
            monto: Colones.de(monto),
            fechaHora: _ahora,
            canal: CanalElectronico.sinpe,
          ),
          cuentaId: 'cta',
          diaContable: DiaContable.deEmision(_ahora),
          usuarioId: 'u-1',
        );

    test('pide los de esa factura y no los de otra del mismo cliente', () async {
      final _Generador generador = _Generador();
      final CuentasDelPapel cuentas = CuentasDelPapel(<String, List<Abono>>{
        'f-1': <Abono>[abono(12000)],
        'f-2': <Abono>[abono(999)],
      });
      await ProducirPapelDeFactura(
        pdf: generador,
        clientes: _Clientes(<Cliente>[_ana]),
        cuentas: cuentas,
        reloj: RelojFijo(_ahora),
      ).de(_factura(clienteId: 'uuid-ana', estado: EstadoDeFactura.fiada));

      expect(cuentas.consultadas, <String>['f-1']);
      final AbonosImpresos abonos = generador.abonosRecibidos.single!;
      expect(abonos.totalAbonado, '₡12 000');
      expect(abonos.saldo, '₡18 000');
      expect(abonos.al, _ahora);
    });

    test('la hora del saldo se toma antes de leer los abonos', () async {
      final _Generador generador = _Generador();
      final RelojFijo reloj = RelojFijo(_ahora);
      await ProducirPapelDeFactura(
        pdf: generador,
        clientes: _Clientes(<Cliente>[]),
        cuentas: CuentasDelPapel()
          ..alLeer = () => reloj.ahora = _ahora.add(const Duration(minutes: 5)),
        reloj: reloj,
      ).de(_factura(estado: EstadoDeFactura.fiada));

      expect(generador.abonosRecibidos.single!.al, _ahora);
    });

    test('si no se pueden leer, no hay papel', () async {
      final _Generador generador = _Generador();
      await expectLater(
        ProducirPapelDeFactura(
          pdf: generador,
          clientes: _Clientes(<Cliente>[]),
          cuentas: CuentasDelPapel()..alLeer = () => throw StateError('la base no respondió'),
          reloj: RelojFijo(_ahora),
        ).de(_factura(estado: EstadoDeFactura.fiada)),
        throwsStateError,
      );
      expect(generador.recibidos, isEmpty);
    });

    test('destaca el abono que se le dice, y sin decirlo el último', () async {
      final _Generador generador = _Generador();
      final Factura factura = _factura(estado: EstadoDeFactura.fiada);
      final ProducirPapelDeFactura papel = ProducirPapelDeFactura(
        pdf: generador,
        clientes: _Clientes(<Cliente>[]),
        cuentas: CuentasDelPapel(<String, List<Abono>>{
          'f-1': <Abono>[abono(12000), abono(999)],
        }),
        reloj: RelojFijo(_ahora),
      );

      final PapelDeFactura dicho = await papel.de(factura, abonoId: 'a-12000');
      expect(dicho.numeroDeAbono, 1);
      expect(dicho.factura, same(factura));
      expect(generador.abonosRecibidos.last!.este!.abono.monto, '₡12 000');

      expect((await papel.de(factura)).numeroDeAbono, 2);
      expect(generador.abonosRecibidos.last!.este!.abono.monto, '₡999');
      await expectLater(papel.de(factura, abonoId: 'de-otra'), throwsStateError);
      expect(generador.recibidos, hasLength(2));
    });

    test('el papel de la venta no es de ningún abono', () async {
      final PapelDeFactura papel = await ProducirPapelDeFactura(
        pdf: _Generador(),
        clientes: _Clientes(<Cliente>[]),
        cuentas: CuentasDelPapel(),
        reloj: RelojFijo(_ahora),
      ).de(_factura(estado: EstadoDeFactura.fiada));

      expect(papel.numeroDeAbono, isNull);
    });
  });
}
