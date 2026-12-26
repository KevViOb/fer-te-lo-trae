import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/anulacion.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_envio.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_servicio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/lector_de_mapa.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/validar_recibido.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import 'registros_de_prueba.dart';

const LectorDeRegistros _lector = LectorDeRegistros(MarcaDeTiempo.aFechaObligatoria);

void _pasa(Registro registro) {
  final Registro leido = _lector.leer(comoLlega(registro.aMapa()));
  expect(leido.runtimeType, registro.runtimeType);
  expect(leido.escritura, registro.escritura);
}

void _seRechaza(Object? json, TipoDeRegistro? tipo, {String? porque}) => expect(
      () => _lector.leer(json),
      throwsA(isA<RegistroIlegible>().having((RegistroIlegible e) => e.tipo, 'tipo', tipo)),
      reason: porque,
    );

/// [registro] con [cambio] aplicado después de escribirlo.
Map<String, Object?> _con(Registro registro, void Function(Map<String, dynamic> mapa) cambio) {
  final Map<String, dynamic> mapa = comoLlega(registro.aMapa());
  cambio(mapa);
  return mapa;
}

/// Una venta que lleva de todo.
RegistroDeVenta _completa() => venta(
      cotizacion: 'cotizacion-1',
      previas: <int>[t0],
      con: VersionDeVenta(
        clienteId: 'ana',
        lineas: <LineaDocumento>[
          LineaProducto(
            id: 'l1',
            orden: 1,
            descripcion: 'Camisa "de lino" ñ 👕',
            cantidad: 3,
            precioUnitario: Colones.de(3333),
            descuento: DescuentoPorcentaje(15),
            talla: 'M',
            color: 'Azul',
            marca: 'X',
            detalle: 'Manga larga',
          ),
          LineaServicio(
            id: 'l2',
            orden: 2,
            descripcion: 'Arreglo',
            cantidad: 1,
            precioUnitario: Colones.de(2000),
            descuento: DescuentoMonto(500),
          ),
          LineaEnvio(
            id: 'l3',
            orden: 3,
            monto: Colones.de(1500),
            descuento: const SinDescuento(),
          ),
        ],
        descuentoTotal: DescuentoMonto(499),
        pagos: <CobroRegistrado>[
          CobroRegistrado(
            id: 'p1',
            forma: FormaDePago.efectivo,
            monto: Colones.de(1000),
            efectivoEntregado: Colones.de(5000),
            referencia: null,
            fechaHora: t0,
          ),
          CobroRegistrado(
            id: 'p2',
            forma: FormaDePago.sinpe,
            monto: Colones.de(1000),
            efectivoEntregado: null,
            referencia: '123 456',
            fechaHora: t0,
          ),
          CobroRegistrado(
            id: 'p3',
            forma: FormaDePago.transferencia,
            monto: Colones.de(1000),
            efectivoEntregado: null,
            referencia: null,
            fechaHora: t0,
          ),
        ],
        fiado: Colones.de(8000),
        corregidaEn: t0 + 5,
        anulacion: anulada(t0 + 9),
      ),
      abonos: <RegistroDeAbono>[abono(300, id: 'a1'), abono(400, id: 'a2', en: t0 + 7)],
    );

final Map<String, Registro> _unoDeCada = <String, Registro>{
  'venta': _completa(),
  'cotización': cotizacion(convertida: true, cliente: 'ana'),
  'cliente': cliente(
    whatsapp: '8888-8888',
    correo: 'ana@correo.cr',
    modificadoEn: t0 + 5,
    previas: <int>[t0],
  ),
  'asiento': asiento(
    tipo: 'correccion.factura_corregida',
    autor: rafael,
    antes: '{"total":1}',
    despues: '{"total":2}',
    equipo: EquipoDelNegocio.celularRafael,
  ),
};

