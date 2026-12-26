import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/entrada/textos_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/avisos_de_fusion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_cobro.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro_de_venta.dart';

import '../dominio/sincronizacion/registros_de_prueba.dart';

const Map<String, ClienteNombrado> _clientes = <String, ClienteNombrado>{
  'ana': (codigo: '0001', nombre: 'Ana Mora'),
  'beto': (codigo: '5000', nombre: 'Beto Solís'),
  'carla': (codigo: '6000', nombre: 'Carla Ruiz'),
};

const CuentaDeRegistros _nada = CuentaDeRegistros();

SincronizacionCompleta _completa({
  CuentaDeRegistros recibido = _nada,
  CuentaDeRegistros enviado = _nada,
  List<Conflicto> conflictos = const <Conflicto>[],
  List<AvisoDeFusion> avisos = const <AvisoDeFusion>[],
  List<DiaContable> dias = const <DiaContable>[],
}) =>
    SincronizacionCompleta(
      recibido: recibido,
      enviado: enviado,
      conflictos: conflictos,
      avisos: avisos,
      diasQueCambian: dias,
      clientes: _clientes,
    );

String _final(ResultadoDeSincronizacion fin) =>
    textoDelFinal(fin, otroEquipo: 'Computadora').join('\n');

void main() {
  group('las cuentas', () {
    test('singular y plural, sin los ceros y sin la bitácora', () {
      expect(cuentaEnPalabras(const CuentaDeRegistros(ventas: 3, abonos: 1, bitacora: 9)),
          '3 ventas, 1 abono');
      expect(
          cuentaEnPalabras(const CuentaDeRegistros(
              ventas: 1, abonos: 2, anulaciones: 2, cotizaciones: 1, clientes: 2)),
          '1 venta, 2 abonos, 2 anulaciones, 1 cotización, 2 clientes');
      expect(
          cuentaEnPalabras(
              const CuentaDeRegistros(anulaciones: 1, cotizaciones: 2, clientes: 1)),
          '1 anulación, 2 cotizaciones, 1 cliente');
      expect(cuentaEnPalabras(const CuentaDeRegistros(bitacora: 4)), isEmpty);
    });

    test('ya estaban iguales solo si no hubo nada en ningún sentido', () {
      expect(yaEstabanIguales(_completa()), isTrue);
      expect(yaEstabanIguales(_completa(recibido: const CuentaDeRegistros(bitacora: 2))), isTrue);
      expect(yaEstabanIguales(_completa(recibido: const CuentaDeRegistros(ventas: 1))), isFalse);
      expect(yaEstabanIguales(_completa(enviado: const CuentaDeRegistros(abonos: 1))), isFalse);
      expect(
          yaEstabanIguales(_completa(conflictos: <Conflicto>[
            const ConflictoDeCliente(
                id: 'ana', codigo: 1, campos: <CampoDeCliente>[CampoDeCliente.correo]),
          ])),
          isFalse);
      expect(yaEstabanIguales(_completa(dias: <DiaContable>[diaDe(t0)])), isFalse);
      expect(
          yaEstabanIguales(_completa(avisos: <AvisoDeFusion>[
            ClienteTalVezRepetido(cliente(), cliente(id: 'otra', codigo: 5000)),
          ])),
          isFalse);
    });
  });

  group('los avisos', () {
    test('anulada con dinero por devolver', () {
      final VentaQuedoAnulada aviso = VentaQuedoAnulada(venta(
        con: version(fiado: 10000, anulacion: anulada(t0 + 5000)),
        abonos: <RegistroDeAbono>[abono(3000, id: 'a')],
      ));

      expect(
          textoDeAviso(aviso, _clientes),
          'La factura F-0001 quedó anulada: en un equipo se anuló y en el otro la habían '
          'corregido o abonado. Pendiente de devolución a Ana Mora (0001): ₡3 000. Devuelva ese '
          'dinero o acuérdelo con la persona.');
    });

    test('anulada sin dinero por devolver no inventa ninguno', () {
      const String esperado =
          'La factura F-0001 quedó anulada: en un equipo se anuló y en el otro la habían '
          'corregido o abonado. Si el cambio todavía hace falta, haga una factura nueva.';

      expect(
          textoDeAviso(
              VentaQuedoAnulada(venta(con: version(anulacion: anulada(t0 + 5000)))), _clientes),
          esperado);
      expect(
          textoDeAviso(
              VentaQuedoAnulada(
                  venta(con: version(fiado: 10000, anulacion: anulada(t0 + 5000)))),
              _clientes),
          esperado);
    });

    test('se cobró de más por los abonos de los dos', () {
      final SeCobroDeMas aviso = SeCobroDeMas(
        venta(con: version(fiado: 5000), abonos: <RegistroDeAbono>[
          abono(5000, id: 'a'),
          abono(2000, id: 'b'),
        ]),
        porCorreccion: false,
      );

      expect(
          textoDeAviso(aviso, _clientes),
          'En la factura F-0001 se cobró de más: ₡2 000 a Ana Mora (0001), porque entre los dos '
          'equipos se anotaron más abonos de lo que se debía. Devuelva ese dinero o acuérdelo con '
          'la persona.');
    });

    test('se cobró de más por una corrección', () {
      final SeCobroDeMas aviso = SeCobroDeMas(
        venta(con: version(fiado: 1000), abonos: <RegistroDeAbono>[abono(3000, id: 'a')]),
        porCorreccion: true,
      );

      expect(
          textoDeAviso(aviso, _clientes),
          'En la factura F-0001 se cobró de más: ₡2 000 a Ana Mora (0001), porque la factura se '
          'corrigió y lo que se debía quedó por debajo de lo que ya se había abonado. Devuelva ese '
          'dinero o acuérdelo con la persona.');
    });

    test('abonos de otro cliente', () {
      final AbonoDeOtroCliente aviso = AbonoDeOtroCliente(venta(
        con: version(fiado: 10000),
        abonos: <RegistroDeAbono>[abono(3000, id: 'a', cliente: 'beto')],
      ));

      expect(
          textoDeAviso(aviso, _clientes),
          'La factura F-0001 quedó a nombre de Ana Mora (0001), pero tiene abonos de otra '
          'persona. Abonó: Beto Solís (5000) ₡3 000. Pregunte a quién le corresponde ese dinero.');
    });

    group('con abonos de alguien que no es el cliente de la factura', () {
      final List<RegistroDeAbono> deBetoYAna = <RegistroDeAbono>[
        abono(3000, id: 'a', cliente: 'beto', en: t0 + 1000),
        abono(1000, id: 'b', en: t0 + 2000),
        abono(500, id: 'c', cliente: 'beto', en: t0 + 3000),
      ];

      test('cobrado de más: quién abonó y cuánto cada uno, sin decir a quién devolverle', () {
        expect(
            textoDeAviso(
                SeCobroDeMas(venta(con: version(fiado: 1000), abonos: deBetoYAna),
                    porCorreccion: true),
                _clientes),
            'En la factura F-0001 se cobró de más: ₡3 500, porque la factura se corrigió y lo que '
            'se debía quedó por debajo de lo que ya se había abonado. La factura quedó a nombre de Ana '
            'Mora (0001), pero tiene abonos de otra persona. Abonaron: Beto Solís (5000) ₡3 500 y '
            'Ana Mora (0001) ₡1 000. Pregunte a quién le corresponde ese dinero.');
      });

      test('anulada: a cada uno lo que puso', () {
        expect(
            textoDeAviso(
                VentaQuedoAnulada(venta(
                    con: version(fiado: 10000, anulacion: anulada(t0 + 5000)),
                    abonos: deBetoYAna)),
                _clientes),
            'La factura F-0001 quedó anulada: en un equipo se anuló y en el otro la habían '
            'corregido o abonado. Había quedado a nombre de Ana Mora (0001), pero tiene abonos de '
            'otra persona. Pendiente de devolución: Beto Solís (5000) ₡3 500 y Ana Mora (0001) '
            '₡1 000. Devuelva a cada quien lo suyo o acuérdelo con la persona.');
      });

      test('anulada y sin cliente, también a cada uno lo que puso', () {
        expect(
            textoDeAviso(
                VentaQuedoAnulada(venta(
                    con: version(cliente: null, anulacion: anulada(t0 + 5000)),
                    abonos: deBetoYAna)),
                _clientes),
            endsWith('Había quedado sin cliente, y tiene abonos de varias personas. Pendiente de '
                'devolución: Beto Solís (5000) ₡3 500 y Ana Mora (0001) ₡1 000. Devuelva a cada '
                'quien lo suyo o acuérdelo con la persona.'));
      });

      test('con dos personas ajenas, en plural', () {
        expect(
            textoDeAviso(
                AbonoDeOtroCliente(venta(con: version(fiado: 10000), abonos: <RegistroDeAbono>[
                  abono(3000, id: 'a', cliente: 'beto', en: t0 + 1000),
                  abono(1000, id: 'b', cliente: 'carla', en: t0 + 2000),
                ])),
                _clientes),
            contains('a nombre de Ana Mora (0001), pero tiene abonos de otras personas. Abonaron: '));
      });

      test('dos abonos de la misma persona son una sola que abonó', () {
        expect(
            textoDeAviso(
                AbonoDeOtroCliente(venta(
                    con: version(fiado: 10000),
                    abonos: <RegistroDeAbono>[deBetoYAna.first, deBetoYAna.last])),
                _clientes),
            contains(' Abonó: Beto Solís (5000) ₡3 500. '));
      });

      test('y si la factura quedó sin cliente, lo dice', () {
        RegistroDeVenta sinCliente(List<RegistroDeAbono> abonos) =>
            venta(con: version(cliente: null), abonos: abonos);
        expect(
            textoDeAviso(
                SeCobroDeMas(sinCliente(deBetoYAna), porCorreccion: true), _clientes),
            contains('La factura quedó sin cliente, y tiene abonos de varias personas. Abonaron: '
                'Beto Solís (5000) ₡3 500 y Ana Mora (0001) ₡1 000.'));

        expect(
            textoDeAviso(
                SeCobroDeMas(sinCliente(<RegistroDeAbono>[deBetoYAna.first]), porCorreccion: true),
                _clientes),
            contains('₡3 000 a Beto Solís (5000), porque'));
      });

      test('si además se cobró de más y ya se sabía, el aviso no lo calla', () {
        expect(
            textoDeAviso(
                AbonoDeOtroCliente(venta(con: version(fiado: 1000), abonos: deBetoYAna)),
                _clientes),
            contains('En total se cobró de más: ₡3 500.'));
      });
    });

    test('cotización vendida dos veces, con los dos números', () {
      final CotizacionVendidaDeMas aviso = CotizacionVendidaDeMas(
        cotizacion(convertida: true),
        <RegistroDeVenta>[venta(cotizacion: 'cotizacion-1'), otraVenta(cotizacion: 'cotizacion-1')],
      );

      expect(
          textoDeAviso(aviso, _clientes),
          'La cotización C-0001 se vendió 2 veces: facturas F-0001 y F-5000. Quedaron todas. Si '
          'era un solo pedido, el propietario puede anular la que sobra.');
    });

    test('clientes que pueden ser la misma persona', () {
      final ClienteTalVezRepetido aviso = ClienteTalVezRepetido(
          cliente(), cliente(id: 'otra', codigo: 5000, nombre: 'Ana Mora R.'));

      expect(
          textoDeAviso(aviso, _clientes),
          'Ana Mora (0001) y Ana Mora R. (5000) pueden ser la misma persona. Quedaron como dos '
          'clientes. Si lo son, use uno solo de aquí en adelante y revise lo que debe cada uno.');
    });

    test('un cliente sin nombre a mano no rompe el texto', () {
      final SeCobroDeMas aviso = SeCobroDeMas(
        venta(con: version(fiado: 1000), abonos: <RegistroDeAbono>[abono(3000, id: 'a')]),
        porCorreccion: false,
      );

      expect(textoDeAviso(aviso, const <String, ClienteNombrado>{}),
          contains('₡2 000 a un cliente, porque'));
    });
  });

  group('los conflictos', () {
    test('cuántos, en singular y plural', () {
      expect(tituloDeConflictos(0), 'Sin conflictos.');
      expect(tituloDeConflictos(1), '1 conflicto, ya resuelto. Revise que haya quedado bien:');
      expect(tituloDeConflictos(3), '3 conflictos, ya resueltos. Revise que hayan quedado bien:');
    });

    test('una venta: gana lo más reciente', () {
      expect(
          textoDeConflicto(
              ConflictoDeVenta(gana: venta(), pierde: venta()), _clientes),
          'Factura F-0001: se cambió en los dos equipos. Quedó el cambio más reciente.');
    });

    test('una venta anulada: queda anulada, sea o no lo más reciente', () {
      expect(
          textoDeConflicto(
              ConflictoDeVenta(
                  gana: venta(con: version(anulacion: anulada(t0 + 5000))), pierde: venta()),
              _clientes),
          'Factura F-0001: se cambió en los dos equipos. Quedó anulada.');
    });

    test('un cliente: qué datos, sin copiarlos', () {
      String de(List<CampoDeCliente> campos) => textoDeConflicto(
          ConflictoDeCliente(id: 'ana', codigo: 1, campos: campos), _clientes);

      expect(de(<CampoDeCliente>[CampoDeCliente.correo]),
          'Cliente Ana Mora (0001): el correo era distinto en cada equipo. Quedó lo más reciente.');
      expect(
          de(CampoDeCliente.values),
          'Cliente Ana Mora (0001): el nombre, el WhatsApp y el correo eran distintos en cada '
          'equipo. Quedó lo más reciente.');
      expect(
          textoDeConflicto(
              const ConflictoDeCliente(
                  id: 'x', codigo: 7, campos: <CampoDeCliente>[CampoDeCliente.nombre]),
              _clientes),
          startsWith('Cliente 0007: el nombre'));
    });
  });

  test('los días cuyo cierre cambió, sin montos', () {
    expect(textoDeDias(const <DiaContable>[]), isEmpty);
    expect(textoDeDias(<DiaContable>[DiaContable.deTexto('2026-12-01')]),
        'Cambió el cierre de este día: 01/12/2026.');
    expect(
        textoDeDias(<DiaContable>[
          DiaContable.deTexto('2026-12-01'),
          DiaContable.deTexto('2026-12-02'),
        ]),
        'Cambió el cierre de estos días: 01/12/2026, 02/12/2026.');
  });

  group('los finales', () {
    const List<NumeroRepetido> repetidos = <NumeroRepetido>[
      NumeroRepetido(TipoDeRegistro.venta, 'F-0001'),
      NumeroRepetido(TipoDeRegistro.cotizacion, 'C-0002'),
      NumeroRepetido(TipoDeRegistro.cliente, '0003'),
    ];
    final Map<ResultadoDeSincronizacion, String> finales = <ResultadoDeSincronizacion, String>{
      _completa(): 'Listo: los dos equipos guardaron.',
      const GuardadoSinConfirmar(
        recibido: _nada,
        conflictos: <Conflicto>[],
        avisos: <AvisoDeFusion>[],
        diasQueCambian: <DiaContable>[],
        clientes: _clientes,
      ): 'Este equipo guardó, pero no se sabe si el otro guardó.\n'
          'Sincronice otra vez para completarlo. No se pierde ni se repite nada.',
      const GuardadoSoloAqui(
        recibido: _nada,
        conflictos: <Conflicto>[],
        avisos: <AvisoDeFusion>[],
        diasQueCambian: <DiaContable>[],
        clientes: _clientes,
      ): 'Este equipo guardó, pero el otro no pudo guardar.\n'
          'Sincronice otra vez para completarlo. No se pierde ni se repite nada.',
      const LoRecibidoIlegible(): 'No se pudo leer lo que mandó el otro equipo.\n'
          'En este equipo no cambió nada.\n'
          'Sincronice otra vez. Si vuelve a pasar, consulte.',
      const ElOtroNoPudoLeer(): 'El otro equipo no pudo leer lo que se le mandó.\n'
          'En este equipo no cambió nada.\n'
          'Sincronice otra vez. Si vuelve a pasar, consulte.',
      const HayNumerosRepetidos(repetidos):
          'Hay varios números repetidos, cada uno en dos registros distintos: factura F-0001, '
              'cotización C-0002, cliente 0003.\n'
              'En este equipo no cambió nada.\n'
              'No lo arregle por su cuenta: no borre ni anule nada, y consulte.',
      HayNumerosRepetidos(repetidos.sublist(0, 1)):
          'Hay dos registros distintos con el mismo número: factura F-0001.\n'
              'En este equipo no cambió nada.\n'
              'No lo arregle por su cuenta: no borre ni anule nada, y consulte.',
      const NoSeAproboAqui('La contraseña no es correcta'):
          'No se aprobó el otro equipo: la contraseña no es correcta.\n'
              'No se pasó nada, ni de este equipo ni del otro.\n'
              'Para intentarlo de nuevo, conéctelos otra vez con un código.',
      const ElOtroNoAprobo(): 'En el otro equipo no se aprobó éste.\n'
          'No se pasó nada, ni de este equipo ni del otro.\n'
          'La contraseña del propietario se escribe allá. Conéctelos otra vez con un código.',
      const ElOtroCancelo(): 'Se canceló en el otro equipo.\n'
          'En este equipo no cambió nada.\n'
          'Para intentarlo de nuevo, conéctelos otra vez con un código.',
      const NoQuedarianIguales(): 'No se guardó: los dos equipos no iban a quedar iguales.\n'
          'En este equipo no cambió nada.\n'
          'Sincronice otra vez. Si vuelve a pasar, consulte.',
      const CambioLoGuardado(elOtroGuardo: false):
          'Mientras se sincronizaba, alguien vendió, abonó o corrigió algo en este equipo.\n'
              'En este equipo no cambió nada por la sincronización.\n'
              'Sincronice otra vez.',
      const CambioLoGuardado(elOtroGuardo: true):
          'Mientras se sincronizaba, alguien vendió, abonó o corrigió algo en este equipo.\n'
              'En este equipo no cambió nada por la sincronización.\n'
              'El otro equipo sí guardó: sincronice otra vez para completarlo.',
      const ElOtroNoGuardo(): 'El otro equipo no pudo guardar.\n'
          'En este equipo no cambió nada.\n'
          'Sincronice otra vez. Si vuelve a pasar, consulte.',
      const SincronizacionCancelada(): 'Se canceló.\nEn este equipo no cambió nada.',
      const SeCortoLaSincronizacion(): 'Se cortó la conexión.\n'
          'En este equipo no cambió nada.\n'
          'Revise la Wi-Fi de los dos y sincronice otra vez.',
    };
    finales.forEach((ResultadoDeSincronizacion fin, String texto) {
      test('${fin.runtimeType} · «${texto.split('\n').first}»', () {
        expect(_final(fin), texto);
      });
    });

    test('la hora de cada equipo, la suya y no la de este, y cómo arreglarlo', () {
      final RelojesDistintos fin = RelojesDistintos(
        aqui: HoraDeEquipo(DateTime.utc(2026, 12, 23, 16, 5), const Duration(hours: -6)),
        alla: HoraDeEquipo(DateTime.utc(2026, 12, 23, 17, 30), const Duration(hours: -6)),
      );

      expect(
          _final(fin),
          'La hora de los dos equipos no coincide.\n'
          'Este equipo: 23/12/2026 10:05\n'
          'Computadora: 23/12/2026 11:30\n'
          'En este equipo no cambió nada.\n'
          'En los ajustes de cada equipo, active la fecha y la hora automáticas. Después '
          'sincronice otra vez.');
    });

    test('con zonas distintas, dice la zona de cada uno', () {
      final RelojesDistintos fin = RelojesDistintos(
        aqui: HoraDeEquipo(DateTime.utc(2026, 1, 2, 3, 4), const Duration(hours: -6)),
        alla: HoraDeEquipo(DateTime.utc(2026, 1, 2, 3, 4), const Duration(hours: 5, minutes: 30)),
      );

      expect(_final(fin), contains('Este equipo: 01/01/2026 21:04 (zona UTC-06:00)\n'));
      expect(_final(fin), contains('Computadora: 02/01/2026 08:34 (zona UTC+05:30)\n'));
      expect(_final(fin), contains('y la zona horaria automática'));
    });

    test('un fallo inesperado no afirma más de lo que se sabe', () {
      for (final PasoDeSincronizacion paso in PasoDeSincronizacion.values) {
        expect(
            textoDeFalloInesperado(paso),
            paso == PasoDeSincronizacion.confirmando || paso == PasoDeSincronizacion.copiando
                ? 'Algo falló al terminar. Este equipo ya había guardado. Sincronice otra vez '
                    'para completarlo.'
                : 'Algo falló y no se pudo sincronizar. En este equipo no cambió nada. '
                    'Sincronice otra vez; si vuelve a pasar, consulte.',
            reason: paso.name);
      }
    });
  });

  test('cada paso se dice en palabras simples', () {
    expect(<String>[for (final PasoDeSincronizacion p in PasoDeSincronizacion.values) textoDelPaso(p)],
        <String>[
          'Comprobando la hora de los dos equipos…',
          'Falta aprobar el otro equipo…',
          'Falta que el propietario apruebe este equipo en el otro, con su contraseña.',
          'Comparando lo que tiene cada uno…',
          'Enviando…',
          'Recibiendo…',
          'Comprobando que los dos vayan a quedar iguales…',
          'Guardando…',
          'Confirmando con el otro equipo…',
          'Guardando una copia en esta computadora…',
        ]);
  });

  group('la copia de la computadora', () {
    String todo(CopiaDeSincronizacion copia) => textoDelFinal(
          _completa().conCopia(copia),
          otroEquipo: 'Celular de Rafael',
        ).join(' ');

    test('dice que quedó', () {
      expect(todo(CopiaDeSincronizacion.guardada),
          contains('Quedó una copia de todo en esta computadora.'));
    });

    test('dice que no se pudo, y que lo sincronizado vale igual', () {
      expect(todo(CopiaDeSincronizacion.fallida),
          contains('No se pudo guardar la copia en esta computadora. Lo sincronizado vale igual.'));
    });

    test('en un teléfono no dice nada de copias', () {
      expect(todo(CopiaDeSincronizacion.noCorresponde), isNot(contains('copia')));
    });
  });
}
