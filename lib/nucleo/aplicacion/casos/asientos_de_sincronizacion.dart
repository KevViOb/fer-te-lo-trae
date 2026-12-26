/// Lo que queda en la bitácora de este equipo por haber sincronizado.
library;

import '../../dominio/auditoria/asiento_bitacora.dart';
import '../../dominio/auditoria/correccion.dart';
import '../../dominio/cliente/codigo_cliente.dart';
import '../../dominio/numeracion/numero_de_documento.dart';
import '../../dominio/numeracion/serie_de_numeracion.dart';
import '../../dominio/pago/pago.dart';
import '../../dominio/sincronizacion/avisos_de_fusion.dart';
import '../../dominio/sincronizacion/equipo_presentado.dart';
import '../../dominio/sincronizacion/juntar.dart';
import '../../dominio/sincronizacion/plan_de_fusion.dart';
import '../../dominio/sincronizacion/registro_de_cliente.dart';
import '../../dominio/sincronizacion/registro_de_cobro.dart';
import '../../dominio/sincronizacion/registro_de_cotizacion.dart';
import '../../dominio/sincronizacion/registro_de_venta.dart';
import '../../dominio/sincronizacion/validar_recibido.dart';
import '../../dominio/valor/colones.dart';
import '../puertos/salida/generador_identificadores.dart';
import 'resultados_de_sincronizacion.dart';

/// Lo que de verdad cambia en este equipo con [plan].
CuentaDeRegistros cuentaDe(PlanDeFusion plan) => CuentaDeRegistros(
      clientes: plan.clientes
          .where((Cambio<RegistroDeCliente> c) => c.antes?.datos != c.despues.datos)
          .length,

      cotizaciones: plan.cotizaciones.length,
      ventas: plan.ventas
          .where((Cambio<RegistroDeVenta> c) =>
              c.antes?.version.contenido != c.despues.version.contenido)
          .length,
      abonos: plan.ventas.fold(
          0,
          (int suma, Cambio<RegistroDeVenta> c) =>
              suma + c.despues.abonos.length - (c.antes?.abonos.length ?? 0)),
      anulaciones: plan.ventas
          .where((Cambio<RegistroDeVenta> c) =>
              c.despues.version.estaAnulada && !(c.antes?.version.estaAnulada ?? false))
          .length,
      bitacora: plan.asientos.length,
    );

