import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/credito/estado_de_cuenta.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/juntar.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'registros_de_prueba.dart';

/// Junta en los dos sentidos.
RegistroDeVenta _juntas(RegistroDeVenta a, RegistroDeVenta b) {
  final RegistroDeVenta junta = juntarVentas(a, b);
  expect(juntarVentas(b, a), junta);
  return junta;
}

bool _conflicto(RegistroDeVenta a, RegistroDeVenta b) {
  final bool hay = ventasEnConflicto(a, b);
  expect(ventasEnConflicto(b, a), hay);
  return hay;
}

void main() {
  group('la versión de una venta', () {
    test('gana la corrección más reciente, entera', () {
      final RegistroDeVenta vieja = venta(con: version(total: 8000, corregidaEn: t0 + 10));
      final RegistroDeVenta nueva = venta(con: version(total: 9000, corregidaEn: t0 + 20));
      final RegistroDeVenta junta = _juntas(vieja, nueva);
      expect(junta.version.escritura, nueva.version.escritura);
      expect(junta.versionesPrevias, <int>[t0 + 10]);
      expect(_conflicto(vieja, nueva), isTrue);
    });

    test('la anulada gana aunque la corrección sea posterior', () {
      final RegistroDeVenta anulo = venta(con: version(anulacion: anulada(t0 + 10)));
      final RegistroDeVenta corrigio = venta(con: version(total: 9000, corregidaEn: t0 + 99));
      final RegistroDeVenta junta = _juntas(anulo, corrigio);
      expect(junta.estado, EstadoDeFactura.anulada);
      expect(junta.version.total, Colones.de(10000));
      expect(_conflicto(anulo, corrigio), isTrue);
    });

    test('abonada en el otro, queda anulada y por devolver todo lo abonado', () {
      final RegistroDeVenta anulo = venta(con: version(fiado: 10000, anulacion: anulada(t0 + 10)));
      final RegistroDeVenta abono_ =
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(4000, id: 'a')]);
      final RegistroDeVenta junta = _juntas(anulo, abono_);
      expect(junta.estado, EstadoDeFactura.anulada);
      expect(junta.estadoDeLaCuenta, EstadoDeCuenta.anulada);
      expect(anulo.montoPorDevolver, Colones.cero);
      expect(junta.montoPorDevolver, Colones.de(4000));
      expect(_conflicto(anulo, abono_), isFalse, reason: 'nadie corrigió nada: solo hay un aviso');
    });

    test('anulada en los dos: queda la anulación más reciente, y es un conflicto', () {
      final RegistroDeVenta una = venta(con: version(anulacion: anulada(t0 + 10, id: 'x')));
      final RegistroDeVenta otra = venta(con: version(anulacion: anulada(t0 + 20, id: 'y')));
      expect(_juntas(una, otra).version.anulacion!.id, 'y');
      expect(_conflicto(una, otra), isTrue);
    });

    test('con la misma marca los dos eligen la misma, y es un conflicto', () {
      final RegistroDeVenta una = venta(con: version(total: 8000, corregidaEn: t0 + 10));
      final RegistroDeVenta otra = venta(con: version(total: 9000, corregidaEn: t0 + 10));
      expect(_juntas(una, otra).version.escritura,
          anyOf(una.version.escritura, otra.version.escritura));
      expect(_conflicto(una, otra), isTrue);
    });

    test('quien ya conocía la versión del otro solo la actualizó: no hay conflicto', () {
      final RegistroDeVenta vieja = venta(con: version(total: 8000, corregidaEn: t0 + 10));
      final RegistroDeVenta nueva = venta(
        con: version(total: 9000, corregidaEn: t0 + 20),
        previas: <int>[t0, t0 + 10],
      );
      expect(_juntas(vieja, nueva), nueva);
      expect(_conflicto(vieja, nueva), isFalse);
    });

    test('la que nunca se corrigió la conoce quien la corrigió', () {
      final RegistroDeVenta emitida = venta();
      final RegistroDeVenta corregida =
          venta(con: version(total: 9000, corregidaEn: t0 + 20), previas: <int>[t0]);
      expect(_juntas(emitida, corregida), corregida);
      expect(_conflicto(emitida, corregida), isFalse);
    });

    test('dos correcciones que dicen lo mismo no son un conflicto', () {
      expect(
        _conflicto(
          venta(con: version(total: 9000, corregidaEn: t0 + 10)),
          venta(con: version(total: 9000, corregidaEn: t0 + 20)),
        ),
        isFalse,
      );
    });

    test('límite conocido: con la marca empatada, quien corrigió otra vez no se entera del otro', () {
      final RegistroDeVenta una = venta(
        con: version(total: 8000, corregidaEn: t0 + 11),
        previas: <int>[t0, t0 + 10],
      );
      final RegistroDeVenta otra =
          venta(con: version(total: 9000, corregidaEn: t0 + 10), previas: <int>[t0]);
      expect(_juntas(una, otra).version.escritura, una.version.escritura);
      expect(_conflicto(una, otra), isFalse);
    });

    test('un conflicto ya resuelto no vuelve a contarse con el tercer equipo', () {
      final RegistroDeVenta una = venta(con: version(total: 8000, corregidaEn: t0 + 10));
      final RegistroDeVenta otra = venta(con: version(total: 9000, corregidaEn: t0 + 20));
      expect(_conflicto(_juntas(una, otra), una), isFalse);
    });
  });

  group('los abonos', () {
    RegistroDeVenta con(List<RegistroDeAbono> abonos, {int fiado = 10000}) =>
        venta(con: version(fiado: fiado), abonos: abonos);

    test('se suman los de los dos, y el que tienen los dos cuenta una vez', () {
      final RegistroDeAbono comun = abono(1000, id: 'c');
      final RegistroDeVenta junta = _juntas(
        con(<RegistroDeAbono>[comun, abono(3000, id: 'a')]),
        con(<RegistroDeAbono>[comun, abono(2000, id: 'b')]),
      );
      expect(junta.abonos, hasLength(3));
      expect(junta.abonado, Colones.de(6000));
      expect(junta.saldo, Colones.de(4000));
      expect(junta.cobradoDeMas, Colones.cero);
      expect(junta.estado, EstadoDeFactura.fiada);
    });

    test('si sobra, la deuda queda en cero y lo demás es cobrado de más', () {
      final RegistroDeVenta junta = _juntas(
        con(<RegistroDeAbono>[abono(10000, id: 'a')]),
        con(<RegistroDeAbono>[abono(7000, id: 'b')]),
      );
      expect(junta.saldo, Colones.cero);
      expect(junta.cobradoDeMas, Colones.de(7000));
      expect(junta.abonado, Colones.de(17000));
      expect(junta.estado, EstadoDeFactura.pagada);
      expect(junta.estadoDeLaCuenta, EstadoDeCuenta.saldada);
    });

    test('corregida por debajo de lo abonado, vale la corrección y el abono queda', () {
      final RegistroDeVenta corregida =
          venta(con: version(total: 3000, fiado: 3000, corregidaEn: t0 + 10));
      final RegistroDeVenta junta = _juntas(corregida, con(<RegistroDeAbono>[abono(5000, id: 'a')]));
      expect(junta.version.fiado, Colones.de(3000));
      expect(junta.cobradoDeMas, Colones.de(2000));
    });

    test('corregida a contado, la cuenta queda en cero y todo es cobrado de más', () {
      final RegistroDeVenta corregida = venta(con: version(cliente: null, corregidaEn: t0 + 10));
      final RegistroDeVenta junta = _juntas(
        corregida,
        con(<RegistroDeAbono>[
          abono(5000, id: 'a', en: t0 + 9, cliente: 'berta'),
          abono(100, id: 'b', en: t0 + 5),
        ]),
      );
      expect(corregida.tieneCuenta, isFalse);
      expect(junta.tieneCuenta, isTrue);
      expect(junta.cobradoDeMas, Colones.de(5100));
      expect(junta.clienteDeLaCuenta, 'ana', reason: 'el del primer abono');
      expect(junta.estado, EstadoDeFactura.pagada);
    });

    test('corregida a otro cliente, la cuenta es del nuevo y el abono dice quién pagó', () {
      final RegistroDeVenta corregida =
          venta(con: version(cliente: 'berta', fiado: 10000, corregidaEn: t0 + 10));
      final RegistroDeVenta junta = _juntas(corregida, con(<RegistroDeAbono>[abono(5000, id: 'a')]));
      expect(junta.clienteDeLaCuenta, 'berta');
      expect(junta.abonos.single.clienteId, 'ana');
    });
  });

  group('lo que se calcula', () {
    test('monto por devolver: nulo sin cuenta, cero sin abonos', () {
      expect(venta(con: version(anulacion: anulada(t0 + 1))).montoPorDevolver, isNull);
      expect(venta(con: version(fiado: 4000, anulacion: anulada(t0 + 1))).montoPorDevolver,
          Colones.cero);
      expect(venta(con: version(fiado: 4000)).montoPorDevolver, isNull);
    });

    test('una factura de antes de registrar el cobro sigue emitida', () {
      final VersionDeVenta sinCobro = VersionDeVenta(
        clienteId: null,
        lineas: version().lineas,
        descuentoTotal: version().descuentoTotal,
        pagos: const <CobroRegistrado>[],
        fiado: Colones.cero,
      );
      expect(venta(con: sinCobro).estado, EstadoDeFactura.emitida);
      expect(venta().estado, EstadoDeFactura.pagada);
      expect(venta(con: version(total: 0)).estado, EstadoDeFactura.pagada,
          reason: 'no hay nada que cobrar');
    });

    test('la cuenta está abierta mientras haya saldo, y sin cuenta no hay estado', () {
      expect(venta(con: version(fiado: 4000)).estadoDeLaCuenta, EstadoDeCuenta.abierta);
      expect(venta().estadoDeLaCuenta, isNull);
      expect(venta().clienteDeLaCuenta, isNull);
    });
  });

  group('lo demás', () {
    test('una cotización convertida le gana a la vigente', () {
      final RegistroDeCotizacion convertida = cotizacion(convertida: true);
      expect(juntarCotizaciones(cotizacion(), convertida), convertida);
      expect(juntarCotizaciones(convertida, cotizacion()), convertida);
    });

    test('del cliente gana lo más reciente, y se sabe qué datos difieren', () {
      final RegistroDeCliente viejo = cliente(nombre: 'Ana M.', modificadoEn: t0 + 10);
      final RegistroDeCliente nuevo = cliente(whatsapp: '8888-8888', modificadoEn: t0 + 20);
      final RegistroDeCliente junto = juntarClientes(viejo, nuevo);
      expect(juntarClientes(nuevo, viejo), junto);
      expect(junto.nombre, 'Ana Mora');
      expect(junto.whatsapp, '8888-8888');
      expect(junto.versionesPrevias, <int>[t0 + 10]);
      expect(clientesEnConflicto(viejo, nuevo), isTrue);
      expect(clientesEnConflicto(nuevo, viejo), isTrue);
      expect(camposDistintos(viejo, nuevo),
          <CampoDeCliente>[CampoDeCliente.nombre, CampoDeCliente.whatsapp]);
    });

    test('un cliente corregido en uno solo no es un conflicto', () {
      final RegistroDeCliente corregido =
          cliente(nombre: 'Ana M.', modificadoEn: t0 + 10, previas: <int>[t0]);
      expect(juntarClientes(cliente(), corregido), corregido);
      expect(clientesEnConflicto(cliente(), corregido), isFalse);
    });

    test('un asiento repetido es el mismo, y los de sincronizar no viajan', () {
      expect(juntarAsientos(asiento(), asiento()), asiento());
      expect(RegistroDeAsiento.viaja('cliente.corregido'), isTrue);
      expect(RegistroDeAsiento.viaja('sincronizacion.equipos_conectados'), isFalse);
    });
  });
}
