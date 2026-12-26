/// Lo que se dice de una sincronización.
library;

import '../../nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import '../../nucleo/dominio/caja/dia_contable.dart';
import '../../nucleo/dominio/cliente/codigo_cliente.dart';
import '../../nucleo/dominio/numeracion/numero_de_documento.dart';
import '../../nucleo/dominio/numeracion/serie_de_numeracion.dart';
import '../../nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import '../../nucleo/dominio/sincronizacion/registro.dart';
import '../../nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import '../../nucleo/dominio/sincronizacion/registro_de_venta.dart';
import '../../nucleo/dominio/valor/colones.dart';
import '../../nucleo/dominio/valor/en_lista.dart';
import 'control_de_periodo.dart';

String textoDelPaso(PasoDeSincronizacion paso) => switch (paso) {
      PasoDeSincronizacion.hora => 'Comprobando la hora de los dos equipos…',
      PasoDeSincronizacion.aprobando => 'Falta aprobar el otro equipo…',
      PasoDeSincronizacion.esperandoAprobacion =>
        'Falta que el propietario apruebe este equipo en el otro, con su contraseña.',
      PasoDeSincronizacion.comparando => 'Comparando lo que tiene cada uno…',
      PasoDeSincronizacion.enviando => 'Enviando…',
      PasoDeSincronizacion.recibiendo => 'Recibiendo…',
      PasoDeSincronizacion.comprobando => 'Comprobando que los dos vayan a quedar iguales…',
      PasoDeSincronizacion.guardando => 'Guardando…',
      PasoDeSincronizacion.confirmando => 'Confirmando con el otro equipo…',
      PasoDeSincronizacion.copiando => 'Guardando una copia en esta computadora…',
    };

/// «3 ventas, 1 abono», sin los ceros.
String cuentaEnPalabras(CuentaDeRegistros cuenta) => <String>[
      for (final (int cuantos, String uno, String varios) in <(int, String, String)>[
        (cuenta.ventas, 'venta', 'ventas'),
        (cuenta.abonos, 'abono', 'abonos'),
        (cuenta.anulaciones, 'anulación', 'anulaciones'),
        (cuenta.cotizaciones, 'cotización', 'cotizaciones'),
        (cuenta.clientes, 'cliente', 'clientes'),
      ])
        if (cuantos > 0) '$cuantos ${cuantos == 1 ? uno : varios}',
    ].join(', ');

bool yaEstabanIguales(SincronizacionCompleta fin) =>
    cuentaEnPalabras(fin.recibido).isEmpty &&
    cuentaEnPalabras(fin.enviado).isEmpty &&
    fin.conflictos.isEmpty &&
    fin.avisos.isEmpty &&
    fin.diasQueCambian.isEmpty;

