import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/huella.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cotizacion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';

import 'registros_de_prueba.dart';

PlanDeFusion _plan(List<Registro> propio, List<Registro> recibido) {
  final ConjuntoDeRegistros mio = ConjuntoDeRegistros.de(propio);
  return PlanDeFusion.entre(
    propio: mio,
    indicePropio: mio.indice(resumen),
    recibido: ConjuntoDeRegistros.de(recibido),
    resumen: resumen,
  );
}

/// El plan de cada lado, con todo lo de uno mandado al otro.
(PlanDeFusion, PlanDeFusion) _losDos(List<Registro> a, List<Registro> b) {
  final (PlanDeFusion, PlanDeFusion) planes = (_plan(a, b), _plan(b, a));
  expect(planes.$1.huellaFinal, planes.$2.huellaFinal);
  expect(planes.$1.huellaFinal, matches(RegExp(r'^[0-9a-f]{64}$')));
  return planes;
}

Matcher _ilegible(TipoDeRegistro tipo) => throwsA(
      isA<RegistroIlegible>().having((RegistroIlegible e) => e.tipo, 'tipo', tipo),
    );

void main() {
  final RegistroDeCliente ana = cliente();
  final RegistroDeCliente berta = cliente(id: 'berta', codigo: 5000, nombre: 'Berta Solís');

  group('la huella', () {
    String huella(Registro registro) => huellaDe(registro, resumen);

    test('es la misma para el mismo registro, y otra si algo cambia', () {
      expect(huella(venta()), huella(venta()));
      expect(huella(venta()), hasLength(64));
      expect(huella(venta()), isNot(huella(venta(con: version(total: 10001)))));
      expect(huella(venta()), isNot(huella(venta(previas: <int>[t0 + 1]))));
    });

    test('no depende del orden en que se leyeron los abonos ni las marcas', () {
      final List<RegistroDeAbono> abonos = <RegistroDeAbono>[
        abono(1, id: 'a', en: t0 + 5),
        abono(2, id: 'b', en: t0 + 5),
        abono(3, id: 'c', en: t0 + 2),
      ];
      expect(
        huella(venta(abonos: abonos, previas: <int>[3, 1, 2])),
        huella(venta(abonos: abonos.reversed.toList(), previas: <int>[1, 2, 3, 3])),
      );
    });

    test('la del conjunto no depende del orden, y cambia si falta algo', () {
      String conjunto(List<Registro> registros) =>
          huellaDelConjunto(ConjuntoDeRegistros.de(registros).indice(resumen), resumen);
      expect(conjunto(<Registro>[ana, berta, venta()]), conjunto(<Registro>[venta(), berta, ana]));
      expect(conjunto(<Registro>[ana, berta]), isNot(conjunto(<Registro>[ana])));
      expect(conjunto(<Registro>[]), hasLength(64));
    });
  });

  group('qué entra', () {
    test('lo que falta se agrega y lo igual no se toca', () {
      final (PlanDeFusion a, PlanDeFusion b) = _losDos(
        <Registro>[ana, venta(), asiento()],
        <Registro>[ana, berta, otraVenta(cliente: 'berta')],
      );
      expect(a.clientes.single.despues, berta);
      expect(a.clientes.single.esNuevo, isTrue);
      expect(a.ventas.single.despues.id, 'venta-2');
      expect(a.asientos, isEmpty);
      expect(b.clientes, isEmpty);
      expect(b.ventas.single.despues, venta());
      expect(b.asientos.single.despues, asiento());
      expect(a.conflictos, isEmpty);
      expect(a.avisos, isEmpty);
    });

    test('con lo mismo en los dos no cambia nada', () {
      final List<Registro> todo = <Registro>[ana, venta(), cotizacion(), asiento()];
      final (PlanDeFusion a, _) = _losDos(todo, todo);
      expect(sinCambios(a), isTrue);
      expect(a.diasQueCambian, isEmpty);
    });

    test('el que no tiene nada recibe todo, sin avisos', () {
      final PlanDeFusion plan = _plan(<Registro>[], <Registro>[
        ana,
        berta,
        cliente(id: 'ana-2', codigo: 5001, nombre: 'ana mora'),
        venta(),
      ]);
      expect(plan.clientes, hasLength(3));
      expect(plan.ventas, hasLength(1));
      expect(plan.avisos, isEmpty);
      expect(sinCambios(plan), isFalse);
    });

    test('lo que se reemplaza dice cómo estaba', () {
      final RegistroDeVenta corregida =
          venta(con: version(total: 9000, corregidaEn: t0 + 5), previas: <int>[t0]);
      final Cambio<RegistroDeVenta> cambio =
          _plan(<Registro>[ana, venta()], <Registro>[corregida]).ventas.single;
      expect(cambio.antes, venta());
      expect(cambio.despues, corregida);
      expect(cambio.esNuevo, isFalse);
    });

    test('todo lo que quedaría está a mano', () {
      final PlanDeFusion plan = _plan(<Registro>[ana], <Registro>[berta]);
      expect(plan.quedaria.clientes.keys, unorderedEquals(<String>['ana', 'berta']));
    });
  });

  group('conflictos', () {
    test('los dos lados ven el mismo, con las dos versiones', () {
      final RegistroDeVenta vieja = venta(con: version(total: 8000, corregidaEn: t0 + 10));
      final RegistroDeVenta nueva = venta(con: version(total: 9000, corregidaEn: t0 + 20));
      final (PlanDeFusion a, PlanDeFusion b) =
          _losDos(<Registro>[ana, vieja], <Registro>[ana, nueva]);
      for (final PlanDeFusion plan in <PlanDeFusion>[a, b]) {
        final ConflictoDeVenta conflicto = plan.conflictos.single as ConflictoDeVenta;
        expect(conflicto.gana, nueva);
        expect(conflicto.pierde, vieja);
      }
    });

    test('el de un cliente dice qué datos difieren y no cuáles son', () {
      final (PlanDeFusion a, PlanDeFusion b) = _losDos(
        <Registro>[cliente(nombre: 'Ana M.', modificadoEn: t0 + 10)],
        <Registro>[cliente(correo: 'ana@correo.cr', modificadoEn: t0 + 20)],
      );
      for (final PlanDeFusion plan in <PlanDeFusion>[a, b]) {
        final ConflictoDeCliente conflicto = plan.conflictos.single as ConflictoDeCliente;
        expect(conflicto.codigo, 1);
        expect(conflicto.campos, <CampoDeCliente>[CampoDeCliente.nombre, CampoDeCliente.correo]);
      }
    });
  });

  group('avisos', () {
    /// El único aviso, que tienen que ver los dos.
    List<T> avisos<T extends AvisoDeFusion>(List<Registro> a, List<Registro> b) {
      final (PlanDeFusion unPlan, PlanDeFusion otroPlan) = _losDos(a, b);
      return <T>[unPlan.avisos.single as T, otroPlan.avisos.single as T];
    }

    void ninguno(List<Registro> a, List<Registro> b) {
      final (PlanDeFusion unPlan, PlanDeFusion otroPlan) = _losDos(a, b);
      expect(unPlan.avisos, isEmpty);
      expect(otroPlan.avisos, isEmpty);
    }

    test('quedó anulada, con lo que hay que devolver', () {
      for (final VentaQuedoAnulada aviso in avisos<VentaQuedoAnulada>(
        <Registro>[ana, venta(con: version(fiado: 10000, anulacion: anulada(t0 + 5)))],
        <Registro>[
          ana,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(4000, id: 'a')]),
        ],
      )) {
        expect(aviso.porDevolver, Colones.de(4000));
      }
    });

    test('corregida en el otro, también', () {
      for (final VentaQuedoAnulada aviso in avisos<VentaQuedoAnulada>(
        <Registro>[ana, venta(con: version(anulacion: anulada(t0 + 5)))],
        <Registro>[ana, venta(con: version(total: 9000, corregidaEn: t0 + 9))],
      )) {
        expect(aviso.porDevolver, isNull);
      }
    });

    test('anularla sin que el otro la tocara no avisa', () {
      final RegistroDeAbono comun = abono(4000, id: 'a');
      ninguno(
        <Registro>[
          ana,
          venta(
            con: version(fiado: 10000, anulacion: anulada(t0 + 5)),
            abonos: <RegistroDeAbono>[comun],
          ),
        ],
        <Registro>[ana, venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[comun])],
      );
    });

    test('cuánto se cobró de más y a quién', () {
      for (final SeCobroDeMas aviso in avisos<SeCobroDeMas>(
        <Registro>[
          ana,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(10000, id: 'a')]),
        ],
        <Registro>[
          ana,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(7000, id: 'b')]),
        ],
      )) {
        expect(aviso.monto, Colones.de(7000));
        expect(aviso.venta.clienteDeLaCuenta, 'ana');
        expect(aviso.venta.abonaronOtros, isFalse);
        expect(aviso.porCorreccion, isFalse);
      }
    });

    test('corregida a menos de lo abonado', () {
      for (final SeCobroDeMas aviso in avisos<SeCobroDeMas>(
        <Registro>[ana, venta(con: version(total: 3000, fiado: 3000, corregidaEn: t0 + 9))],
        <Registro>[
          ana,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(5000, id: 'a')]),
        ],
      )) {
        expect(aviso.monto, Colones.de(2000));
        expect(aviso.porCorreccion, isTrue);
      }
    });

    test('anulada y cobrada de más: un solo aviso, porque se devuelve todo', () {
      for (final VentaQuedoAnulada aviso in avisos<VentaQuedoAnulada>(
        <Registro>[
          ana,
          venta(
            con: version(fiado: 10000, anulacion: anulada(t0 + 5)),
            abonos: <RegistroDeAbono>[abono(10000, id: 'a')],
          ),
        ],
        <Registro>[
          ana,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(7000, id: 'b')]),
        ],
      )) {
        expect(aviso.porDevolver, Colones.de(17000));
      }
    });

    test('anulada en los dos: es un conflicto y no un aviso', () {
      ninguno(
        <Registro>[ana, venta(con: version(anulacion: anulada(t0 + 5, id: 'x')))],
        <Registro>[ana, venta(con: version(anulacion: anulada(t0 + 6, id: 'y')))],
      );
    });

    test('quien recibe por primera vez una venta abonada por otro, también se entera', () {
      final PlanDeFusion plan = _plan(<Registro>[], <Registro>[
        ana,
        berta,
        venta(
          con: version(cliente: 'berta', fiado: 10000),
          abonos: <RegistroDeAbono>[abono(5000, id: 'a')],
        ),
      ]);
      expect(plan.avisos.single, isA<AbonoDeOtroCliente>());
    });

    test('corregida a otro cliente', () {
      for (final AbonoDeOtroCliente aviso in avisos<AbonoDeOtroCliente>(
        <Registro>[
          ana,
          berta,
          venta(con: version(cliente: 'berta', fiado: 10000, corregidaEn: t0 + 9)),
        ],
        <Registro>[
          ana,
          berta,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(5000, id: 'a')]),
        ],
      )) {
        expect(aviso.venta.clienteDeLaCuenta, 'berta');
        expect(aviso.venta.abonadoPorCliente, <String, Colones>{'ana': Colones.de(5000)});
      }
    });

    test('corregida a otro cliente y a menos de lo abonado: un solo aviso, con las dos cosas',
        () {
      for (final SeCobroDeMas aviso in avisos<SeCobroDeMas>(
        <Registro>[
          ana,
          berta,
          venta(con: version(total: 3000, cliente: 'berta', fiado: 3000, corregidaEn: t0 + 9)),
        ],
        <Registro>[
          ana,
          berta,
          venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[abono(5000, id: 'a')]),
        ],
      )) {
        expect(aviso.monto, Colones.de(2000));
        expect(aviso.porCorreccion, isTrue);
        expect(aviso.venta.abonaronOtros, isTrue);
        expect(aviso.nombrados, containsAll(<String>['ana', 'berta']));
      }
    });

    test('después de un corte avisa el que no guardó, y el que guardó también si algo le llega', () {
      RegistroDeVenta con(List<RegistroDeAbono> abonos) =>
          venta(con: version(fiado: 10000), abonos: abonos);
      final RegistroDeAbono uno = abono(10000, id: 'a');
      final RegistroDeAbono otro = abono(7000, id: 'b');
      final List<Registro> guardo = <Registro>[ana, con(<RegistroDeAbono>[uno, otro])];

      expect(avisos<SeCobroDeMas>(guardo, <Registro>[ana, con(<RegistroDeAbono>[otro])]),
          hasLength(2));

      final (PlanDeFusion delQueGuardo, PlanDeFusion delNuevo) =
          _losDos(guardo, <Registro>[ana]);
      expect(delQueGuardo.avisos, isEmpty);
      expect(delNuevo.avisos.single, isA<SeCobroDeMas>());
    });

    test('lo cobrado de más que los dos ya sabían no se repite', () {
      final RegistroDeVenta deMas =
          venta(con: version(fiado: 1000), abonos: <RegistroDeAbono>[abono(5000, id: 'a')]);
      ninguno(<Registro>[ana, deMas], <Registro>[ana, deMas]);
    });

    test('la misma cotización en dos ventas', () {
      final RegistroDeVenta una = otraVenta(id: 'v1', numero: 1, cotizacion: 'cotizacion-1');
      final RegistroDeVenta otra = otraVenta(id: 'v2', cotizacion: 'cotizacion-1');
      for (final CotizacionVendidaDeMas aviso in avisos<CotizacionVendidaDeMas>(
        <Registro>[ana, cotizacion(convertida: true), una],
        <Registro>[ana, cotizacion(convertida: true), otra],
      )) {
        expect(aviso.cotizacion.id, 'cotizacion-1');
        expect(aviso.ventas, <RegistroDeVenta>[una, otra]);
      }
    });

    test('si las dos ventas ya estaban, corregir una no lo repite', () {
      RegistroDeVenta una({int? corregidaEn}) => venta(
            cotizacion: 'cotizacion-1',
            con: version(corregidaEn: corregidaEn),
            previas: <int>[if (corregidaEn != null) t0],
          );
      final List<Registro> comun = <Registro>[
        ana,
        cotizacion(convertida: true),
        otraVenta(cotizacion: 'cotizacion-1'),
      ];
      ninguno(<Registro>[...comun, una()], <Registro>[...comun, una(corregidaEn: t0 + 5)]);
    });

    test('si una ya está anulada no hay nada que decidir', () {
      final RegistroDeVenta anulo = venta(
        cotizacion: 'cotizacion-1',
        con: version(anulacion: anulada(t0 + 5)),
      );
      ninguno(
        <Registro>[ana, cotizacion(convertida: true), anulo],
        <Registro>[ana, cotizacion(convertida: true), otraVenta(cotizacion: 'cotizacion-1')],
      );
    });

    for (final (String como, RegistroDeCliente otra) in <(String, RegistroDeCliente)>[
      ('el mismo nombre', cliente(id: 'ana-2', codigo: 5000, nombre: 'ANA MORÁ')),
      (
        'el mismo WhatsApp',
        cliente(id: 'ana-2', codigo: 5000, nombre: 'Doña Ana', whatsapp: '+506 8888 7777'),
      ),
    ]) {
      test('dos clientes con $como', () {
        final RegistroDeCliente una = cliente(whatsapp: '8888-7777');
        for (final ClienteTalVezRepetido aviso
            in avisos<ClienteTalVezRepetido>(<Registro>[una], <Registro>[otra])) {
          expect(<RegistroDeCliente>[aviso.uno, aviso.otro], <RegistroDeCliente>[una, otra]);
        }
      });
    }

    test('dos que no se parecen, o sin WhatsApp los dos, no', () {
      ninguno(<Registro>[ana], <Registro>[berta]);
      ninguno(
        <Registro>[cliente(whatsapp: '-')],
        <Registro>[cliente(id: 'berta', codigo: 5000, nombre: 'Berta', whatsapp: '-')],
      );
    });

    test('los que ya estaban los dos no se vuelven a avisar', () {
      final RegistroDeCliente otra = cliente(id: 'ana-2', codigo: 5000);
      ninguno(<Registro>[ana, otra], <Registro>[ana, otra]);
      ninguno(
        <Registro>[ana, otra],
        <Registro>[cliente(correo: 'a@b.cr', modificadoEn: t0 + 5, previas: <int>[t0]), otra],
      );
    });
  });

  group('los días cuyo cierre cambia', () {
    final DiaContable hoy = diaDe(t0);
    final DiaContable manana = diaDe(t0 + 24 * 60 * 60 * 1000);

    List<DiaContable> dias(List<Registro> propio, List<Registro> recibido) =>
        _plan(<Registro>[ana, ...propio], <Registro>[ana, ...recibido]).diasQueCambian;

    test('el de una venta que entra, y el de cada abono suyo', () {
      final RegistroDeVenta fiada = venta(
        con: version(fiado: 10000),
        abonos: <RegistroDeAbono>[abono(1, id: 'a', en: t0 + 24 * 60 * 60 * 1000)],
      );
      expect(dias(<Registro>[], <Registro>[fiada]), <DiaContable>[hoy, manana]);
    });

    test('solo el del abono, si lo demás ya estaba', () {
      expect(
        dias(<Registro>[
          venta(con: version(fiado: 10000)),
        ], <Registro>[
          venta(
            con: version(fiado: 10000),
            abonos: <RegistroDeAbono>[abono(1, id: 'a', en: t0 + 24 * 60 * 60 * 1000)],
          ),
        ]),
        <DiaContable>[manana],
      );
    });

    test('el de la venta que se anuló', () {
      expect(
        dias(<Registro>[venta()], <Registro>[venta(con: version(anulacion: anulada(t0 + 5)))]),
        <DiaContable>[hoy],
      );
    });

    test('ninguno si entra anulada, o si corregirla no movió la plata', () {
      expect(dias(<Registro>[], <Registro>[venta(con: version(anulacion: anulada(t0 + 5)))]), isEmpty);
      expect(
        dias(<Registro>[venta()],
            <Registro>[venta(con: version(cliente: null, corregidaEn: t0 + 5))]),
        isEmpty,
      );
    });
  });

  group('números repetidos', () {
    test('dos facturas distintas con el mismo número', () {
      final (PlanDeFusion a, PlanDeFusion b) =
          _losDos(<Registro>[ana, venta()], <Registro>[ana, otraVenta(numero: 1)]);
      for (final PlanDeFusion plan in <PlanDeFusion>[a, b]) {
        expect(plan.numerosRepetidos.single.presentado, 'F-0001');
        expect(plan.numerosRepetidos.single.tipo, TipoDeRegistro.venta);
      }
    });

    test('dos cotizaciones, y dos clientes', () {
      final PlanDeFusion plan = _plan(
        <Registro>[ana, cotizacion()],
        <Registro>[cliente(id: 'x', nombre: 'X'), cotizacion(id: 'cotizacion-2')],
      );
      expect(plan.numerosRepetidos.map((NumeroRepetido r) => r.presentado),
          <String>['0001', 'C-0001']);
    });

    test('con más de cuatro cifras se leen enteros, y en el orden de los números', () {
      final PlanDeFusion plan = _plan(
        <Registro>[
          cliente(id: 'a', codigo: 10000, nombre: 'A'),
          cliente(id: 'b', codigo: 9999, nombre: 'B'),
        ],
        <Registro>[
          cliente(id: 'c', codigo: 10000, nombre: 'C'),
          cliente(id: 'd', codigo: 9999, nombre: 'D'),
        ],
      );
      expect(plan.numerosRepetidos.map((NumeroRepetido r) => r.presentado),
          <String>['9999', '10000']);
    });

    test('una factura y una cotización con el mismo valor no chocan', () {
      expect(_plan(<Registro>[ana, venta()], <Registro>[cotizacion()]).numerosRepetidos, isEmpty);
    });
  });

  group('lo recibido contradice lo propio', () {
    test('la misma venta con otro número', () {
      expect(() => _plan(<Registro>[ana, venta()], <Registro>[venta(numero: 2)]),
          _ilegible(TipoDeRegistro.venta));
    });

    test('el mismo abono con otro monto', () {
      RegistroDeVenta con(int monto) => venta(
            con: version(fiado: 10000),
            abonos: <RegistroDeAbono>[abono(monto, id: 'a')],
          );
      expect(() => _plan(<Registro>[ana, con(1)], <Registro>[con(2)]),
          _ilegible(TipoDeRegistro.venta));
    });

    test('el mismo cliente con otro código', () {
      expect(() => _plan(<Registro>[ana], <Registro>[cliente(codigo: 2)]),
          _ilegible(TipoDeRegistro.cliente));
      final RegistroDeCliente conOtraAlta = RegistroDeCliente(
        id: ana.id,
        codigo: ana.codigo,
        nombre: ana.nombre,
        whatsapp: null,
        correo: null,
        creadoEn: t0 + 1,
      );
      expect(() => _plan(<Registro>[ana], <Registro>[conOtraAlta]),
          _ilegible(TipoDeRegistro.cliente));
    });

    test('uno que entra solo, y juntado con lo propio ya no', () {
      RegistroDeCliente con(int desde) => cliente(
            modificadoEn: t0 + 1000000,
            previas: <int>[for (int i = 0; i < 160000; i++) t0 + desde + i],
          );
      expect(con(0).cabe && con(200000).cabe, isTrue);
      expect(() => _plan(<Registro>[con(0)], <Registro>[con(200000)]),
          _ilegible(TipoDeRegistro.cliente));
    });

    test('la misma cotización con otra cosa', () {
      expect(() => _plan(<Registro>[cotizacion()], <Registro>[cotizacion(numero: 2)]),
          _ilegible(TipoDeRegistro.cotizacion));
    });

    test('el mismo asiento con otra cosa', () {
      expect(() => _plan(<Registro>[asiento()], <Registro>[asiento(detalle: '0002')]),
          _ilegible(TipoDeRegistro.asiento));
    });

    test('un registro que viene dos veces', () {
      expect(() => _plan(<Registro>[], <Registro>[ana, ana]), _ilegible(TipoDeRegistro.cliente));
    });

    test('nombra a un cliente que nadie tiene: en la venta, en un abono o en una cotización', () {
      expect(() => _plan(<Registro>[], <Registro>[venta()]), _ilegible(TipoDeRegistro.venta));
      expect(
        () => _plan(<Registro>[
          ana,
        ], <Registro>[
          venta(
            con: version(fiado: 10000),
            abonos: <RegistroDeAbono>[abono(1, id: 'a', cliente: 'nadie')],
          ),
        ]),
        _ilegible(TipoDeRegistro.venta),
      );
      expect(() => _plan(<Registro>[ana], <Registro>[cotizacion(cliente: 'nadie')]),
          _ilegible(TipoDeRegistro.cotizacion));
      expect(_plan(<Registro>[ana], <Registro>[cotizacion(cliente: 'ana')]).cotizaciones,
          hasLength(1));
    });

    test('nombra una cotización que nadie tiene', () {
      expect(() => _plan(<Registro>[ana], <Registro>[venta(cotizacion: 'ninguna')]),
          _ilegible(TipoDeRegistro.venta));
    });

    group('una cotización convertida', () {
      final RegistroDeCotizacion vendida = cotizacion(convertida: true);
      final RegistroDeVenta suya = venta(cotizacion: vendida.id);

      test('sin ninguna venta que salga de ella', () {
        for (final List<Registro> propio in <List<Registro>>[
          <Registro>[ana],
          <Registro>[ana, cotizacion()],
          <Registro>[ana, cotizacion(), cotizacion(id: 'otra', numero: 2), venta(cotizacion: 'otra')],
        ]) {
          expect(() => _plan(propio, <Registro>[vendida]), _ilegible(TipoDeRegistro.cotizacion));
        }
      });

      test('con su venta entra, venga con ella o ya estuviera, y aunque esté anulada', () {
        expect(_plan(<Registro>[ana], <Registro>[vendida, suya]).cotizaciones, hasLength(1));
        expect(_plan(<Registro>[ana, cotizacion(), suya], <Registro>[vendida]).cotizaciones,
            hasLength(1));
        expect(
          _plan(<Registro>[ana], <Registro>[
            vendida,
            venta(cotizacion: vendida.id, con: version(anulacion: anulada(t0 + 5))),
          ]).cotizaciones,
          hasLength(1),
        );
      });
    });

    group('un identificador que ya es de otra venta:', () {
      final RegistroDeVenta otra = otraVenta();

      /// La segunda venta, con un solo identificador tomado de la primera.
      RegistroDeVenta con({
        String linea = 'l2',
        String pago = 'p2',
        String? abono_,
        String? anulacion,
      }) =>
          venta(
            id: otra.id,
            numero: otra.numero,
            con: VersionDeVenta(
              clienteId: 'ana',
              lineas: <LineaDocumento>[producto(10000, id: linea)],
              descuentoTotal: const SinDescuento(),
              pagos: <CobroRegistrado>[cobro(10000, id: pago)],
              fiado: Colones.cero,
              anulacion: anulacion == null ? null : anulada(t0 + 5, id: anulacion),
            ),
            abonos: <RegistroDeAbono>[if (abono_ != null) abono(1, id: abono_)],
          );

      final RegistroDeVenta primera = venta(
        con: version(anulacion: anulada(t0 + 5)),
        abonos: <RegistroDeAbono>[abono(1, id: 'abono-1')],
      );

      test('con los suyos pasa', () {
        expect(
          _plan(<Registro>[ana, primera], <Registro>[con(abono_: 'a2', anulacion: 'x2')]).ventas,
          hasLength(1),
        );
      });

      <String, RegistroDeVenta>{
        'una línea': con(linea: 'linea-1'),
        'un pago': con(pago: 'pago-1'),
        'un abono': con(abono_: 'abono-1'),
        'una anulación': con(anulacion: 'anulacion-1'),
      }.forEach((String que, RegistroDeVenta segunda) {
        test(que, () {
          expect(() => _plan(<Registro>[ana, primera], <Registro>[segunda]),
              _ilegible(TipoDeRegistro.venta));
        });
      });

      test('o de una cotización: van en la misma tabla', () {
        expect(() => _plan(<Registro>[ana, venta()], <Registro>[cotizacion(id: 'venta-1')]),
            _ilegible(TipoDeRegistro.venta));
      });
    });
  });
}
