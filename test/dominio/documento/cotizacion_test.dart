import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/documento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/documento/vencimiento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

final DateTime _emision = DateTime.utc(2026, 9, 3, 15, 30);

LineaProducto _producto(String nombre, int precio, {int orden = 1}) => LineaProducto(
      id: 'l-$orden',
      orden: orden,
      descripcion: nombre,
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

Cotizacion _cotizacion({
  List<LineaDocumento>? lineas,
  DateTime? vence,
}) =>
    Cotizacion(
      id: 'c-1',
      numero: const NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: 8000),
      fechaHora: _emision,
      clienteId: null,
      usuarioId: 'u-1',
      dispositivoId: 'd-1',
      lineas: lineas ?? <LineaDocumento>[_producto('Tenis', 30000)],
      descuentoTotal: const SinDescuento(),
      venceEl: Vencimiento.el(vence ?? DateTime.utc(2026, 9, 6, 15, 30), desde: _emision),
      estado: EstadoDeCotizacion.vigente,
    );

void main() {
  group('cómo se anuncia y cómo se guarda', () {
    test('el papel dice COTIZACIÓN, con tilde', () {
      expect(_cotizacion().etiqueta, 'COTIZACIÓN');
    });

    test('la columna guarda COTIZACION, sin tilde y estable', () {
      expect(_cotizacion().tipoPersistido, 'COTIZACION');
      expect(Cotizacion.claveDeTipo, 'COTIZACION');
    });

    test('la clave del tipo es una constante, no un literal repartido', () {
      expect(_cotizacion().tipoPersistido, Cotizacion.claveDeTipo);
    });

    test('se distingue de una factura en el número, no solo en la etiqueta', () {
      expect(_cotizacion().numero.presentado, 'C-8000');
    });
  });

  group('es completa por construcción', () {
    test('sin líneas no se puede construir', () {
      expect(
        () => _cotizacion(lineas: const <LineaDocumento>[]),
        throwsA(isA<DocumentoSinLineas>()),
      );
    });

    test('suma igual que cualquier documento', () {
      final Cotizacion cotizacion = _cotizacion(
        lineas: <LineaDocumento>[
          _producto('Tenis', 30000),
          _producto('Sudadera', 23000, orden: 2),
        ],
      );

      expect(cotizacion.subtotal, Colones.de(53000));
      expect(cotizacion.total, Colones.de(53000));
    });
  });

  group('el vencimiento viaja con el documento', () {
    test('sabe hasta cuándo vale', () {
      expect(_cotizacion().venceEl.cuando, DateTime.utc(2026, 9, 6, 15, 30));
    });

    test('a la hora exacta todavía vale, y un milisegundo después no', () {
      final Cotizacion cotizacion = _cotizacion();

      expect(cotizacion.estaVencidaA(DateTime.utc(2026, 9, 6, 15, 30)), isFalse);
      expect(cotizacion.estaVencidaA(DateTime.utc(2026, 9, 6, 15, 30, 0, 1)), isTrue);
    });

    test('la respuesta es exactamente la del valor, no una segunda comparación', () {
      final Cotizacion cotizacion = _cotizacion();
      final DateTime momento = DateTime.utc(2026, 9, 10);

      expect(cotizacion.estaVencidaA(momento), cotizacion.venceEl.vencidoA(momento));
    });
  });

  group('el estado', () {
    test('nace vigente y se guarda con su clave', () {
      expect(_cotizacion().estado, EstadoDeCotizacion.vigente);
      expect(EstadoDeCotizacion.vigente.clave, 'VIGENTE');
    });

    test('no existe un estado «vencida»: eso se deriva', () {
      expect(
        EstadoDeCotizacion.values.map((EstadoDeCotizacion e) => e.clave),
        isNot(contains('VENCIDA')),
      );
    });

    test('una clave desconocida falla con la clave adentro del mensaje', () {
      expect(
        () => EstadoDeCotizacion.desdeClave('ARCHIVADA'),
        throwsA(
          isA<ArgumentError>().having(
            (ArgumentError e) => e.toString(),
            'toString',
            contains('ARCHIVADA'),
          ),
        ),
      );
    });

    test('las claves que sí existen vuelven', () {
      expect(EstadoDeCotizacion.desdeClave('VIGENTE'), EstadoDeCotizacion.vigente);
      expect(EstadoDeCotizacion.desdeClave('CONVERTIDA'), EstadoDeCotizacion.convertida);
    });
  });

  group('convertirla en venta', () {
    (String Function(), List<String>) contador() {
      final List<String> emitidos = <String>[];
      return (
        () {
          final String id = 'nuevo-${emitidos.length + 1}';
          emitidos.add(id);
          return id;
        },
        emitidos,
      );
    }

    test('recién emitida no está convertida', () {
      expect(_cotizacion().fueConvertida, isFalse);
    });

    test('marcada, lo está — y es otra instancia, no la misma mutada', () {
      final Cotizacion original = _cotizacion();
      final Cotizacion marcada = original.marcadaComoConvertida();

      expect(marcada.fueConvertida, isTrue);
      expect(marcada.estado, EstadoDeCotizacion.convertida);
      expect(original.fueConvertida, isFalse, reason: 'la original no se toca');
    });

    test('marcarla no cambia nada más del documento', () {
      final Cotizacion marcada = _cotizacion().marcadaComoConvertida();

      expect(marcada.id, 'c-1');
      expect(marcada.numero.presentado, 'C-8000');
      expect(marcada.fechaHora, _emision);
      expect(marcada.venceEl.cuando, DateTime.utc(2026, 9, 6, 15, 30));
      expect(marcada.total, Colones.de(30000));
    });

    test('el borrador lleva las líneas, el cliente y el total', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion cotizacion = _cotizacion(
        lineas: <LineaDocumento>[
          _producto('Tenis', 30000),
          _producto('Sudadera', 23000, orden: 2),
        ],
      );

      final BorradorDeFactura borrador = cotizacion.convertirEnFactura(nuevoId: nuevoId);

      expect(borrador.lineas.length, 2);
      expect(borrador.lineas.first.descripcion, 'Tenis');
      expect(borrador.lineas.last.descripcion, 'Sudadera');
      expect(borrador.subtotal, Colones.de(53000));
      expect(borrador.clienteId, cotizacion.clienteId);
    });

    test('el descuento de cada línea sobrevive', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion cotizacion = _cotizacion(
        lineas: <LineaDocumento>[
          _producto('Tenis', 30000).conDescuento(DescuentoPorcentaje(20)),
        ],
      );

      final BorradorDeFactura borrador = cotizacion.convertirEnFactura(nuevoId: nuevoId);

      expect(borrador.lineas.single.descuento, DescuentoPorcentaje(20));
      expect(borrador.total, Colones.de(24000));
    });

    test('el descuento del total también sobrevive', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion cotizacion = _cotizacion();
      final Cotizacion conRebaja = Cotizacion(
        id: cotizacion.id,
        numero: cotizacion.numero,
        fechaHora: cotizacion.fechaHora,
        clienteId: cotizacion.clienteId,
        usuarioId: cotizacion.usuarioId,
        dispositivoId: cotizacion.dispositivoId,
        lineas: cotizacion.lineas,
        descuentoTotal: DescuentoPorcentaje(10),
        venceEl: cotizacion.venceEl,
        estado: cotizacion.estado,
      );

      final BorradorDeFactura borrador = conRebaja.convertirEnFactura(nuevoId: nuevoId);

      expect(borrador.descuentoTotal, DescuentoPorcentaje(10));
      expect(borrador.total, Colones.de(27000));
    });

    test('cada línea recibe un identificador nuevo, no el de la cotización', () {
      final (String Function() nuevoId, List<String> emitidos) = contador();
      final Cotizacion cotizacion = _cotizacion(
        lineas: <LineaDocumento>[
          _producto('Tenis', 30000),
          _producto('Sudadera', 23000, orden: 2),
        ],
      );
      final Set<String> idsViejos =
          cotizacion.lineas.map((LineaDocumento l) => l.id).toSet();

      final BorradorDeFactura borrador = cotizacion.convertirEnFactura(nuevoId: nuevoId);
      final Set<String> idsNuevos = borrador.lineas.map((LineaDocumento l) => l.id).toSet();

      expect(emitidos.length, 2, reason: 'uno por línea');
      expect(idsNuevos.intersection(idsViejos), isEmpty);
      expect(idsNuevos.length, 2, reason: 'y distintos entre sí');
    });

    test('un servicio también recibe identificador nuevo', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion cotizacion = _cotizacion(
        lineas: <LineaDocumento>[
          LineaServicio(
            id: 'ls-vieja',
            orden: 1,
            descripcion: 'Arreglo de ruedo',
            cantidad: 2,
            precioUnitario: Colones.de(4000),
            descuento: DescuentoPorcentaje(10),
          ),
        ],
      );

      final BorradorDeFactura borrador = cotizacion.convertirEnFactura(nuevoId: nuevoId);
      final LineaServicio copia = borrador.lineas.single as LineaServicio;

      expect(copia.id, isNot('ls-vieja'));
      expect(copia.descripcion, 'Arreglo de ruedo');
      expect(copia.cantidad, 2);
      expect(copia.descuento, DescuentoPorcentaje(10));
      expect(borrador.total, Colones.de(7200));
    });

    test('el envío también viaja, y sigue siendo único', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion cotizacion = _cotizacion(
        lineas: <LineaDocumento>[
          _producto('Tenis', 30000),
          LineaEnvio(id: 'l-2', orden: 2, monto: Colones.de(2500), descuento: const SinDescuento()),
        ],
      );

      final BorradorDeFactura borrador = cotizacion.convertirEnFactura(nuevoId: nuevoId);

      expect(borrador.lineas.whereType<LineaEnvio>(), hasLength(1));
      expect(borrador.lineas.whereType<LineaEnvio>().single.monto, Colones.de(2500));
      expect(borrador.subtotal, Colones.de(32500));
    });

    test('una cotización ya convertida no se vuelve a convertir', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion convertida = _cotizacion().marcadaComoConvertida();

      expect(
        () => convertida.convertirEnFactura(nuevoId: nuevoId),
        throwsA(isA<CotizacionYaConvertida>()),
      );
    });

    test('y rechazarla no consume identificadores', () {
      final (String Function() nuevoId, List<String> emitidos) = contador();
      final Cotizacion convertida = _cotizacion().marcadaComoConvertida();

      expect(
        () => convertida.convertirEnFactura(nuevoId: nuevoId),
        throwsA(isA<CotizacionYaConvertida>()),
      );
      expect(emitidos, isEmpty);
    });

    test('una vencida sí se puede convertir: la advertencia es de la R3, no de acá', () {
      final (String Function() nuevoId, _) = contador();
      final Cotizacion vencida = _cotizacion(vence: DateTime.utc(2026, 9, 4));

      expect(vencida.estaVencidaA(DateTime.utc(2026, 9, 5)), isTrue);
      expect(vencida.convertirEnFactura(nuevoId: nuevoId).lineas, hasLength(1));
    });
  });
}