String textoDeAviso(AvisoDeFusion aviso, Map<String, ClienteNombrado> clientes) {
  String quien(String? id) {
    final ClienteNombrado? cliente = clientes[id];
    return cliente == null ? 'un cliente' : _nombrado(cliente.nombre, cliente.codigo);
  }

  /// «Ana Mora (0001) ₡5 000 y Beto Solís (5000) ₡1 000».
  String cuantoPusoCadaUno(RegistroDeVenta venta) => enLista(<String>[
        for (final MapEntry<String, Colones> uno in venta.abonadoPorCliente.entries)
          '${quien(uno.key)} ${uno.value.presentado}',
      ]);

  /// De quién es la factura y quién la abonó.
  String deQuienEs(RegistroDeVenta venta, {required String quedo}) =>
      venta.version.clienteId == null
          ? '$quedo sin cliente, y tiene abonos de varias personas.'
          : '$quedo a nombre de ${quien(venta.version.clienteId)}, pero tiene abonos de '
              '${venta.abonaronVariosAjenos ? 'otras personas' : 'otra persona'}.';

  String abonaron(RegistroDeVenta venta) =>
      '${venta.abonadoPorCliente.length == 1 ? 'Abonó' : 'Abonaron'}: ${cuantoPusoCadaUno(venta)}.';

  const String preguntar = 'Pregunte a quién le corresponde ese dinero.';

  switch (aviso) {
    case VentaQuedoAnulada(:final RegistroDeVenta venta, :final Colones? porDevolver):
      final String que = 'La factura ${_factura(venta.numero)} quedó anulada: en un equipo se '
          'anuló y en el otro la habían corregido o abonado.';
      if (porDevolver == null || porDevolver == Colones.cero) {
        return '$que Si el cambio todavía hace falta, haga una factura nueva.';
      }
      if (venta.abonaronOtros) {
        return '$que ${deQuienEs(venta, quedo: 'Había quedado')} Pendiente de devolución: '
            '${cuantoPusoCadaUno(venta)}. Devuelva a cada quien lo suyo o acuérdelo con la persona.';
      }
      return '$que Pendiente de devolución a ${quien(venta.clienteDeLaCuenta)}: '
          '${porDevolver.presentado}. Devuelva ese dinero o acuérdelo con la persona.';
    case SeCobroDeMas(
        :final RegistroDeVenta venta,
        :final Colones monto,
        :final bool porCorreccion
      ):
      final String deMas =
          'En la factura ${_factura(venta.numero)} se cobró de más: ${monto.presentado}';
      final String porQue = porCorreccion
          ? 'porque la factura se corrigió y lo que se debía quedó por debajo de lo que ya se había '
              'abonado'
          : 'porque entre los dos equipos se anotaron más abonos de lo que se debía';
      return venta.abonaronOtros
          ? '$deMas, $porQue. ${deQuienEs(venta, quedo: 'La factura quedó')} ${abonaron(venta)} '
              '$preguntar'
          : '$deMas a ${quien(venta.clienteDeLaCuenta)}, $porQue. Devuelva ese dinero o acuérdelo '
              'con la persona.';
    case AbonoDeOtroCliente(:final RegistroDeVenta venta):
      final String deMas = venta.cobradoDeMas == Colones.cero
          ? ''
          : 'En total se cobró de más: ${venta.cobradoDeMas.presentado}. ';
      return '${deQuienEs(venta, quedo: 'La factura ${_factura(venta.numero)} quedó')} '
          '${abonaron(venta)} $deMas$preguntar';
    case CotizacionVendidaDeMas(:final cotizacion, :final List<RegistroDeVenta> ventas):
      final String numero = NumeroDeDocumento(
              serie: SerieDeNumeracion.cotizaciones, valor: cotizacion.numero)
          .presentado;
      final List<String> facturas = <String>[
        for (final RegistroDeVenta venta in ventas) _factura(venta.numero),
      ];
      return 'La cotización $numero se vendió ${ventas.length} veces: facturas '
          '${enLista(facturas)}. Quedaron todas. Si era un solo pedido, el propietario puede '
          'anular la que sobra.';
    case ClienteTalVezRepetido(:final RegistroDeCliente uno, :final RegistroDeCliente otro):
      String de(RegistroDeCliente c) => _nombrado(c.nombre, CodigoCliente(c.codigo).presentado);
      return '${de(uno)} y ${de(otro)} pueden ser la misma persona. Quedaron como dos clientes. '
          'Si lo son, use uno solo de aquí en adelante y revise lo que debe cada uno.';
  }
}

