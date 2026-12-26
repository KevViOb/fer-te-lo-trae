import 'dart:convert';

import '../descuento/descuento.dart';
import '../documento/estado_de_cotizacion.dart';
import '../linea/linea_documento.dart';
import '../linea/suma_de_lineas.dart';
import '../valor/colones.dart';
import 'contenido_en_mapa.dart';
import 'lector_de_mapa.dart';
import 'registro.dart';

/// Una cotización.
class RegistroDeCotizacion extends Registro {
  RegistroDeCotizacion({
    required this.id,
    required this.numero,
    required this.fechaHora,
    required this.clienteId,
    required this.usuarioId,
    required this.dispositivoId,
    required List<LineaDocumento> lineas,
    required this.descuentoTotal,
    required this.venceEl,
    required this.convertida,
  }) : lineas = List<LineaDocumento>.unmodifiable(lineas);

  factory RegistroDeCotizacion.desdeMapa(LectorDeMapa mapa) {
    final List<LectorDeMapa> lineas = mapa.mapas('lineas');
    return RegistroDeCotizacion(
      id: mapa.identificador('id'),
      numero: mapa.entero('numero'),
      fechaHora: mapa.marca('fechaHora'),
      clienteId: mapa.identificadorONulo('clienteId'),
      usuarioId: mapa.identificador('usuarioId'),
      dispositivoId: mapa.identificador('dispositivoId'),
      lineas: <LineaDocumento>[
        for (int i = 0; i < lineas.length; i++) lineaDesdeMapa(lineas[i], orden: i + 1),
      ],
      descuentoTotal: descuentoDesdeMapa(mapa.mapa('descuentoTotal')),
      venceEl: mapa.marca('venceEl'),
      convertida: mapa.siONo('convertida'),
    );
  }

  @override
  final String id;

  /// Sin la serie.
  final int numero;

  final int fechaHora;
  final String? clienteId;
  final String usuarioId;
  final String dispositivoId;
  final List<LineaDocumento> lineas;
  final Descuento descuentoTotal;
  final int venceEl;
  final bool convertida;

  @override
  TipoDeRegistro get tipo => TipoDeRegistro.cotizacion;

  EstadoDeCotizacion get estado =>
      convertida ? EstadoDeCotizacion.convertida : EstadoDeCotizacion.vigente;

  Colones get subtotal => lineas.subtotal;
  Colones get total => subtotal - descuentoTotal.montoSobre(subtotal);

  Map<String, Object?> _contenido() => <String, Object?>{
        'tipo': tipo.clave,
        'id': id,
        'numero': numero,
        'fechaHora': fechaHora,
        'clienteId': clienteId,
        'usuarioId': usuarioId,
        'dispositivoId': dispositivoId,
        'lineas': <Object?>[for (final LineaDocumento linea in lineas) lineaAMapa(linea)],
        'descuentoTotal': descuentoAMapa(descuentoTotal),
        'total': total.monto,
        'venceEl': venceEl,
      };

  /// Lo que nunca cambia.
  late final String contenido = jsonEncode(_contenido());

  @override
  Map<String, Object?> aMapa() =>
      <String, Object?>{..._contenido(), 'convertida': convertida};
}
