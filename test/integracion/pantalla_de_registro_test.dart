import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/tarjeta_de_fila.dart';
import 'package:fertelotrae/adaptadores/entrada/control_de_periodo.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_registro.dart';
import 'package:fertelotrae/adaptadores/entrada/textos_del_registro.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_hechos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/diferencias.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/lector_de_valores.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/forma_de_pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

const Sesion _rafael = Sesion(idUsuario: 'id-rafael', nombre: 'rafael', rol: Rol.propietario);
const Sesion _gabriela =
    Sesion(idUsuario: 'id-gabriela', nombre: 'gabriela', rol: Rol.colaboradora);

/// El 31 de diciembre a las 23:00 de acá, dado en UTC.
final DateTime _finDeMes = DateTime(2026, 12, 31, 23).toUtc();

class _Registro implements RegistroDeHechos {
  _Registro([this.hechos = const <HechoAsentado>[]]);

  List<HechoAsentado> hechos;
  final Map<String, ValoresDelHecho> valores = <String, ValoresDelHecho>{};
  Map<String, String> personas = <String, String>{};
  Map<String, String> clientes = <String, String>{};
  final List<String> periodos = <String>[];
  final List<String> abiertos = <String>[];
  bool falla = false;
  bool fallanLosNombres = false;
  bool fallanLosValores = false;
  Completer<void>? espera;

  @override
  Future<List<HechoAsentado>> entre(
    DiaContable desde,
    DiaContable hasta, {
    required bool soloCambios,
  }) async {
    periodos.add('${desde.texto} ${hasta.texto} $soloCambios');
    final List<HechoAsentado> respuesta = <HechoAsentado>[
      for (final HechoAsentado hecho in hechos)
        if (!soloCambios || tiposDeCambio.contains(hecho.tipo)) hecho,
    ];
    final bool fallaba = falla;
    final Completer<void>? retenida = espera;
    espera = null;
    await retenida?.future;
    if (fallaba) {
      throw StateError('la base no contestó');
    }
    return respuesta;
  }

  @override
  Future<ValoresDelHecho?> valoresDe(String id) async {
    abiertos.add(id);
    if (fallanLosValores) {
      throw StateError('la base no contestó');
    }
    return valores[id];
  }

  @override
  Future<Map<String, String>> nombresDePersonas(Set<String> ids) async {
    if (fallanLosNombres) {
      throw StateError('la base no contestó');
    }
    return personas;
  }

  @override
  Future<Map<String, String>> nombresDeClientes(Set<String> codigos) async => clientes;
}

HechoAsentado _hecho(
  String id, {
  String tipo = AsientoDeCorreccion.facturaAnulada,
  String detalle = 'Factura F-0001 anulada. Motivo: se equivocó de talla',
  String? idAutor,
  EquipoDelNegocio? equipo = EquipoDelNegocio.computadora,
  bool tieneValores = false,
}) =>
    HechoAsentado(
      id: id,
      momento: DateTime(2026, 12, 5, 14, 7).toUtc(),
      tipo: tipo,
      detalle: detalle,
      idAutor: idAutor,
      equipo: equipo,
      tieneValores: tieneValores,
    );

String _valores({
  String? cliente,
  int total = 1000,
  List<LineaDocumento> lineas = const <LineaDocumento>[],
  List<Pago> pagos = const <Pago>[],
}) =>
    valoresDeFactura(
      lineas: lineas,
      descuentoTotal: const SinDescuento(),
      total: Colones.de(total),
      pagos: pagos,
      deuda: Colones.cero,
      codigoDeCliente: cliente,
    );

final BitacoraEnMemoria _bitacora = BitacoraEnMemoria();

Future<void> _abrir(
  WidgetTester t,
  _Registro registro, {
  Sesion sesion = _rafael,
  double letra = 1,
  bool esperar = true,
  ControlDeAcceso? control,
}) async {
  await t.pumpWidget(MaterialApp(
    builder: (BuildContext context, Widget? hijo) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(letra)),
      child: hijo!,
    ),
    home: PantallaDeRegistro(
      sesion: sesion,
      controlDeAcceso: control ??
          ControlDeAcceso(
        repositorioUsuarios: RepositorioUsuariosEnMemoria(),
        segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.negado),
        bitacora: _bitacora,
        reloj: RelojFijo(_finDeMes),
        identificadores: GeneradorEnSecuencia(),
        autenticacion: Autenticacion(DerivadorFalso()),
      ),
      consultar: consultarLaBitacora(registro),
      reloj: RelojFijo(_finDeMes),
    ),
  ));
  if (esperar) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
}

Future<void> _tocar(WidgetTester t, Finder que) async {
  await t.ensureVisible(que);
  await t.pumpAndSettle();
  await t.tap(que);
  await t.pumpAndSettle();
}