String textoDeConflicto(Conflicto conflicto, Map<String, ClienteNombrado> clientes) {
  switch (conflicto) {
    case ConflictoDeVenta(:final RegistroDeVenta gana):

      final String quedo =
          gana.version.estaAnulada ? 'Quedó anulada.' : 'Quedó el cambio más reciente.';
      return 'Factura ${_factura(gana.numero)}: se cambió en los dos equipos. $quedo';
    case ConflictoDeCliente(
        :final String id,
        :final int codigo,
        :final List<CampoDeCliente> campos
      ):
      final ClienteNombrado? cliente = clientes[id];
      final String quien = cliente == null
          ? CodigoCliente(codigo).presentado
          : _nombrado(cliente.nombre, cliente.codigo);
      final List<String> datos = <String>[
        for (final CampoDeCliente campo in campos)
          switch (campo) {
            CampoDeCliente.nombre => 'el nombre',
            CampoDeCliente.whatsapp => 'el WhatsApp',
            CampoDeCliente.correo => 'el correo',
          },
      ];
      final String eran = datos.length == 1 ? 'era distinto' : 'eran distintos';
      return 'Cliente $quien: ${enLista(datos)} $eran en cada equipo. Quedó lo más reciente.';
  }
}

String tituloDeConflictos(int cuantos) => switch (cuantos) {
      0 => 'Sin conflictos.',
      1 => '1 conflicto, ya resuelto. Revise que haya quedado bien:',
      _ => '$cuantos conflictos, ya resueltos. Revise que hayan quedado bien:',
    };

/// Los días como se ven en el cierre, sin montos.
String textoDeDias(List<DiaContable> dias) {
  if (dias.isEmpty) {
    return '';
  }
  final String cuales = dias.map(diaEnPantalla).join(', ');
  return dias.length == 1
      ? 'Cambió el cierre de este día: $cuales.'
      : 'Cambió el cierre de estos días: $cuales.';
}

const String _sinCambios = 'En este equipo no cambió nada.';
const String _otraVezOConsulte = 'Sincronice otra vez. Si vuelve a pasar, consulte.';
const String _paraCompletarlo =
    'Sincronice otra vez para completarlo. No se pierde ni se repite nada.';

/// Cómo terminó, en párrafos.
List<String> textoDelFinal(ResultadoDeSincronizacion fin, {required String otroEquipo}) =>
    <String>[
      ..._loQuePaso(fin, otroEquipo),
      if (fin is SincronizacionGuardada) ...?_deLaCopia(fin.copia),
    ];

/// En los teléfonos no hay copia y no se dice nada.
List<String>? _deLaCopia(CopiaDeSincronizacion copia) => switch (copia) {
      CopiaDeSincronizacion.noCorresponde => null,
      CopiaDeSincronizacion.guardada => <String>['Quedó una copia de todo en esta computadora.'],
      CopiaDeSincronizacion.fallida => <String>[
          'No se pudo guardar la copia en esta computadora. Lo sincronizado vale igual.',
        ],
    };