/// Uno con quién y cuánto, uno por conflicto, uno por cada venta o cliente que ya estaba acá y
/// llegó cambiado, y uno por cada aviso de plata o de cotización repetida.
List<AsientoBitacora> asientosDeSincronizacion({
  required PlanDeFusion plan,
  required CuentaDeRegistros recibido,
  required EquipoPresentado otro,
  required String idUsuario,
  required DateTime momento,
  required GeneradorIdentificadores identificadores,
  required FechaDeMarca fechaDe,
}) {
  AsientoBitacora asiento(String tipo, String detalle, {String? antes, String? despues}) =>
      AsientoBitacora(
        id: identificadores.nuevo(),
        momento: momento,
        tipo: tipo,
        detalle: detalle,
        idAutor: idUsuario,
        valorAnterior: antes,
        valorNuevo: despues,
      );

  String? codigoDe(String? idCliente) {
    final int? codigo = plan.quedaria.clientes[idCliente]?.codigo;
    return codigo == null ? null : CodigoCliente(codigo).presentado;
  }

  String valores(RegistroDeVenta venta) {
    final VersionDeVenta version = venta.version;
    return valoresDeFactura(
      lineas: version.lineas,
      descuentoTotal: version.descuentoTotal,
      total: version.total,
      pagos: <Pago>[
        for (final CobroRegistrado cobro in version.pagos) cobro.aPago(fechaDe(cobro.fechaHora)),
      ],
      deuda: version.fiado,
      codigoDeCliente: codigoDe(version.clienteId),
    );
  }

  final Set<String> enConflicto = <String>{
    for (final Conflicto conflicto in plan.conflictos)
      switch (conflicto) {
        ConflictoDeVenta() => conflicto.gana.id,
        ConflictoDeCliente() => conflicto.id,
      },
  };

  AsientoBitacora? deLaVenta(RegistroDeVenta antes, RegistroDeVenta despues) {
    final String decia = valores(antes);
    final String dice = valores(despues);

    if (decia == dice && antes.version.anulacion?.escritura == despues.version.anulacion?.escritura) {
      return null;
    }
    return asiento(
      AsientoDeSincronizacion.ventaCambiada,
      '${_numeroDe(despues)}: llegó cambiada de ${otro.equipo}'
      '${switch ((antes.version.estaAnulada, despues.version.estaAnulada)) {
        (false, true) => '. Quedó anulada',
        (true, true) => '. Ya estaba anulada',
        _ => '',
      }}',
      antes: decia,
      despues: dice,
    );
  }

  AsientoBitacora? delCliente(RegistroDeCliente antes, RegistroDeCliente despues) {
    final List<CampoDeCliente> campos = camposDistintos(antes, despues);
    return campos.isEmpty
        ? null
        : asiento(
            AsientoDeSincronizacion.clienteCambiado,
            'Cliente ${CodigoCliente(despues.codigo).presentado}: llegó corregido de ${otro.equipo}. '
            'Cambió: ${_nombresDe(campos)}',
          );
  }

  AsientoBitacora? delAviso(AvisoDeFusion aviso) {
    switch (aviso) {
      case ClienteTalVezRepetido():
        return null;
      case CotizacionVendidaDeMas(
          :final RegistroDeCotizacion cotizacion,
          :final List<RegistroDeVenta> ventas
        ):
        final String numero =
            NumeroDeDocumento(serie: SerieDeNumeracion.cotizaciones, valor: cotizacion.numero)
                .presentado;
        final String facturas = <String>[
          for (final RegistroDeVenta venta in ventas)
            '${_numeroDe(venta)} ${venta.version.total.presentado}',
        ].join(', ');
        return asiento(AsientoDeSincronizacion.cotizacionRepetida,
            '$numero: quedó en ${ventas.length} facturas: $facturas');
      case AvisoDeVenta(:final RegistroDeVenta venta):

        if (venta.abonos.isEmpty) {
          return null;
        }
        final String que = switch (aviso) {
          VentaQuedoAnulada() =>
            'quedó anulada, pendiente de devolución ${venta.abonado.presentado}',
          SeCobroDeMas(:final Colones monto) => 'se cobró de más ${monto.presentado}',
          AbonoDeOtroCliente() => venta.abonaronVariosAjenos
              ? 'tiene abonos de otras personas'
              : 'tiene abonos de otra persona',
        };
        final String abonado = <String>[
          for (final MapEntry<String, Colones> uno in venta.abonadoPorCliente.entries)
            '${codigoDe(uno.key)} ${uno.value.presentado}',
        ].join(', ');
        return asiento(
          AsientoDeSincronizacion.dineroPorResolver,
          '${_numeroDe(venta)}: $que. A nombre de: '
          '${codigoDe(venta.version.clienteId) ?? 'sin cliente'}. Abonado: $abonado',
        );
    }
  }

  return <AsientoBitacora>[
    asiento(
      AsientoDeSincronizacion.datosPasados,
      'Sincronizado con ${otro.equipo}, donde estaba ${otro.persona}. '
      '${_loRecibido(recibido)}${_losConflictos(plan.conflictos.length)}',
    ),
    for (final Conflicto conflicto in plan.conflictos)
      switch (conflicto) {
        ConflictoDeVenta(:final RegistroDeVenta gana, :final RegistroDeVenta pierde) => asiento(
            AsientoDeSincronizacion.conflictoDeVenta,
            '${_numeroDe(gana)}: se había cambiado en los dos equipos. Quedó '
            '${gana.version.estaAnulada ? 'anulada' : 'la versión más reciente'}',
            antes: valores(pierde),
            despues: valores(gana),
          ),
        ConflictoDeCliente(:final int codigo, :final List<CampoDeCliente> campos) => asiento(
            AsientoDeSincronizacion.conflictoDeCliente,
            'Cliente ${CodigoCliente(codigo).presentado}: se había corregido en los dos equipos. '
            'Cambiaban: ${_nombresDe(campos)}',
          ),
      },
    for (final Cambio<RegistroDeVenta>(:RegistroDeVenta? antes, :RegistroDeVenta despues)
        in plan.ventas)
      if (antes != null && !enConflicto.contains(despues.id)) ?deLaVenta(antes, despues),
    for (final Cambio<RegistroDeCliente>(:RegistroDeCliente? antes, :RegistroDeCliente despues)
        in plan.clientes)
      if (antes != null && !enConflicto.contains(despues.id)) ?delCliente(antes, despues),
    for (final AvisoDeFusion aviso in plan.avisos) ?delAviso(aviso),
  ];
}

/// Lo que llegó, en palabras de todos los días y sin lo que quedó en cero.
String _loRecibido(CuentaDeRegistros recibido) {
  final List<String> cosas = <String>[
    for (final (int cuantos, String una, String varias) in <(int, String, String)>[
      (recibido.clientes, 'cliente nuevo o corregido', 'clientes nuevos o corregidos'),
      (recibido.cotizaciones, 'cotización nueva o vendida', 'cotizaciones nuevas o vendidas'),
      (recibido.ventas, 'venta nueva o corregida', 'ventas nuevas o corregidas'),
      (recibido.abonos, 'abono', 'abonos'),
      (recibido.anulaciones, 'anulación', 'anulaciones'),
      (recibido.bitacora, 'anotación del registro', 'anotaciones del registro'),
    ])
      if (cuantos > 0) '$cuantos ${cuantos == 1 ? una : varias}',
  ];
  return cosas.isEmpty ? 'No se recibió nada nuevo.' : 'Se recibió: ${cosas.join(', ')}.';
}

String _losConflictos(int cuantos) => switch (cuantos) {
      0 => '',
      1 => ' Una cosa se había cambiado en los dos equipos.',
      _ => ' $cuantos cosas se habían cambiado en los dos equipos.',
    };

String _numeroDe(RegistroDeVenta venta) =>
    NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: venta.numero).presentado;

String _nombresDe(List<CampoDeCliente> campos) => campos.map(_nombreDelCampo).join(', ');

String _nombreDelCampo(CampoDeCliente campo) => switch (campo) {
      CampoDeCliente.nombre => 'nombre',
      CampoDeCliente.whatsapp => 'WhatsApp',
      CampoDeCliente.correo => 'correo',
    };
