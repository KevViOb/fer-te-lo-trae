import 'dart:convert';

import '../caja/dia_contable.dart';
import '../pago/forma_de_pago.dart';
import '../pago/pago.dart';
import '../pago/pago_efectivo.dart';
import '../pago/pago_electronico.dart';
import '../valor/colones.dart';
import 'lector_de_mapa.dart';

/// Lo que entró por una forma de pago.
class CobroRegistrado {
  const CobroRegistrado({
    required this.id,
    required this.forma,
    required this.monto,
    required this.efectivoEntregado,
    required this.referencia,
    required this.fechaHora,
  });

  factory CobroRegistrado.desdeMapa(LectorDeMapa mapa) => CobroRegistrado(
        id: mapa.identificador('id'),
        forma: FormaDePago.desdeClave(mapa.texto('forma')),
        monto: Colones.de(mapa.entero('monto')),
        efectivoEntregado: _colones(mapa.enteroONulo('efectivoEntregado')),
        referencia: mapa.textoONulo('referencia'),
        fechaHora: mapa.marca('fechaHora'),
      );

  final String id;
  final FormaDePago forma;
  final Colones monto;

  /// Solo el efectivo lo tiene.
  final Colones? efectivoEntregado;

  /// Solo un pago electrónico la tiene, y puede no haberla escrito nadie.
  final String? referencia;

  final int fechaHora;

  Map<String, Object?> aMapa() => <String, Object?>{
        'id': id,
        'forma': forma.clave,
        'monto': monto.monto,
        'efectivoEntregado': efectivoEntregado?.monto,
        'referencia': referencia,
        'fechaHora': fechaHora,
      };

  /// El pago del dominio.
  Pago aPago(DateTime cuando) => switch (forma) {
        FormaDePago.efectivo => PagoEfectivo(
            id: id,
            monto: monto,
            fechaHora: cuando,
            efectivoEntregado: efectivoEntregado ??
                (throw const PagoInvalido('Un pago en efectivo dice cuánto se entregó')),
          ),
        FormaDePago.sinpe => _electronico(CanalElectronico.sinpe, cuando),
        FormaDePago.transferencia => _electronico(CanalElectronico.transferencia, cuando),
      };

  PagoElectronico _electronico(CanalElectronico canal, DateTime cuando) => PagoElectronico(
        id: id,
        monto: monto,
        fechaHora: cuando,
        canal: canal,
        referencia: referencia,
      );

  static Colones? _colones(int? monto) => monto == null ? null : Colones.de(monto);
}

/// Un abono, con quién lo pagó.
class RegistroDeAbono {
  RegistroDeAbono({
    required this.cobro,
    required this.clienteId,
    required this.diaContable,
    required this.usuarioId,
  });

  factory RegistroDeAbono.desdeMapa(LectorDeMapa mapa) => RegistroDeAbono(
        cobro: CobroRegistrado.desdeMapa(mapa),
        clienteId: mapa.identificador('clienteId'),
        diaContable: DiaContable.deTexto(mapa.texto('diaContable')),
        usuarioId: mapa.identificadorONulo('usuarioId'),
      );

  final CobroRegistrado cobro;
  final String clienteId;
  final DiaContable diaContable;

  final String? usuarioId;

  String get id => cobro.id;
  Colones get monto => cobro.monto;

  Map<String, Object?> aMapa() => <String, Object?>{
        ...cobro.aMapa(),
        'clienteId': clienteId,
        'diaContable': diaContable.texto,
        'usuarioId': usuarioId,
      };

  late final String escritura = jsonEncode(aMapa());
}
