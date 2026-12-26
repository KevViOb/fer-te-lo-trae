/// Cómo se dice en la pantalla lo que cambió en una factura.
library;

import '../../nucleo/aplicacion/casos/consultar_bitacora.dart';
import '../../nucleo/dominio/auditoria/diferencias.dart';
import '../../nucleo/dominio/auditoria/lector_de_valores.dart';
import '../../nucleo/dominio/descuento/descuento.dart';
import '../../nucleo/dominio/linea/linea_envio.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/dominio/valor/texto_visible.dart';

typedef CambioMostrado = ({String titulo, String? antes, String? despues});

/// Cuántos caracteres que se dibujan vacíos se dejan seguidos.
const int _vaciosSeguidos = 8;

final RegExp _espacio = RegExp(r'\s');

/// [texto] en un solo renglón, sin lo que no se ve y cortado a [tope] caracteres.
String textoCorto(String texto, int tope) {
  final List<int> salen = <int>[];
  bool hayEspacio = false;
  int vacios = 0;
  for (final int runa in texto.runes) {
    final String caracter = String.fromCharCode(runa);
    if (seQuita(caracter)) {
      continue;
    }
    if (_espacio.hasMatch(caracter)) {
      hayEspacio = salen.isNotEmpty;
      continue;
    }
    if (noMuestraNada(caracter)) {
      vacios++;
      if (salen.isEmpty || vacios > _vaciosSeguidos) {
        continue;
      }
    } else {
      vacios = 0;
    }
    if (hayEspacio) {
      salen.add(0x20);
      hayEspacio = false;
    }
    salen.add(runa);
    if (salen.length > tope) {
      return '${String.fromCharCodes(salen.take(tope))}…';
    }
  }
  return String.fromCharCodes(salen);
}

/// Sin caso por omisión.
CambioMostrado describirCambio(Diferencia cambio, NombresDelRegistro nombres) {
  final CambioMostrado dicho = _dicho(cambio, nombres);

  return dicho.antes != null && dicho.antes == dicho.despues
      ? _distinto(dicho)
      : dicho;
}

/// Cada cambio de [cambios].
List<CambioMostrado> describirCambios(
  List<Diferencia> cambios,
  NombresDelRegistro nombres, {
  required bool dosVersiones,
}) {
  final Set<String?> quitados = <String?>{
    for (final LineaQuitada cambio in cambios.whereType<LineaQuitada>())
      describirCambio(cambio, nombres).antes,
  };
  return <CambioMostrado>[
    for (final Diferencia cambio in cambios)
      () {
        final CambioMostrado dicho = describirCambio(cambio, nombres);
        final CambioMostrado distinto =
            cambio is LineaAgregada && quitados.contains(dicho.despues) ? _distinto(dicho) : dicho;
        final String? titulo = !dosVersiones
            ? null
            : switch (cambio) {
                LineaAgregada() => 'Artículo que está solo en la que quedó',
                LineaQuitada() => 'Artículo que está solo en la que se descartó',
                LineaCambiada() => 'Artículo distinto',
                CambioElOrdenDeLasLineas() => 'Los artículos están en otro orden',
                CambioElCliente() ||
                CambioElDescuento() ||
                CambioElTotal() ||
                CambioLaDeuda() ||
                CambiaronLosPagos() =>
                  null,
              };
        return titulo == null
            ? distinto
            : (titulo: titulo, antes: distinto.antes, despues: distinto.despues);
      }(),
  ];
}

CambioMostrado _distinto(CambioMostrado dicho) => (
      titulo: dicho.titulo,
      antes: dicho.antes,
      despues: '${dicho.despues} (hay una diferencia que aquí no se alcanza a ver)',
    );