/// El de verdad, hasta que se le pide que rechace.
class _Control extends ControlDeAcceso {
  _Control()
      : super(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.negado),
          bitacora: _bitacora,
          reloj: RelojFijo(_finDeMes),
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        );

  bool rechaza = false;

  @override
  Future<Permiso> autorizar(
    Sesion sesion,
    Accion accion, {
    PedirContrasena? pedirContrasenaDelPropietario,
  }) async =>
      rechaza ? const Denegado('Ya no puede ver esto') : super.autorizar(sesion, accion);
}

LineaProducto _bolso(int precio) => LineaProducto(
      id: 'l',
      orden: 0,
      descripcion: 'Bolso',
      cantidad: 1,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    );

Finder _fila(String id) => find.byKey(Key('hecho-$id'));

void main() {
  group('la lista', () {
    testWidgets('abre en el mes de acá, aun el último día a las 23:00, y en «Cambios»',
        (WidgetTester t) async {
      final _Registro registro = _Registro();

      await _abrir(t, registro);

      expect(registro.periodos, <String>['2026-12-01 2026-12-31 true']);
    });

    testWidgets('fecha, hora, quién, qué y equipo, sin el motivo', (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a', idAutor: PersonaDelNegocio.propietario.id),
      ])
        ..personas = <String, String>{PersonaDelNegocio.propietario.id: 'Rafael Mora'};

      await _abrir(t, registro);

      expect(find.text('Factura anulada'), findsOneWidget);
      expect(find.byType(TarjetaDeFila), findsOneWidget);
      expect(find.textContaining('Rafael Mora'), findsOneWidget);
      expect(find.textContaining('05/12/2026 14:07'), findsOneWidget);
      expect(find.textContaining('Computadora'), findsOneWidget);
      expect(find.textContaining('F-0001'), findsOneWidget);
      expect(find.textContaining('se equivocó de talla'), findsNothing);
    });

    testWidgets('sin autor y sin equipo', (WidgetTester t) async {
      await _abrir(t, _Registro(<HechoAsentado>[_hecho('a', equipo: null)]));

      expect(find.textContaining('Sin identificar'), findsOneWidget);
      expect(find.textContaining('No se sabe en qué equipo'), findsOneWidget);
    });

    testWidgets('un tipo desconocido se ve con su texto', (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a', tipo: 'algo.nuevo', detalle: 'Pasó una cosa nueva'),
      ]);
      await _abrir(t, registro);
      await _tocar(t, find.text('Todo'));

      expect(find.text('Otro hecho'), findsOneWidget);
      expect(find.textContaining('Pasó una cosa nueva'), findsOneWidget);
    });

    testWidgets('las fechas de una exportación se leen como en el resto', (WidgetTester t) async {
      await _abrir(
        t,
        _Registro(<HechoAsentado>[
          _hecho('e',
              tipo: AsientoDeExportacion.ventasExportadas,
              detalle: 'Exportación de las ventas del 2026-12-01 al 2026-12-31 (3 facturas)'),
        ]),
      );
      await _tocar(t, find.text('Todo'));

      expect(find.textContaining('ventas del 01/12/2026 al 31/12/2026'), findsOneWidget);
      expect(find.textContaining('2026-12'), findsNothing);
    });

    testWidgets('un renglón por cada corrección', (WidgetTester t) async {
      await _abrir(
        t,
        _Registro(<HechoAsentado>[
          _hecho('a', tipo: AsientoDeCorreccion.facturaCorregida),
          _hecho('b', tipo: AsientoDeCorreccion.facturaCorregida),
        ]),
      );

      expect(find.text('Factura corregida'), findsNWidgets(2));
    });

    testWidgets('«Todo» a un toque, sobre el mismo período', (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a'),
        _hecho('b', tipo: AsientoDeSeguridad.sesionIniciada, detalle: 'Entró'),
      ]);
      await _abrir(t, registro);
      expect(_fila('b'), findsNothing);

      await _tocar(t, find.text('Todo'));

      expect(_fila('b'), findsOneWidget);
      expect(registro.periodos.last, '2026-12-01 2026-12-31 false');

      await _tocar(t, find.text('Cambios'));

      expect(_fila('b'), findsNothing);
    });

    testWidgets('sin cambios lo dice y ofrece «Todo»; sin nada dice otra cosa',
        (WidgetTester t) async {
      final _Registro registro = _Registro();
      await _abrir(t, registro);

      expect(find.textContaining('No hubo cambios'), findsOneWidget);
      expect(find.textContaining('No hay nada'), findsNothing);

      await _tocar(t, find.text('Ver todo'));

      expect(registro.periodos.last, '2026-12-01 2026-12-31 false');
      expect(find.textContaining('No hay nada'), findsOneWidget);
      expect(find.textContaining('No hubo cambios'), findsNothing);
      expect(find.text('Ver todo'), findsNothing);
    });

    testWidgets('un fallo de lectura no parece un mes vacío, y deja reintentar',
        (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[_hecho('a')])..falla = true;
      await _abrir(t, registro);

      expect(find.textContaining('No se pudo'), findsOneWidget);
      expect(find.textContaining('No hubo'), findsNothing);
      expect(find.textContaining('No hay'), findsNothing);

      registro.falla = false;
      await _tocar(t, find.text('Reintentar'));

      expect(_fila('a'), findsOneWidget);
    });

    testWidgets('si fallan los nombres tampoco se muestran a medias', (WidgetTester t) async {
      await _abrir(
          t,
          _Registro(<HechoAsentado>[_hecho('a', idAutor: 'x')])..fallanLosNombres = true);

      expect(find.text('Reintentar'), findsOneWidget);
      expect(_fila('a'), findsNothing);
    });

    testWidgets('mientras carga lo dice, y una respuesta vieja no pisa a la nueva',
        (WidgetTester t) async {
      final Completer<void> vieja = Completer<void>();
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('b', tipo: AsientoDeSeguridad.sesionIniciada, detalle: 'Entró'),
      ])
        ..espera = vieja;
      await _abrir(t, registro, esperar: false);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await t.tap(find.text('Todo'));
      await t.pumpAndSettle();
      vieja.complete();
      await t.pumpAndSettle();

      expect(_fila('b'), findsOneWidget);
      expect(find.textContaining('No hubo cambios'), findsNothing);
    });

    testWidgets('se puede elegir otro período', (WidgetTester t) async {
      final _Registro registro = _Registro();
      await _abrir(t, registro);

      await _tocar(t, find.text('Filtro'));
      await _tocar(t, find.text('Año'));
      await _tocar(t, find.text('Buscar'));

      expect(registro.periodos.last, '2026-01-01 2026-12-31 true');
      expect(find.byType(ControlDePeriodo), findsNothing);
    });

    testWidgets('con miles solo arma los que se ven', (WidgetTester t) async {
      await _abrir(
          t, _Registro(<HechoAsentado>[for (int i = 0; i < 3000; i++) _hecho('$i')]));

      expect(_fila('0'), findsOneWidget);
      expect(find.byType(ListTile).evaluate().length, lessThan(30));
    });

    testWidgets('la colaboradora no lo abre, no se lee nada y queda asentado',
        (WidgetTester t) async {
      _bitacora.asientos.clear();
      final _Registro registro = _Registro(<HechoAsentado>[_hecho('a')]);

      await _abrir(t, registro, sesion: _gabriela);

      expect(find.textContaining('Su rol no permite'), findsOneWidget);
      expect(registro.periodos, isEmpty);
      expect(_fila('a'), findsNothing);
      expect(find.text('Todo'), findsNothing);
      expect(find.text('Filtro'), findsNothing);
      expect(_bitacora.asientos.single.tipo, AsientoDeSeguridad.accesoDenegado);
    });
  });

  group('el detalle', () {
    testWidgets('una anulación: motivo, antes emitida y después anulada',
        (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[_hecho('a')]);
      await _abrir(t, registro);

      await _tocar(t, _fila('a'));

      expect(find.text('se equivocó de talla'), findsOneWidget);
      expect(find.text('Antes: emitida'), findsOneWidget);
      expect(find.text('Después: anulada'), findsOneWidget);
      expect(find.textContaining('05/12/2026 14:07'), findsOneWidget);
      expect(find.textContaining('Computadora'), findsOneWidget);
      expect(registro.abiertos, isEmpty);
    });

    testWidgets('una corrección muestra lo que cambió, con el nombre de hoy del cliente',
        (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a', tipo: AsientoDeCorreccion.facturaCorregida, tieneValores: true),
      ])
        ..clientes = <String, String>{'0002': 'Ana Mora'};
      registro.valores['a'] = (
        antes: _valores(total: 1000),
        despues: _valores(total: 2500, cliente: '0002'),
      );
      await _abrir(t, registro);

      await _tocar(t, _fila('a'));

      expect(find.text('Antes: ₡1 000'), findsOneWidget);
      expect(find.text('Después: ₡2 500'), findsOneWidget);
      expect(find.text('Antes: Sin cliente'), findsOneWidget);
      expect(find.text('Después: Ana Mora (0002)'), findsOneWidget);
      expect(registro.abiertos, <String>['a']);
    });

    for (final (String nombre, ValoresDelHecho valores, String dice)
        in <(String, ValoresDelHecho, String)>[
      ('ilegible', (antes: 'roto', despues: null), 'No se puede mostrar'),
      ('igual', (antes: _valores(), despues: _valores()), 'La factura dice lo mismo'),
    ]) {
      testWidgets(nombre, (WidgetTester t) async {
        final _Registro registro = _Registro(<HechoAsentado>[
          _hecho('a', tipo: AsientoDeCorreccion.facturaCorregida, tieneValores: true),
        ]);
        registro.valores['a'] = valores;
        await _abrir(t, registro);

        await _tocar(t, _fila('a'));

        expect(find.textContaining(dice), findsOneWidget);
      });
    }

    testWidgets('si no se puede leer el antes y el después, deja reintentar',
        (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a', tipo: AsientoDeCorreccion.facturaCorregida, tieneValores: true),
      ])
        ..fallanLosValores = true;
      registro.valores['a'] = (antes: _valores(), despues: _valores(total: 3000));
      await _abrir(t, registro);
      await _tocar(t, _fila('a'));

      expect(find.textContaining('No se pudo'), findsOneWidget);
      expect(find.textContaining('dice lo mismo'), findsNothing);

      registro.fallanLosValores = false;
      await _tocar(t, find.text('Reintentar'));

      expect(find.textContaining('₡3 000'), findsOneWidget);
    });

    testWidgets('un cliente corregido: cuál, con su nombre de hoy, y que no se guarda lo de '
        'antes', (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a', tipo: AsientoDeClientes.corregido, detalle: '0007'),
      ])
        ..clientes = <String, String>{'0007': 'Luis Solís'};
      await _abrir(t, registro);

      expect(find.textContaining('Luis Solís (0007)'), findsOneWidget);
      await _tocar(t, _fila('a'));

      expect(find.textContaining('Luis Solís (0007)'), findsOneWidget);
      expect(find.text('Los datos de antes no se guardan.'), findsOneWidget);
    });
  });

  group('lo que trae una sincronización', () {
    Future<void> abrirUno(WidgetTester t, _Registro registro) async {
      await _abrir(t, registro);
      await _tocar(t, _fila('a'));
    }

    _Registro conflicto(ValoresDelHecho valores) => _Registro(<HechoAsentado>[
          _hecho('a',
              tipo: AsientoDeSincronizacion.conflictoDeVenta,
              detalle: 'F-0001: se había cambiado en los dos equipos.',
              tieneValores: true),
        ])
          ..valores['a'] = valores;

    testWidgets('un conflicto dice cuál se descartó y cuál quedó, nunca «antes»',
        (WidgetTester t) async {
      await abrirUno(
        t,
        conflicto((
          antes: _valores(total: 16000, lineas: <LineaDocumento>[_bolso(16000)]),
          despues: _valores(total: 17000, lineas: <LineaDocumento>[_bolso(17000)]),
        )),
      );

      expect(find.text('La que se descartó: ₡16 000'), findsOneWidget);
      expect(find.text('La que quedó: ₡17 000'), findsOneWidget);
      expect(find.textContaining('La que quedó: 1 × Bolso'), findsOneWidget);
      expect(find.textContaining('Antes'), findsNothing);
      expect(find.textContaining('Después'), findsNothing);
    });

    testWidgets('un conflicto con artículos de un solo lado tampoco dice que se agregaron',
        (WidgetTester t) async {
      await abrirUno(
          t, conflicto((antes: _valores(), despues: _valores(lineas: <LineaDocumento>[_bolso(1)]))));

      expect(find.text('Artículo que está solo en la que quedó'), findsOneWidget);
      expect(find.textContaining('Se agregó'), findsNothing);
    });

    testWidgets('dos versiones iguales en un conflicto no hablan de antes y después',
        (WidgetTester t) async {
      await abrirUno(t, conflicto((antes: _valores(), despues: _valores())));

      expect(find.textContaining('Las dos dicen lo mismo'), findsOneWidget);
      expect(find.textContaining('antes y después'), findsNothing);
    });

    for (final (String nombre, int total) in <(String, int)>[('sola', 1000), ('con otros', 2000)]) {
      testWidgets('una venta que llega anulada, $nombre: emitida y anulada', (WidgetTester t) async {
        final _Registro registro = _Registro(<HechoAsentado>[
          _hecho('a',
              tipo: AsientoDeSincronizacion.ventaCambiada,
              detalle: 'F-0001: llegó cambiada de Celular de Gabriela. Quedó anulada',
              tieneValores: true),
        ])
          ..valores['a'] = (antes: _valores(), despues: _valores(total: total));

        await abrirUno(t, registro);

        expect(find.text('Antes: emitida'), findsOneWidget);
        expect(find.text('Después: anulada'), findsOneWidget);
        expect(find.textContaining('dice lo mismo'), findsNothing);
        expect(find.text('Después: ₡2 000'), total == 2000 ? findsOneWidget : findsNothing);
      });
    }

    testWidgets('rotula quién sincronizó y a dónde llegó, en la lista y en el detalle',
        (WidgetTester t) async {
      final _Registro registro = _Registro(<HechoAsentado>[
        _hecho('a',
            tipo: AsientoDeSincronizacion.clienteCambiado,
            detalle: 'Cliente 0001: llegó corregido',
            idAutor: PersonaDelNegocio.propietario.id),
      ]);
      await _abrir(t, registro);

      expect(find.textContaining('Sincronizó: Propietario'), findsOneWidget);
      expect(find.text('Llegó a: Computadora'), findsOneWidget);
      await _tocar(t, _fila('a'));

      expect(find.text('Sincronizó: Propietario'), findsOneWidget);
      expect(find.text('Llegó a: Computadora'), findsOneWidget);
      expect(find.textContaining('Quién:'), findsNothing);
      expect(find.textContaining('Equipo:'), findsNothing);
    });

    const String cuenta = 'F-0001: se cobró de más ₡7 000. A nombre de: 0002. '
        'Abonado: 0001 ₡500, 0002 ₡6 500';

    for (final (String nombre, String cliente, String visto) in <(String, String, String)>[
      (
        'que imita un abono',
        'Ana Mora (0001) ₡50 000, Luis',
        'Ana Mora (0001) ₡50 000, Luis'
      ),
      ('de 4 200 letras', 'a' * 4200, '${'a' * 60}…'),
      ('con comas y puntos', 'Mora, Ana. 0002 ₡5 000', 'Mora, Ana. 0002 ₡5 000'),
    ]) {
      testWidgets('dinero por resolver con un nombre $nombre: el código y el monto van primero',
          (WidgetTester t) async {
        final _Registro registro = _Registro(<HechoAsentado>[
          _hecho('a', tipo: AsientoDeSincronizacion.dineroPorResolver, detalle: cuenta),
        ])
          ..clientes = <String, String>{'0001': cliente, '0002': 'Beto'};
        await _abrir(t, registro);

        expect(find.text(cuenta), findsOneWidget);
        await _tocar(t, _fila('a'));

        expect(find.text('F-0001: se cobró de más ₡7 000.'), findsOneWidget);
        expect(find.text('A nombre de: 0002 · Beto'), findsOneWidget);
        expect(find.text('0001 · ₡500 · $visto'), findsOneWidget);
        expect(find.text('0002 · ₡6 500 · Beto'), findsOneWidget);
      });
    }

    testWidgets('dinero por resolver sin cliente, y de uno que no está en el padrón',
        (WidgetTester t) async {
      await _abrir(
          t,
          _Registro(<HechoAsentado>[
            _hecho('a',
                tipo: AsientoDeSincronizacion.dineroPorResolver,
                detalle: 'F-0001: quedó anulada. A nombre de: sin cliente. Abonado: 0001 ₡4 000'),
          ]));
      await _tocar(t, _fila('a'));

      expect(find.text('A nombre de: sin cliente'), findsOneWidget);
      expect(find.text('0001 · ₡4 000'), findsOneWidget);
    });

    testWidgets('dinero por resolver escrito de otra forma se muestra tal cual',
        (WidgetTester t) async {
      await _abrir(
          t,
          _Registro(<HechoAsentado>[
            _hecho('a',
                tipo: AsientoDeSincronizacion.dineroPorResolver,
                detalle: 'F-0001: algo. A nombre de: 0001. Abonado: quién sabe'),
          ]));
      await _tocar(t, _fila('a'));

      expect(find.text('F-0001: algo. A nombre de: 0001. Abonado: quién sabe'), findsOneWidget);
    });
  });

  group('la lista larga', () {
    List<HechoAsentado> muchos(int cuantos) => <HechoAsentado>[
          for (int i = 0; i < cuantos; i++) _hecho('$i'),
        ];

    Future<void> alFinal(WidgetTester t) async {
      final ScrollPosition posicion =
          t.state<ScrollableState>(find.byType(Scrollable).first).position;
      for (int i = 0; i < 5; i++) {
        posicion.jumpTo(posicion.maxScrollExtent);
        await t.pumpAndSettle();
      }
    }

    testWidgets('de a 200, con cuántos faltan', (WidgetTester t) async {
      await _abrir(t, _Registro(muchos(450)));
      await alFinal(t);

      expect(_fila('199'), findsOneWidget);
      expect(_fila('200'), findsNothing);
      await _tocar(t, find.text('Ver más (faltan 250)'));
      await alFinal(t);
      expect(_fila('399'), findsOneWidget);
      await _tocar(t, find.text('Ver más (faltan 50)'));
      await alFinal(t);

      expect(_fila('449'), findsOneWidget);
      expect(find.textContaining('Ver más'), findsNothing);
    });

    testWidgets('al cambiar de vista o de período vuelve a 200', (WidgetTester t) async {
      await _abrir(t, _Registro(muchos(250)));
      for (final Future<void> Function() cambiar in <Future<void> Function()>[
        () => _tocar(t, find.text('Todo')),
        () async {
          await _tocar(t, find.text('Filtro'));
          await _tocar(t, find.text('Buscar'));
        },
      ]) {
        await alFinal(t);
        await _tocar(t, find.text('Ver más (faltan 50)'));
        t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
        await t.pumpAndSettle();
        await cambiar();
        await alFinal(t);

        expect(find.text('Ver más (faltan 50)'), findsOneWidget);
      }
    });
  });

  group('el período elegido', () {
    for (final (String granularidad, String rango) in <(String, String)>[
      ('Día', '2026-11-10 2026-11-10'),
      ('Semana', '2026-11-09 2026-11-15'),
      ('Mes', '2026-11-01 2026-11-30'),
      ('Año', '2026-01-01 2026-12-31'),
    ]) {
      testWidgets('$granularidad del día que se eligió', (WidgetTester t) async {
        final _Registro registro = _Registro();
        await _abrir(t, registro);

        await _tocar(t, find.text('Filtro'));
        await _tocar(t, find.byIcon(Icons.event));
        await _tocar(t, find.byTooltip('Previous month'));
        await _tocar(t, find.text('10'));
        await _tocar(t, find.text('Aceptar'));
        await _tocar(t, find.text(granularidad));
        await _tocar(t, find.text('Buscar'));

        expect(registro.periodos.last, '$rango true');
      });
    }
  });

  testWidgets('el fallo de una consulta vieja no pisa a la nueva', (WidgetTester t) async {
    final Completer<void> vieja = Completer<void>();
    final _Registro registro = _Registro(<HechoAsentado>[_hecho('a')])
      ..espera = vieja
      ..falla = true;
    await _abrir(t, registro, esperar: false);
    registro.falla = false;

    await t.tap(find.text('Todo'));
    await t.pumpAndSettle();
    vieja.complete();
    await t.pumpAndSettle();

    expect(_fila('a'), findsOneWidget);
    expect(find.textContaining('No se pudo'), findsNothing);
  });

  testWidgets('el rechazo del permiso al abrir el detalle se dice', (WidgetTester t) async {
    final _Control control = _Control();
    final _Registro registro = _Registro(<HechoAsentado>[
      _hecho('a', tipo: AsientoDeCorreccion.facturaCorregida, tieneValores: true),
    ]);
    await _abrir(t, registro, control: control);
    control.rechaza = true;

    await _tocar(t, _fila('a'));

    expect(find.text('Ya no puede ver esto'), findsOneWidget);
    expect(registro.abiertos, isEmpty);
  });

  test('los seis que traen una sincronización, y ninguno más', () {
    bool loTrajo(String tipo) =>
        _hecho('a', tipo: tipo, detalle: 'x').loTrajoUnaSincronizacion;

    for (final String tipo in <String>[
      AsientoDeSincronizacion.ventaCambiada,
      AsientoDeSincronizacion.clienteCambiado,
      AsientoDeSincronizacion.conflictoDeVenta,
      AsientoDeSincronizacion.conflictoDeCliente,
      AsientoDeSincronizacion.dineroPorResolver,
      AsientoDeSincronizacion.cotizacionRepetida,
    ]) {
      expect(loTrajo(tipo), isTrue, reason: tipo);
    }
    for (final String tipo in <String>[
      AsientoDeSincronizacion.datosPasados,
      AsientoDeSincronizacion.equiposConectados,
      AsientoDeCorreccion.facturaAnulada,
    ]) {
      expect(loTrajo(tipo), isFalse, reason: tipo);
    }
  });

  test('en un conflicto, el orden distinto no se cuenta como un cambio', () {
    expect(
      describirCambios(const <Diferencia>[CambioElOrdenDeLasLineas()], const NombresDelRegistro(),
              dosVersiones: true)
          .single
          .titulo,
      'Los artículos están en otro orden',
    );
  });

  group('lo que no está en el padrón o viene raro', () {
    test('un código recibido con saltos no fabrica renglones', () {
      final CambioMostrado dice = describirCambio(
        const CambioElCliente(antes: '1\nTotal: ₡0', despues: null),
        const NombresDelRegistro(),
      );
      expect(dice.antes, '1 Total: ₡0');
    });

    test('miles de invisibles delante no hacen desaparecer el texto', () {
      for (final String invisible in <String>['\u200B', '\u00AD', '\u2800', '\n', ' ']) {
        expect(textoCorto('${invisible * 5000}se equivocó', 40), 'se equivocó',
            reason: invisible.runes.single.toRadixString(16));
      }
      expect(textoCorto('a${'\u2060' * 5000}bc', 40), endsWith('bc'));
      expect(textoCorto('x' * 100, 40), '${'x' * 40}…');
      expect(textoCorto('a\n\n  b', 40), 'a b');
      expect(textoCorto('\u200B \u2800', 40), '');
    });
  });

  group('ningún cambio se ve igual antes y después', () {
    LineaAsentada linea({
      String tipo = 'PRODUCTO',
      String descripcion = 'Tenis',
      String? talla = '40',
      String? color = 'rojo',
      String? marca = 'Uno',
      String? detalle = 'x',
      int cantidad = 1,
      int precio = 100,
      DescuentoAsentado? descuento,
      int subtotal = 100,
    }) =>
        (
          tipo: tipo,
          descripcion: descripcion,
          talla: talla,
          color: color,
          marca: marca,
          detalle: detalle,
          cantidad: cantidad,
          precio: Colones.de(precio),
          descuento: descuento,
          subtotal: Colones.de(subtotal),
        );
    DescuentoAsentado monto(int valor, int rebajado) =>
        (descuento: DescuentoMonto(valor), monto: Colones.de(rebajado));
    final String largo = 'z' * 300;

    final Map<String, (LineaAsentada, LineaAsentada)> pares =
        <String, (LineaAsentada, LineaAsentada)>{
      'tipo': (linea(), linea(tipo: 'SERVICIO')),
      'descripción': (linea(), linea(descripcion: 'Botas')),
      'descripción, al final de una larga': (
        linea(descripcion: '${largo}a'),
        linea(descripcion: '${largo}b')
      ),
      'descripción, un espacio': (linea(descripcion: 'a b'), linea(descripcion: 'a  b')),
      'talla': (linea(), linea(talla: '41')),
      'talla quitada': (linea(), linea(talla: null)),
      'color': (linea(), linea(color: 'azul')),
      'color por marca': (linea(color: 'Uno', marca: null), linea(color: null)),
      'marca': (linea(), linea(marca: 'Dos')),
      'detalle': (linea(), linea(detalle: 'y')),
      'detalle, algo que no se ve': (linea(), linea(detalle: 'x\u200B')),
      'cantidad': (linea(), linea(cantidad: 2)),
      'precio': (linea(), linea(precio: 101)),
      'descuento': (linea(), linea(descuento: monto(5, 5))),
      'descuento topado': (
        linea(descuento: monto(100, 100)),
        linea(descuento: monto(200, 100))
      ),
      'subtotal': (linea(), linea(subtotal: 99)),
    };

    for (final MapEntry<String, (LineaAsentada, LineaAsentada)> par in pares.entries) {
      test(par.key, () {
        final (LineaAsentada antes, LineaAsentada despues) = par.value;
        for (final CambioMostrado dice in <CambioMostrado>[
          describirCambio(
              LineaCambiada(antes: antes, despues: despues), const NombresDelRegistro()),
        ]) {
          expect(dice.antes, isNot(dice.despues));
        }
        final List<CambioMostrado> sueltas = describirCambios(
          <Diferencia>[LineaQuitada(antes), LineaAgregada(despues)],
          const NombresDelRegistro(),
          dosVersiones: false,
        );
        expect(sueltas.first.antes, isNot(sueltas.last.despues));
      });
    }

    test('el color, la marca y el detalle se nombran, y el tipo cuando cambió', () {
      final CambioMostrado dice = describirCambio(
          LineaCambiada(antes: linea(), despues: linea(tipo: 'ENVIO')),
          const NombresDelRegistro());
      expect(dice.antes, allOf(startsWith('Producto: '), contains('color rojo'),
          contains('marca Uno'), contains('detalle x')));
      expect(dice.despues, startsWith('Envío: '));
    });

    test('tampoco el descuento del total ni los pagos', () {
      final PagoAsentado pago =
          (forma: FormaDePago.sinpe, monto: Colones.de(1), entregado: null, referencia: '1 2');
      final PagoAsentado otro =
          (forma: FormaDePago.sinpe, monto: Colones.de(1), entregado: null, referencia: '1  2');
      for (final Diferencia cambio in <Diferencia>[
        CambioElDescuento(antes: monto(100, 100), despues: monto(200, 100)),
        CambiaronLosPagos(antes: <PagoAsentado>[pago], despues: <PagoAsentado>[otro]),
        const CambioElCliente(antes: '0001', despues: '0001 '),
      ]) {
        final CambioMostrado dice = describirCambio(cambio, const NombresDelRegistro());
        expect(dice.antes, isNot(dice.despues), reason: '$cambio');
      }
    });
  });

  group('cómo se dice cada cambio', () {
    const NombresDelRegistro nombres =
        NombresDelRegistro(clientes: <String, String>{'0001': 'Ana'});
    final LineaAsentada linea = (
      tipo: 'PRODUCTO',
      descripcion: 'Tenis\nrojas\u202E',
      talla: '40',
      color: 'rojo',
      marca: 'Marca',
      detalle: null,
      cantidad: 2,
      precio: Colones.de(5000),
      descuento: (descuento: DescuentoPorcentaje(10), monto: Colones.de(1000)),
      subtotal: Colones.de(9000),
    );
    const String dicha =
        '2 × Tenis rojas, talla 40, color rojo, marca Marca, a ₡5 000 cada uno, '
        '10 % de descuento (₡1 000), subtotal ₡9 000';

    test('el cliente', () {
      final CambioMostrado dice =
          describirCambio(const CambioElCliente(antes: null, despues: '0001'), nombres);
      expect((dice.antes, dice.despues), ('Sin cliente', 'Ana (0001)'));
    });

    test('las líneas', () {
      expect(describirCambio(LineaAgregada(linea), nombres),
          (titulo: 'Se agregó un artículo', antes: null, despues: 'Producto: $dicha'));
      expect(describirCambio(LineaQuitada(linea), nombres),
          (titulo: 'Se quitó un artículo', antes: 'Producto: $dicha', despues: null));
      final LineaAsentada otra = (
        tipo: 'PRODUCTO',
        descripcion: 'Botas',
        talla: null,
        color: null,
        marca: null,
        detalle: 'de cuero',
        cantidad: 1,
        precio: Colones.de(1),
        descuento: null,
        subtotal: Colones.de(1),
      );
      expect(describirCambio(LineaCambiada(antes: linea, despues: otra), nombres), (
        titulo: 'Cambió un artículo',
        antes: dicha,
        despues: '1 × Botas, detalle de cuero, a ₡1 cada uno, subtotal ₡1',
      ));
      expect(describirCambio(const CambioElOrdenDeLasLineas(), nombres).titulo,
          'Cambió el orden de los artículos');
    });

    test('el descuento, el total y la deuda', () {
      final CambioMostrado descuento = describirCambio(
        CambioElDescuento(
            antes: null, despues: (descuento: DescuentoMonto(500), monto: Colones.de(500))),
        nombres,
      );
      expect((descuento.antes, descuento.despues), ('Sin descuento', 'Descuento de ₡500'));
      expect(
        describirCambio(
            CambioElTotal(antes: Colones.de(1), despues: Colones.de(2000)), nombres),
        (titulo: 'Total', antes: '₡1', despues: '₡2 000'),
      );
      expect(
        describirCambio(
            CambioLaDeuda(antes: Colones.cero, despues: Colones.de(700)), nombres),
        (titulo: 'Quedaba debiendo', antes: '₡0', despues: '₡700'),
      );
    });

    test('los pagos', () {
      final CambioMostrado dice = describirCambio(
        CambiaronLosPagos(antes: const <PagoAsentado>[], despues: <PagoAsentado>[
          (
            forma: FormaDePago.efectivo,
            monto: Colones.de(1000),
            entregado: Colones.de(2000),
            referencia: null
          ),
          (forma: FormaDePago.sinpe, monto: Colones.de(500), entregado: null, referencia: '99'),
        ]),
        nombres,
      );
      expect(dice.antes, 'Sin pagos');
      expect(dice.despues,
          'Efectivo ₡1 000, entregó ₡2 000\nSINPE Móvil ₡500, referencia 99');
    });
  });

  testWidgets('en 320x568 con la letra al doble nada se desborda y todo se toca',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final String enorme = '${'palabra\n' * 3000}${'x' * 3000}\u200B';
    final _Registro registro = _Registro(<HechoAsentado>[
      _hecho('a',
          tipo: AsientoDeCorreccion.facturaCorregida,
          detalle: 'Factura F-0001 corregida. Motivo: $enorme',
          idAutor: 'x',
          tieneValores: true),
      _hecho('b', tipo: AsientoDeSincronizacion.datosPasados, detalle: enorme),
      _hecho('c', tipo: AsientoDeSincronizacion.clienteCambiado, detalle: 'Cliente 0001: $enorme'),
    ])
      ..personas = <String, String>{'x': 'Nombre' * 20}
      ..clientes = <String, String>{'0001': 'Apellido' * 30};
    registro.valores['a'] = (
      antes: _valores(),
      despues: _valores(
        total: 99999999,
        cliente: '0001',
        lineas: <LineaDocumento>[
          LineaProducto(
              id: 'l', orden: 0, cantidad: 1, precioUnitario: Colones.de(1), descripcion: 'z' * 200,
              descuento: const SinDescuento()),
        ],
        pagos: <Pago>[
          PagoEfectivo(
              id: 'p',
              monto: Colones.de(1),
              fechaHora: DateTime.utc(2026),
              efectivoEntregado: Colones.de(1)),
        ],
      ),
    );

    await _abrir(t, registro, letra: 2);
    await _tocar(t, find.text('Todo'));
    await _tocar(t, find.text('Filtro'));
    await _tocar(t, find.text('Buscar'));
    await _tocar(t, _fila('a'));
    await t.drag(find.byType(ListView), const Offset(0, -3000));
    await t.pumpAndSettle();

    expect(t.takeException(), isNull);
  });

  testWidgets('la colaboradora, los vacíos y el fallo tampoco se desbordan',
      (WidgetTester t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final _Registro registro = _Registro()..falla = true;

    await _abrir(t, registro, letra: 2);
    registro.falla = false;
    await _tocar(t, find.text('Reintentar'));
    await _tocar(t, find.text('Ver todo'));
    await _abrir(t, registro, letra: 2, sesion: _gabriela);

    expect(t.takeException(), isNull);
  });

  group('un toque doble abre una sola vez', () {
    testWidgets('el renglón del registro', (WidgetTester t) async {
      await _abrir(t, _Registro(<HechoAsentado>[_hecho('a')]));
      final VoidCallback tocar = t
          .widget<ListTile>(find.descendant(
              of: _fila('a'), matching: find.byType(ListTile), matchRoot: true))
          .onTap!;
      tocar();
      tocar();
      await t.pumpAndSettle();

      expect(find.byType(AppBar, skipOffstage: false), findsNWidgets(2));
    });
  });
}