List<String> _loQuePaso(ResultadoDeSincronizacion fin, String otroEquipo) =>
    switch (fin) {
      SincronizacionCompleta() => <String>['Listo: los dos equipos guardaron.'],
      GuardadoSinConfirmar() => <String>[
          'Este equipo guardó, pero no se sabe si el otro guardó.',
          _paraCompletarlo,
        ],
      GuardadoSoloAqui() => <String>[
          'Este equipo guardó, pero el otro no pudo guardar.',
          _paraCompletarlo,
        ],
      RelojesDistintos(:final HoraDeEquipo aqui, :final HoraDeEquipo alla) =>
        _deLosRelojes(aqui, alla, otroEquipo),
      NoSeAproboAqui(:final String porQue) => <String>[
          'No se aprobó el otro equipo: ${_enMinuscula(porQue)}.',
          'No se pasó nada, ni de este equipo ni del otro.',
          'Para intentarlo de nuevo, conéctelos otra vez con un código.',
        ],
      ElOtroNoAprobo() => <String>[
          'En el otro equipo no se aprobó éste.',
          'No se pasó nada, ni de este equipo ni del otro.',
          'La contraseña del propietario se escribe allá. Conéctelos otra vez con un código.',
        ],
      ElOtroCancelo() => <String>[
          'Se canceló en el otro equipo.',
          _sinCambios,
          'Para intentarlo de nuevo, conéctelos otra vez con un código.',
        ],
      LoRecibidoIlegible() => <String>[
          'No se pudo leer lo que mandó el otro equipo.',
          _sinCambios,
          _otraVezOConsulte,
        ],
      ElOtroNoPudoLeer() => <String>[
          'El otro equipo no pudo leer lo que se le mandó.',
          _sinCambios,
          _otraVezOConsulte,
        ],
      HayNumerosRepetidos(:final List<NumeroRepetido> numeros) => <String>[
          '${numeros.length == 1 ? 'Hay dos registros distintos con el mismo número' : 'Hay varios '
              'números repetidos, cada uno en dos registros distintos'}: '
              '${numeros.map(_repetido).join(', ')}.',
          _sinCambios,
          'No lo arregle por su cuenta: no borre ni anule nada, y consulte.',
        ],
      NoQuedarianIguales() => <String>[
          'No se guardó: los dos equipos no iban a quedar iguales.',
          _sinCambios,
          _otraVezOConsulte,
        ],
      CambioLoGuardado(:final bool elOtroGuardo) => <String>[
          'Mientras se sincronizaba, alguien vendió, abonó o corrigió algo en este equipo.',
          'En este equipo no cambió nada por la sincronización.',
          elOtroGuardo
              ? 'El otro equipo sí guardó: sincronice otra vez para completarlo.'
              : 'Sincronice otra vez.',
        ],
      ElOtroNoGuardo() => <String>[
          'El otro equipo no pudo guardar.',
          _sinCambios,
          _otraVezOConsulte,
        ],
      SincronizacionCancelada() => <String>['Se canceló.', _sinCambios],
      SeCortoLaSincronizacion() => <String>[
          'Se cortó la conexión.',
          _sinCambios,
          'Revise la Wi-Fi de los dos y sincronice otra vez.',
        ],
    };

/// El contrato del caso de uso.
String textoDeFalloInesperado(PasoDeSincronizacion paso) =>
    paso.index >= PasoDeSincronizacion.confirmando.index
        ? 'Algo falló al terminar. Este equipo ya había guardado. Sincronice otra vez para '
            'completarlo.'
        : 'Algo falló y no se pudo sincronizar. $_sinCambios Sincronice otra vez; si vuelve a '
            'pasar, consulte.';

List<String> _deLosRelojes(HoraDeEquipo aqui, HoraDeEquipo alla, String otroEquipo) {
  final bool otraZona = aqui.desfaseConUtc != alla.desfaseConUtc;
  String marca(HoraDeEquipo hora) {
    final DateTime t = hora.horaLocal;
    final String dia =
        '${diaEnPantalla(DiaContable.delCalendario(t))} ${_dos(t.hour)}:${_dos(t.minute)}';
    if (!otraZona) {
      return dia;
    }
    final Duration zona = hora.desfaseConUtc;
    final int minutos = zona.inMinutes.abs();
    return '$dia (zona UTC${zona.isNegative ? '-' : '+'}${_dos(minutos ~/ 60)}:'
        '${_dos(minutos % 60)})';
  }

  return <String>[
    'La hora de los dos equipos no coincide.',
    'Este equipo: ${marca(aqui)}',
    '$otroEquipo: ${marca(alla)}',
    _sinCambios,
    'En los ajustes de cada equipo, active la fecha y la hora automáticas'
        '${otraZona ? ', y la zona horaria automática' : ''}. Después sincronice otra vez.',
  ];
}

String _enMinuscula(String frase) => frase.substring(0, 1).toLowerCase() + frase.substring(1);

String _dos(int valor) => valor.toString().padLeft(2, '0');

String _repetido(NumeroRepetido uno) {
  final String que = switch (uno.tipo) {
    TipoDeRegistro.venta => 'factura',
    TipoDeRegistro.cotizacion => 'cotización',
    TipoDeRegistro.cliente => 'cliente',
    TipoDeRegistro.asiento => 'registro',
  };
  return '$que ${uno.presentado}';
}

String _factura(int numero) =>
    NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: numero).presentado;

String _nombrado(String nombre, String codigo) => '$nombre ($codigo)';