CambioMostrado _dicho(Diferencia cambio, NombresDelRegistro nombres) {
  String cliente(String? codigo) =>
      codigo == null ? 'Sin cliente' : textoCorto(nombres.cliente(codigo), 200);
  return switch (cambio) {
    CambioElCliente(:final String? antes, :final String? despues) => (
        titulo: 'Cliente',
        antes: cliente(antes),
        despues: cliente(despues),
      ),
    LineaAgregada(:final LineaAsentada linea) => (
        titulo: 'Se agregó un artículo',
        antes: null,
        despues: _linea(linea, conTipo: true),
      ),
    LineaQuitada(:final LineaAsentada linea) => (
        titulo: 'Se quitó un artículo',
        antes: _linea(linea, conTipo: true),
        despues: null,
      ),
    LineaCambiada(:final LineaAsentada antes, :final LineaAsentada despues) => (
        titulo: 'Cambió un artículo',
        antes: _linea(antes, conTipo: antes.tipo != despues.tipo),
        despues: _linea(despues, conTipo: antes.tipo != despues.tipo),
      ),
    CambioElOrdenDeLasLineas() => (
        titulo: 'Cambió el orden de los artículos',
        antes: null,
        despues: null,
      ),
    CambioElDescuento(:final DescuentoAsentado? antes, :final DescuentoAsentado? despues) => (
        titulo: 'Descuento sobre el total',
        antes: _descuentoDelTotal(antes),
        despues: _descuentoDelTotal(despues),
      ),
    CambioElTotal() => (
        titulo: 'Total',
        antes: cambio.antes.presentado,
        despues: cambio.despues.presentado,
      ),
    CambioLaDeuda() => (
        titulo: 'Quedaba debiendo',
        antes: cambio.antes.presentado,
        despues: cambio.despues.presentado,
      ),
    CambiaronLosPagos(:final List<PagoAsentado> antes, :final List<PagoAsentado> despues) => (
        titulo: 'Pagos',
        antes: _pagos(antes),
        despues: _pagos(despues),
      ),
  };
}

String _tipo(String clave) => switch (clave) {
      'PRODUCTO' => 'Producto',
      'SERVICIO' => 'Servicio',
      LineaEnvio.claveDeTipo => 'Envío',
      _ => textoCorto(clave, 40),
    };

String _linea(LineaAsentada linea, {required bool conTipo}) {
  final DescuentoAsentado? descuento = linea.descuento;
  return <String>[
    '${conTipo ? '${_tipo(linea.tipo)}: ' : ''}'
        '${linea.cantidad} × ${textoCorto(linea.descripcion, 200)}',
    if (linea.talla case final String talla) 'talla ${textoCorto(talla, 40)}',
    if (linea.color case final String color) 'color ${textoCorto(color, 200)}',
    if (linea.marca case final String marca) 'marca ${textoCorto(marca, 200)}',
    if (linea.detalle case final String detalle) 'detalle ${textoCorto(detalle, 200)}',
    'a ${linea.precio.presentado} cada uno',
    if (descuento != null && descuento.descuento is! SinDescuento)
      switch (descuento.descuento) {
        DescuentoPorcentaje(:final int puntos) =>
          '$puntos % de descuento (${descuento.monto.presentado})',
        DescuentoMonto(:final Colones valor) => _enColones(valor, descuento.monto),
        SinDescuento() => '',
      },
    'subtotal ${linea.subtotal.presentado}',
  ].join(', ');
}

/// Un descuento en colones puede pedir más de lo que había para rebajar.
String _enColones(Colones pedido, Colones rebajado) =>
    'descuento de ${pedido.presentado}'
    '${pedido == rebajado ? '' : ' (se rebajó ${rebajado.presentado})'}';

String _descuentoDelTotal(DescuentoAsentado? asentado) => switch (asentado?.descuento) {
      null || SinDescuento() => 'Sin descuento',
      DescuentoMonto(:final Colones valor) =>
        'D${_enColones(valor, asentado!.monto).substring(1)}',
      DescuentoPorcentaje(:final int puntos) => '$puntos % (${asentado!.monto.presentado})',
    };

String _pagos(List<PagoAsentado> pagos) => pagos.isEmpty
    ? 'Sin pagos'
    : <String>[
        for (final PagoAsentado pago in pagos)
          <String>[
            '${pago.forma.etiqueta} ${pago.monto.presentado}',
            if (pago.entregado case final entregado?) 'entregó ${entregado.presentado}',
            if (pago.referencia case final String referencia)
              'referencia ${textoCorto(referencia, 80)}',
          ].join(', '),
      ].join('\n');