void main() {
  group('lo que la aplicación pudo guardar pasa', () {
    _unoDeCada.forEach((String que, Registro registro) {
      test('un registro completo de $que', () => _pasa(registro));
    });

    test('una factura emitida de antes de registrar el cobro, y la misma anulada', () {
      for (final AnulacionRegistrada? anulacion in <AnulacionRegistrada?>[null, anulada(t0 + 5)]) {
        _pasa(venta(
          con: VersionDeVenta(
            clienteId: null,
            lineas: <LineaDocumento>[producto(5000)],
            descuentoTotal: const SinDescuento(),
            pagos: const <CobroRegistrado>[],
            fiado: Colones.cero,
            anulacion: anulacion,
          ),
        ));
      }
    });

    test('una venta de ₡0, sin nada que cobrar', () {
      _pasa(venta(
        con: VersionDeVenta(
          clienteId: null,
          lineas: <LineaDocumento>[producto(5000)],
          descuentoTotal: DescuentoPorcentaje(100),
          pagos: const <CobroRegistrado>[],
          fiado: Colones.cero,
          corregidaEn: t0 + 5,
        ),
      ));
      _pasa(venta(con: version(total: 0)));
    });

    test('un descuento en colones más grande que la línea', () {
      _pasa(venta(
        con: version(total: 0, lineas: <LineaDocumento>[
          producto(5000).conDescuento(DescuentoMonto(9000)),
        ]),
      ));
    });

    test('un abono de antes de la decisión, sin quién lo cobró', () {
      _pasa(venta(
        con: version(fiado: 10000),
        abonos: <RegistroDeAbono>[
          RegistroDeAbono(
            cobro: cobro(100, id: 'a'),
            clienteId: 'ana',
            diaContable: diaDe(t0),
            usuarioId: null,
          ),
        ],
      ));
    });

    test('más abonado que fiado, y abonos sin nada fiado: así queda después de juntar', () {
      for (final int fiado in <int>[1000, 0]) {
        _pasa(venta(
          con: version(fiado: fiado),
          abonos: <RegistroDeAbono>[abono(5000, id: 'a')],
        ));
      }
    });

    test('una referencia en blanco, que el dominio no limpia', () {
      final CobroRegistrado pago = CobroRegistrado(
        id: 'p',
        forma: FormaDePago.sinpe,
        monto: Colones.de(10000),
        efectivoEntregado: null,
        referencia: '',
        fechaHora: t0,
      );
      _pasa(venta(
        con: VersionDeVenta(
          clienteId: null,
          lineas: version().lineas,
          descuentoTotal: const SinDescuento(),
          pagos: <CobroRegistrado>[pago],
          fiado: Colones.cero,
        ),
      ));
    });

    test('un asiento sin autor, sin valores y con el detalle que sea', () {
      _pasa(asiento(tipo: 'sesion.intento_fallido', detalle: 'dos\nrenglones  '));
      _pasa(asiento(tipo: 'instalacion.dispositivo_registrado', detalle: ''));
    });

    test('un asiento de cualquiera de los tres equipos, o de no se sabe cuál', () {
      for (final EquipoDelNegocio? equipo in <EquipoDelNegocio?>[null, ...EquipoDelNegocio.values]) {
        final RegistroDeAsiento uno = asiento(equipo: equipo);
        _pasa(uno);
        expect((_lector.leer(comoLlega(uno.aMapa())) as RegistroDeAsiento).equipo, equipo);
      }
    });

    test('cada tipo de asiento que la aplicación escribe hoy, menos los de sincronizar', () {
      for (final String tipo in <String>[
        'sesion.iniciada',
        'sesion.acceso_bloqueado',
        'acceso.denegado',
        'segundo_factor.camino_alternativo',
        'segundo_factor.contrasena_del_propietario',
        'usuario.creado',
        'usuario.contrasena_cambiada',
        'recuperacion.usada',
        'recuperacion.renovada',
        'ventas.exportadas',
        'ventas.exportacion_sin_guardar',
        'factura.anulada',
        'correccion.factura_corregida',
        'cliente.corregido',
        'instalacion.equipo_nuevo',
        'respaldo.sacado',
        'respaldo.guardado',
        'respaldo.sin_guardar',
        'respaldo.restaurado',
        'respaldo.base_recuperada',
        'respaldo.copia_fallida',
        'respaldo.numeracion_ajustada',
      ]) {
        _pasa(asiento(tipo: tipo, autor: gabriela));
      }
    });

    test('una cotización que ya había vencido al emitirla: el borrador quedó abierto tres días', () {
      _pasa(RegistroDeCotizacion(
        id: 'c',
        numero: 9999,
        fechaHora: t0,
        clienteId: null,
        usuarioId: rafael,
        dispositivoId: 'd',
        lineas: <LineaDocumento>[producto(1)],
        descuentoTotal: const SinDescuento(),
        venceEl: t0 - 1,
        convertida: false,
      ));
    });

    for (final int numero in <int>[1, 10000, 99999999]) {
      test('el número $numero, en una factura, una cotización y un cliente', () {
        _pasa(venta(numero: numero));
        _pasa(cotizacion(numero: numero));
        _pasa(cliente(codigo: numero));
      });
    }

    test('un vencimiento escrito a mano en el último día posible', () {
      final int ultimo = MarcaDeTiempo.aEnteroObligatorio(DateTime.utc(10000, 1, 1, 6));
      _pasa(RegistroDeCotizacion(
        id: 'c',
        numero: 1,
        fechaHora: t0,
        clienteId: null,
        usuarioId: rafael,
        dispositivoId: 'd',
        lineas: <LineaDocumento>[producto(1)],
        descuentoTotal: const SinDescuento(),
        venceEl: ultimo,
        convertida: false,
      ));
    });

    test('un día contable de otra zona horaria, o de después de las 22:00', () {
      for (final String dia in <String>['2026-11-30', '2026-12-01', '2026-12-02', '2026-12-03']) {
        expect(_lector.leer(_con(venta(), (Map<String, dynamic> m) => m['diaContable'] = dia)),
            isA<RegistroDeVenta>());
      }
    });

    test('un equipo que facturó con el reloj en 1970', () {
      _pasa(venta(en: 0));
    });

    test('importes absurdos que alguien pudo escribir: hasta el tope con que se vende', () {
      _pasa(venta(con: version(total: Colones.tope)));
      _pasa(venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[
        abono(Colones.tope, id: 'abono-1'),
        abono(Colones.tope, id: 'abono-2'),
      ]));
    });

    test('un motivo viejo con saltos de línea viaja en un renglón, y uno que no se ve, dicho', () {
      final AnulacionRegistrada viejo = anulada(t0 + 5, motivo: 'Se devolvió\nla camisa');
      expect(viejo.motivo, 'Se devolvió la camisa');
      _pasa(venta(con: version(anulacion: viejo)));
      final AnulacionRegistrada invisible = anulada(t0 + 5, motivo: '\u200B');
      expect(invisible.motivo, AnulacionRegistrada.motivoQueNoSeVe);
      _pasa(venta(con: version(anulacion: invisible)));
    });

    test('un cliente viejo viaja limpio, igual que lo lee la aplicación', () {
      for (final String? texto in <String?>[null, '', '  ', '\u200B', ' 8888\t 8888 ', 'a\u202Eb']) {
        final Cliente comoSeLee = Cliente(
          id: 'ana',
          codigo: const CodigoCliente(1),
          nombre: '  Ana \u200B  Mora ',
          whatsapp: texto,
          correo: texto,
          creadoEn: DateTime.utc(2026),
        );
        final RegistroDeCliente registro =
            cliente(nombre: '  Ana \u200B  Mora ', whatsapp: texto, correo: texto);
        expect(registro.nombre, comoSeLee.nombre);
        expect(registro.whatsapp, comoSeLee.whatsapp);
        expect(registro.correo, comoSeLee.correo);
        _pasa(registro);
      }
    });

    test('un texto larguísimo pegado', () {
      _pasa(cliente(nombre: 'a' * LectorDeMapa.topeDeTexto));
      _pasa(asiento(detalle: 'a' * (LectorDeMapa.topeDeTexto + 100)));
    });

    test('la factura se rehace con los datos de siempre', () {
      final RegistroDeVenta registro = _completa();
      final Factura factura = facturaDe(registro, MarcaDeTiempo.aFechaObligatoria);
      expect(factura.estado, EstadoDeFactura.anulada);
      expect(factura.total, registro.version.total);
      expect(factura.numero.presentado, 'F-0001');
      expect(factura.anulacion!.montoPorDevolver, Colones.de(700));
      expect(factura.anulacion!.motivo, isA<MotivoDeAnulacion>());
      expect(factura.corregidaEn!.isUtc, isTrue);
      expect(factura.vuelto, Colones.de(4000));
      expect(factura.pagos.map((Pago pago) => pago.forma),
          <FormaDePago>[FormaDePago.efectivo, FormaDePago.sinpe, FormaDePago.transferencia]);
      expect(factura.cotizacionOrigenId, 'cotizacion-1');
    });
  });

  group('se escribe todo, y siempre igual', () {
    test('una venta', () {
      Map<String, Object?> pago(String id, String forma, int? entregado, String? referencia) =>
          <String, Object?>{
            'id': id,
            'forma': forma,
            'monto': 1000,
            'efectivoEntregado': entregado,
            'referencia': referencia,
            'fechaHora': t0,
          };
      Map<String, Object?> abonado(String id, int monto, int en) => <String, Object?>{
            'id': id,
            'forma': 'EFECTIVO',
            'monto': monto,
            'efectivoEntregado': monto,
            'referencia': null,
            'fechaHora': en,
            'clienteId': 'ana',
            'diaContable': '2026-12-01',
            'usuarioId': rafael,
          };
      expect(_completa().aMapa(), <String, Object?>{
        'tipo': 'venta',
        'id': 'venta-1',
        'numero': 1,
        'fechaHora': t0,
        'diaContable': '2026-12-01',
        'usuarioId': rafael,
        'dispositivoId': 'celular-de-rafael',
        'cotizacionOrigenId': 'cotizacion-1',
        'version': <String, Object?>{
          'clienteId': 'ana',
          'lineas': <Object?>[
            <String, Object?>{
              'id': 'l1',
              'tipo': 'PRODUCTO',
              'descripcion': 'Camisa "de lino" ñ 👕',
              'talla': 'M',
              'color': 'Azul',
              'marca': 'X',
              'detalle': 'Manga larga',
              'cantidad': 3,
              'precioUnitario': 3333,
              'descuento': <String, Object?>{'tipo': 'PORCENTAJE', 'valor': 15},
            },
            <String, Object?>{
              'id': 'l2',
              'tipo': 'SERVICIO',
              'descripcion': 'Arreglo',
              'talla': null,
              'color': null,
              'marca': null,
              'detalle': null,
              'cantidad': 1,
              'precioUnitario': 2000,
              'descuento': <String, Object?>{'tipo': 'MONTO', 'valor': 500},
            },
            <String, Object?>{
              'id': 'l3',
              'tipo': 'ENVIO',
              'descripcion': 'Envío a domicilio',
              'talla': null,
              'color': null,
              'marca': null,
              'detalle': null,
              'cantidad': 1,
              'precioUnitario': 1500,
              'descuento': <String, Object?>{'tipo': 'NINGUNO', 'valor': 0},
            },
          ],
          'descuentoTotal': <String, Object?>{'tipo': 'MONTO', 'valor': 499},
          'pagos': <Object?>[
            pago('p1', 'EFECTIVO', 5000, null),
            pago('p2', 'SINPE', null, '123 456'),
            pago('p3', 'TRANSFERENCIA', null, null),
          ],
          'fiado': 8000,
          'total': 11000,
          'corregidaEn': t0 + 5,
          'anulacion': <String, Object?>{
            'id': 'anulacion-1',
            'usuarioId': rafael,
            'motivo': 'Se devolvió',
            'fechaHora': t0 + 9,
          },
        },
        'abonos': <Object?>[abonado('a2', 400, t0 + 7), abonado('a1', 300, t0 + 1000)],
        'versionesPrevias': <int>[t0],
      });
    });

    test('una cotización, un cliente y un asiento', () {
      expect(_unoDeCada['cotización']!.aMapa()..remove('lineas'), <String, Object?>{
        'tipo': 'cotizacion',
        'id': 'cotizacion-1',
        'numero': 1,
        'fechaHora': t0,
        'clienteId': 'ana',
        'usuarioId': gabriela,
        'dispositivoId': 'celular-de-gabriela',
        'descuentoTotal': <String, Object?>{'tipo': 'NINGUNO', 'valor': 0},
        'total': 10000,
        'venceEl': t0 + 3 * 24 * 60 * 60 * 1000,
        'convertida': true,
      });
      expect(_unoDeCada['cliente']!.aMapa(), <String, Object?>{
        'tipo': 'cliente',
        'id': 'ana',
        'codigo': 1,
        'nombre': 'Ana Mora',
        'whatsapp': '8888-8888',
        'correo': 'ana@correo.cr',
        'creadoEn': t0,
        'modificadoEn': t0 + 5,
        'versionesPrevias': <int>[t0],
      });
      expect(_unoDeCada['asiento']!.aMapa(), <String, Object?>{
        'tipo': 'asiento',
        'id': 'asiento-1',
        'momento': t0,
        'tipoDeAsiento': 'correccion.factura_corregida',
        'detalle': '0001',
        'idAutor': rafael,
        'valorAnterior': '{"total":1}',
        'valorNuevo': '{"total":2}',
        'equipo': 'celular_rafael',
      });
    });
  });

  group('cada dato roto se rechaza', () {
    _unoDeCada.forEach((String que, Registro registro) {
      test('$que: uno por uno, de otro tipo, ausente o de más', () {
        int probados = 0;
        void recorrer(Map<String, dynamic> Function(Map<String, dynamic>) donde, String ruta) {
          final Map<String, dynamic> mapa = donde(comoLlega(registro.aMapa()));
          for (final String clave in mapa.keys) {
            for (final Object? otro in <Object?>[
              <Object?>['x'],
              <String, Object?>{'x': 1},
              1.5,
              -1,
              'x' * (LectorDeMapa.topeDeTexto + 1),
              '\uD800',
              if (mapa[clave] is! bool) true,
              if (mapa[clave] is String) 7,

              if (mapa[clave] != null && mapa[clave] is! String) 'texto',
            ]) {
              final bool vale = registro.tipo == TipoDeRegistro.asiento &&
                  otro is String &&
                  otro != '\uD800' &&
                  <String>['detalle', 'valorAnterior', 'valorNuevo'].contains(clave);
              if (vale) {
                continue;
              }
              _seRechaza(
                _con(registro, (Map<String, dynamic> m) => donde(m)[clave] = otro),
                clave == 'tipo' && ruta.isEmpty ? null : registro.tipo,
                porque: '$ruta$clave = $otro',
              );
              probados++;
            }
            _seRechaza(
              _con(registro, (Map<String, dynamic> m) => donde(m).remove(clave)),
              clave == 'tipo' && ruta.isEmpty ? null : registro.tipo,
              porque: 'sin $ruta$clave',
            );
          }
          _seRechaza(
            _con(registro, (Map<String, dynamic> m) => donde(m)['deMas'] = null),
            registro.tipo,
            porque: '${ruta}deMas',
          );
        }

        Map<String, dynamic> dentro(Object? m, String clave, [int? i]) {
          final Object? valor = (m! as Map<String, dynamic>)[clave];
          return (i == null ? valor : (valor! as List<dynamic>)[i]) as Map<String, dynamic>;
        }

        recorrer((Map<String, dynamic> m) => m, '');
        if (registro is RegistroDeVenta) {
          recorrer((Map<String, dynamic> m) => dentro(m, 'version'), 'version.');
          recorrer((Map<String, dynamic> m) => dentro(m, 'abonos', 1), 'abono.');
          recorrer((Map<String, dynamic> m) => dentro(dentro(m, 'version'), 'anulacion'),
              'anulacion.');
          for (int i = 0; i < 3; i++) {
            recorrer((Map<String, dynamic> m) => dentro(dentro(m, 'version'), 'lineas', i),
                'linea $i.');
            recorrer((Map<String, dynamic> m) => dentro(dentro(m, 'version'), 'pagos', i),
                'pago $i.');
          }
          recorrer(
              (Map<String, dynamic> m) =>
                  dentro(dentro(dentro(m, 'version'), 'lineas', 0), 'descuento'),
              'descuento.');
          recorrer(
              (Map<String, dynamic> m) => dentro(dentro(m, 'version'), 'descuentoTotal'), 'total.');
        }
        if (registro is RegistroDeCotizacion) {
          recorrer((Map<String, dynamic> m) => dentro(m, 'lineas', 0), 'linea.');
        }
        expect(probados, greaterThan(40));
      });
    });

    test('algo que no es un registro', () {
      for (final Object? json in <Object?>[null, 1, 'venta', <Object?>[], <String, Object?>{}]) {
        _seRechaza(json, null);
      }
      _seRechaza(<String, Object?>{'tipo': 'usuario', 'id': 'x'}, null);
    });
  });

  group('lo que no cuadra se rechaza', () {
    final Map<String, void Function(Map<String, dynamic>)> enLaVenta =
        <String, void Function(Map<String, dynamic>)>{
      'el total no es el de las líneas': (Map<String, dynamic> m) => m['version']['total'] = 11501,
      'lo pagado y lo fiado no dan el total': (Map<String, dynamic> m) =>
          m['version']['fiado'] = 7999,
      'fiada sin cliente': (Map<String, dynamic> m) => m['version']['clienteId'] = null,
      'sin líneas': (Map<String, dynamic> m) => m['version']
        ..['lineas'] = <Object?>[]
        ..['total'] = 0
        ..['pagos'] = <Object?>[]
        ..['fiado'] = 0,
      'dos envíos': (Map<String, dynamic> m) {
        final Map<String, dynamic> v = m['version'] as Map<String, dynamic>;
        (v['lineas'] as List<dynamic>).add(comoLlega((v['lineas'][2] as Map<String, dynamic>))
          ..['id'] = 'l4');
        v['total'] = (v['total'] as int) + 1500;
        v['fiado'] = (v['fiado'] as int) + 1500;
      },
      'la escribió alguien que no es del negocio': (Map<String, dynamic> m) =>
          m['usuarioId'] = 'otra-persona',
      'la anuló alguien que no es del negocio': (Map<String, dynamic> m) =>
          m['version']['anulacion']['usuarioId'] = 'otra-persona',
      'la abonó alguien que no es del negocio': (Map<String, dynamic> m) =>
          m['abonos'][0]['usuarioId'] = 'otra-persona',
      'el día contable no puede ser el de esa hora': (Map<String, dynamic> m) =>
          m['diaContable'] = '2026-11-29',
      'ni el de cuatro días después': (Map<String, dynamic> m) => m['diaContable'] = '2026-12-04',
      'un día que no existe': (Map<String, dynamic> m) => m['diaContable'] = '2026-02-30',
      'el día de un abono no puede ser el de esa hora': (Map<String, dynamic> m) =>
          m['abonos'][0]['diaContable'] = '2026-11-01',
      'un pago de cero': (Map<String, dynamic> m) => m['version']
        ..['pagos'][1]['monto'] = 0
        ..['fiado'] = 9000,
      'un abono de cero': (Map<String, dynamic> m) => m['abonos'][0]
        ..['monto'] = 0
        ..['efectivoEntregado'] = 0,
      'entregó menos que lo que pagó': (Map<String, dynamic> m) =>
          m['version']['pagos'][0]['efectivoEntregado'] = 999,
      'un abono con menos entregado que lo abonado': (Map<String, dynamic> m) =>
          m['abonos'][0]['efectivoEntregado'] = 299,
      'efectivo con referencia': (Map<String, dynamic> m) =>
          m['version']['pagos'][0]['referencia'] = 'x',
      'un SINPE con efectivo entregado': (Map<String, dynamic> m) =>
          m['version']['pagos'][1]['efectivoEntregado'] = 1000,
      'un abono en efectivo con referencia': (Map<String, dynamic> m) =>
          m['abonos'][0]['referencia'] = 'x',
      'la descripción con espacios alrededor': (Map<String, dynamic> m) =>
          m['version']['lineas'][0]['descripcion'] = ' Camisa ',
      'una descripción vacía': (Map<String, dynamic> m) =>
          m['version']['lineas'][0]['descripcion'] = '',
      'la talla vacía en vez de ausente': (Map<String, dynamic> m) =>
          m['version']['lineas'][0]['talla'] = '',
      'un servicio con talla': (Map<String, dynamic> m) =>
          m['version']['lineas'][1]['talla'] = 'M',
      'un envío con otra descripción': (Map<String, dynamic> m) =>
          m['version']['lineas'][2]['descripcion'] = 'Envío gratis',
      'cantidad cero': (Map<String, dynamic> m) => m['version']['lineas'][1]['cantidad'] = 0,
      'un descuento de más del cien por ciento': (Map<String, dynamic> m) =>
          m['version']['lineas'][0]['descuento']['valor'] = 101,
      'sin descuento, pero con un valor': (Map<String, dynamic> m) =>
          m['version']['lineas'][2]['descuento']['valor'] = 5,
      'un motivo vacío': (Map<String, dynamic> m) => m['version']['anulacion']['motivo'] = '  ',
      'un motivo con saltos de línea': (Map<String, dynamic> m) =>
          m['version']['anulacion']['motivo'] = 'a\nb',
      'un identificador con otra cosa': (Map<String, dynamic> m) => m['id'] = "x' OR 1=1",
      'los abonos en otro orden': (Map<String, dynamic> m) =>
          m['abonos'] = (m['abonos'] as List<dynamic>).reversed.toList(),
      'las marcas repetidas': (Map<String, dynamic> m) => m['versionesPrevias'] = <int>[t0, t0],
      'su propia marca entre las previas': (Map<String, dynamic> m) =>
          m['versionesPrevias'] = <int>[t0, t0 + 9],
      'una marca de antes de 1970': (Map<String, dynamic> m) => m['versionesPrevias'] = <int>[-1],
      'una fecha del año 12000': (Map<String, dynamic> m) =>
          m['version']['corregidaEn'] = 316516593600000,
    };
    enLaVenta.forEach((String que, void Function(Map<String, dynamic>) cambio) {
      test('en una venta: $que', () => _seRechaza(_con(_completa(), cambio), TipoDeRegistro.venta));
    });

    for (final int numero in <int>[-1, 0, 100000000]) {
      test('el número $numero, en una factura, una cotización y un cliente', () {
        _seRechaza(comoLlega(venta(numero: numero).aMapa()), TipoDeRegistro.venta);
        _seRechaza(comoLlega(cotizacion(numero: numero).aMapa()), TipoDeRegistro.cotizacion);
        _seRechaza(comoLlega(cliente(codigo: numero).aMapa()), TipoDeRegistro.cliente);
      });
    }

    test('un importe que pasa del tope, aunque la cuenta dé la vuelta y cuadre', () {
      VersionDeVenta con(List<LineaDocumento> lineas, {List<CobroRegistrado>? pagos}) =>
          VersionDeVenta(
            clienteId: 'ana',
            lineas: lineas,
            descuentoTotal: const SinDescuento(),
            pagos: pagos ?? const <CobroRegistrado>[],
            fiado: Colones.cero,
          );

      Map<String, Object?> mandada(int precio, int cantidad, int total) =>
          _con(venta(con: con(<LineaDocumento>[producto(0)])), (Map<String, dynamic> m) {
            m['version']['lineas'][0]['precioUnitario'] = precio;
            m['version']['lineas'][0]['cantidad'] = cantidad;
            m['version']['total'] = total;
          });
      expect(_lector.leer(mandada(500, 2, 1000)), isA<RegistroDeVenta>());
      _seRechaza(mandada(1 << 32, 1 << 32, 0), TipoDeRegistro.venta, porque: 'da cero');
      _seRechaza(mandada(Colones.tope + 1, 1, Colones.tope + 1), TipoDeRegistro.venta);
      _seRechaza(mandada(0, 1 << 62, 0), TipoDeRegistro.venta, porque: 'la cantidad también se suma');

      final List<LineaDocumento> dosLineas = <LineaDocumento>[
        producto(Colones.tope),
        producto(1, id: 'linea-2', orden: 2),
      ];
      final List<CobroRegistrado> pagos = <CobroRegistrado>[
        cobro(Colones.tope),
        cobro(1, id: 'pago-2'),
      ];
      _seRechaza(comoLlega(venta(con: con(dosLineas, pagos: pagos)).aMapa()), TipoDeRegistro.venta,
          porque: 'cada línea entra, y el total no');
      _seRechaza(
        comoLlega(RegistroDeCotizacion(
          id: 'c',
          numero: 1,
          fechaHora: t0,
          clienteId: null,
          usuarioId: rafael,
          dispositivoId: 'd',
          lineas: dosLineas,
          descuentoTotal: const SinDescuento(),
          venceEl: t0,
          convertida: false,
        ).aMapa()),
        TipoDeRegistro.cotizacion,
      );
      _seRechaza(
        comoLlega(venta(
          con: version(fiado: 10000),
          abonos: <RegistroDeAbono>[abono(Colones.tope + 1, id: 'abono-1')],
        ).aMapa()),
        TipoDeRegistro.venta,
        porque: 'el cierre también suma los abonos',
      );
    });

    test('una venta sin pagos y corregida: corregir exige cobrarla', () {
      _seRechaza(
        _con(
          venta(
            con: VersionDeVenta(
              clienteId: null,
              lineas: version().lineas,
              descuentoTotal: const SinDescuento(),
              pagos: const <CobroRegistrado>[],
              fiado: Colones.cero,
              corregidaEn: t0 + 5,
            ),
          ),
          (_) {},
        ),
        TipoDeRegistro.venta,
      );
    });

    test('una venta de solo envío, y una cotización también', () {
      final LineaEnvio envio = LineaEnvio(
          id: 'l', orden: 1, monto: Colones.de(10000), descuento: const SinDescuento());
      _seRechaza(
        comoLlega(venta(con: version(lineas: <LineaDocumento>[envio])).aMapa()),
        TipoDeRegistro.venta,
      );
      _seRechaza(
        _con(cotizacion(), (Map<String, dynamic> m) {
          m['lineas'] = comoLlega(venta(con: version(lineas: <LineaDocumento>[envio])).aMapa())[
              'version'] is Map<String, dynamic>
              ? (comoLlega(venta(con: version(lineas: <LineaDocumento>[envio])).aMapa())['version']!
                  as Map<String, dynamic>)['lineas']
              : null;
        }),
        TipoDeRegistro.cotizacion,
      );
    });

    test('una cotización con otro total o de alguien de afuera', () {
      for (final MapEntry<String, Object?> dato in <String, Object?>{
        'total': 9999,
        'usuarioId': 'otra-persona',
      }.entries) {
        _seRechaza(_con(cotizacion(), (Map<String, dynamic> m) => m[dato.key] = dato.value),
            TipoDeRegistro.cotizacion,
            porque: dato.key);
      }
    });

    group('una marca por encima del límite', () {
      const int limite = LectorDeMapa.ultimaMarca;

      RegistroDeVenta corregida(int marca, List<int> previas) =>
          venta(con: version(corregidaEn: marca), previas: previas);
      RegistroDeCliente cambiado(int marca, List<int> previas) =>
          cliente(modificadoEn: marca, previas: previas);

      test('pasa si corrige a la inmediata anterior, las veces que sea', () {
        for (final (int marca, List<int> previas) in <(int, List<int>)>[
          (limite, <int>[t0]),
          (limite + 1, <int>[t0, limite]),
          (limite + 3, <int>[t0, limite, limite + 1, limite + 2]),

          (t0 + 5, <int>[t0, limite, limite + 1]),
        ]) {
          _pasa(corregida(marca, previas));
          _pasa(cambiado(marca, previas));
        }
        _pasa(venta(
          con: version(corregidaEn: limite + 1, anulacion: anulada(limite + 2)),
          previas: <int>[t0, limite, limite + 1],
        ));
      });

      test('no pasa si salta, venga donde venga', () {
        for (final (int marca, List<int> previas) in <(int, List<int>)>[
          (limite + 1, <int>[t0]),
          (limite + 2, <int>[t0, limite]),
          (limite + 3, <int>[t0, limite, limite + 2]),
          (t0 + 5, <int>[t0, limite + 1]),
          (9000000000000000000, <int>[t0, limite]),
        ]) {
          _seRechaza(comoLlega(corregida(marca, previas).aMapa()), TipoDeRegistro.venta,
              porque: '$marca después de $previas');
          _seRechaza(comoLlega(cambiado(marca, previas).aMapa()), TipoDeRegistro.cliente,
              porque: '$marca después de $previas');
        }
      });

      test('ni la de una corrección que la anulada no dice haber reemplazado', () {
        _seRechaza(
          comoLlega(venta(
            con: version(corregidaEn: limite + 1, anulacion: anulada(t0 + 9)),
            previas: <int>[t0],
          ).aMapa()),
          TipoDeRegistro.venta,
        );
      });

      test('ni la de crear, aunque la anterior esté', () {
        _seRechaza(
          _con(venta(previas: <int>[limite]),
              (Map<String, dynamic> m) => m['fechaHora'] = limite + 1),
          TipoDeRegistro.venta,
        );
        _seRechaza(
          _con(cliente(previas: <int>[limite]),
              (Map<String, dynamic> m) => m['creadoEn'] = limite + 1),
          TipoDeRegistro.cliente,
        );
      });
    });

    test('un cliente que el dominio habría guardado de otra forma', () {
      for (final MapEntry<String, Object?> dato in <String, Object?>{
        'nombre': 'Ana  Mora',
        'whatsapp': ' 8888',
        'correo': '',
        'versionesPrevias': <int>[t0 + 9, t0 + 1],
      }.entries) {
        _seRechaza(_con(cliente(), (Map<String, dynamic> m) => m[dato.key] = dato.value),
            TipoDeRegistro.cliente,
            porque: dato.key);
      }
      _seRechaza(_con(cliente(), (Map<String, dynamic> m) => m['nombre'] = ' \u200B '),
          TipoDeRegistro.cliente);
    });

    test('nada que venda, cobre ni anule puede venir a nombre de soporte', () {
      final String soporte = PersonaDelNegocio.soporte.id;
      for (final MapEntry<String, void Function(Map<String, dynamic>)> caso
          in <String, void Function(Map<String, dynamic>)>{
        'la venta': (Map<String, dynamic> m) => m['usuarioId'] = soporte,
        'la anulación': (Map<String, dynamic> m) =>
            m['version']['anulacion']['usuarioId'] = soporte,
        'el abono': (Map<String, dynamic> m) => m['abonos'][0]['usuarioId'] = soporte,
      }.entries) {
        _seRechaza(_con(_completa(), caso.value), TipoDeRegistro.venta, porque: caso.key);
      }
      _seRechaza(_con(cotizacion(), (Map<String, dynamic> m) => m['usuarioId'] = soporte),
          TipoDeRegistro.cotizacion);
    });

    group('los asientos del modo soporte', () {
      const Map<String, PersonaDelNegocio?> quienLosFirma = <String, PersonaDelNegocio?>{
        'soporte.activado': PersonaDelNegocio.propietario,
        'soporte.apagado': PersonaDelNegocio.propietario,
        'soporte.caducado': null,
        'soporte.codigo_fallido': null,
        'soporte.entrada': PersonaDelNegocio.soporte,
        'soporte.diagnostico_visto': PersonaDelNegocio.soporte,
        'soporte.diagnostico_copiado': PersonaDelNegocio.soporte,
        'soporte.registro_visto': PersonaDelNegocio.soporte,
      };

      test('llegan firmados por quien de verdad los hace, y por nadie más', () {
        for (final MapEntry<String, PersonaDelNegocio?> uno in quienLosFirma.entries) {
          for (final PersonaDelNegocio? quien in <PersonaDelNegocio?>[
            null,
            ...PersonaDelNegocio.values,
          ]) {
            final RegistroDeAsiento este = asiento(tipo: uno.key, autor: quien?.id);
            if (quien == uno.value) {
              _pasa(este);
            } else {
              _seRechaza(comoLlega(este.aMapa()), TipoDeRegistro.asiento,
                  porque: '${uno.key}, de ${quien?.name}');
            }
          }
        }
      });

      test('uno que no existe no llega, lo firme quien lo firme', () {
        for (final PersonaDelNegocio? quien in <PersonaDelNegocio?>[
          null,
          ...PersonaDelNegocio.values,
        ]) {
          _seRechaza(comoLlega(asiento(tipo: 'soporte.otra_cosa', autor: quien?.id).aMapa()),
              TipoDeRegistro.asiento,
              porque: '${quien?.name}');
        }
      });

      test('lo único suyo que no es de soporte es un acceso denegado', () {
        _pasa(asiento(tipo: 'acceso.denegado', autor: PersonaDelNegocio.soporte.id));
        for (final String tipo in <String>[
          'factura.anulada',
          'cliente.corregido',
          'respaldo.guardado',
          'sesion.iniciada',
          'algo.de_otra_version',
        ]) {
          _pasa(asiento(tipo: tipo, autor: PersonaDelNegocio.colaboradora.id));
          _seRechaza(
              comoLlega(asiento(tipo: tipo, autor: PersonaDelNegocio.soporte.id).aMapa()),
              TipoDeRegistro.asiento,
              porque: tipo);
        }
      });
    });

    test('un asiento de sincronizar, de un tipo que no lo es, o de alguien de afuera', () {
      for (final MapEntry<String, Object?> dato in <String, Object?>{
        'tipoDeAsiento': 'sincronizacion.equipos_conectados',
        'idAutor': 'otra-persona',
      }.entries) {
        _seRechaza(_con(asiento(), (Map<String, dynamic> m) => m[dato.key] = dato.value),
            TipoDeRegistro.asiento,
            porque: dato.key);
      }
      _seRechaza(_con(asiento(), (Map<String, dynamic> m) => m['tipoDeAsiento'] = 'Cualquier cosa'),
          TipoDeRegistro.asiento);
    });

    test('un asiento de un equipo que no es de los tres', () {
      for (final String clave in <String>['', ' ', 'tableta', 'CELULAR_RAFAEL', 'celularRafael']) {
        _seRechaza(_con(asiento(), (Map<String, dynamic> m) => m['equipo'] = clave),
            TipoDeRegistro.asiento,
            porque: '«$clave»');
      }
    });

    test('un registro más largo que el tope', () {
      final List<LineaDocumento> lineas = <LineaDocumento>[
        for (int i = 0; i < 25; i++)
          LineaServicio(
            id: 'l$i',
            orden: i + 1,
            descripcion: 'a' * LectorDeMapa.topeDeTexto,
            cantidad: 1,
            precioUnitario: Colones.de(1),
            descuento: const SinDescuento(),
          ),
      ];
      _seRechaza(comoLlega(venta(con: version(total: 25, lineas: lineas)).aMapa()),
          TipoDeRegistro.venta);
      _pasa(venta(con: version(total: 10, lineas: lineas.take(10).toList())));
    });

    test('el rechazo no dice nada de lo que venía', () {
      try {
        _lector.leer(_con(cliente(nombre: 'Ana Secreta'), (Map<String, dynamic> m) => m['id'] = '!'));
        fail('tenía que rechazarse');
      } on RegistroIlegible catch (fallo) {
        expect('$fallo', 'RegistroIlegible: cliente');
      }
      expect('${cliente(nombre: 'Ana Secreta')}', isNot(contains('Secreta')));
    });
  });
}
