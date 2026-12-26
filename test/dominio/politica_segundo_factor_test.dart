import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_segundo_factor.dart';

void main() {
  const PoliticaSegundoFactor politica = PoliticaSegundoFactor();

  group('exigen segundo factor', () {
    const Map<Accion, String> lasNueve = <Accion, String>{
      Accion.anularFactura: 'Altera totales ya consultados',
      Accion.editarFacturaEmitida: 'Altera el cierre de un día',
      Accion.consultarCierreYReportes:
          'Expone márgenes, deudas y el dinero del negocio',
      Accion.activarModoSoporte: 'Abre acceso a un tercero',
      Accion.restaurarRespaldo: 'Puede reemplazar toda la información',
      Accion.exportarRespaldo:
          'Es la base completa del negocio saliendo del equipo',
      Accion.administrarUsuarios:
          'Quien tome el teléfono desbloqueado podría hacerse un usuario',
      Accion.exportarVentas:
          'Los nombres y las deudas de los clientes salen del equipo sin proteger',
      Accion.aprobarEquipo: 'Entrega la base completa a un equipo que nadie vio antes',
    };

    for (final MapEntry<Accion, String> fila in lasNueve.entries) {
      test('${fila.key.name} — ${fila.value}', () {
        expect(politica.exige(fila.key), isTrue);
      });
    }

    test('son exactamente nueve, ni una más', () {
      final Set<Accion> exigen = Accion.values.where(politica.exige).toSet();
      expect(exigen, lasNueve.keys.toSet());
      expect(exigen.length, 9);
    });

    test('usuarios, respaldos y soporte no aceptan el factor del equipo', () {
      final Set<Accion> soloConContrasena = Accion.values
          .where((Accion a) => politica.exige(a) && !politica.aceptaElDelEquipo(a))
          .toSet();
      expect(soloConContrasena, <Accion>{
        Accion.administrarUsuarios,
        Accion.exportarRespaldo,
        Accion.restaurarRespaldo,
        Accion.activarModoSoporte,
        Accion.aprobarEquipo,
      });
    });

    test('cada una de las otras cuatro tiene su propio motivo para el diálogo del equipo', () {
      final Iterable<Accion> porElEquipo = lasNueve.keys.where(politica.aceptaElDelEquipo);
      expect(porElEquipo, hasLength(4));
      for (final Accion accion in porElEquipo) {
        expect(politica.motivoDe(accion), isNot('Confirme su identidad'),
            reason: 'Un mensaje genérico no dice qué se está por autorizar, y la persona '
                'tiene derecho a saberlo antes de poner el dedo.');
      }
    });
  });

  test('exportar las ventas acepta el factor del equipo y dice qué se autoriza', () {
    expect(politica.aceptaElDelEquipo(Accion.exportarVentas), isTrue);
    expect(politica.motivoDe(Accion.exportarVentas),
        'Confirme su identidad para exportar las ventas. Si prefiere la contraseña, cancele');
  });

  group('no exigen segundo factor — requisito', () {
    test('facturar y cotizar: es el uso diario', () {
      expect(politica.exige(Accion.emitirFacturaYCotizacion), isFalse);
    });

    test('administrar clientes: no mueve dinero', () {
      expect(politica.exige(Accion.administrarClientes), isFalse);
    });

    test('apagar el modo soporte: no abre nada', () {
      expect(politica.exige(Accion.apagarModoSoporte), isFalse);
    });

    test('aplicar descuentos y sincronizar tampoco', () {
      expect(politica.exige(Accion.aplicarDescuentos), isFalse);
      expect(politica.exige(Accion.sincronizarDispositivos), isFalse);
    });
  });

  group('la decisión y el par que se abrió', () {
    test('las dos mitades de «exportar y restaurar respaldos» exigen segundo factor', () {
      expect(politica.exige(Accion.restaurarRespaldo), isTrue);
      expect(politica.exige(Accion.exportarRespaldo), isTrue);
    });

    test('anular y editar también, que era el otro par abierto', () {
      expect(politica.exige(Accion.anularFactura), isTrue);
      expect(politica.exige(Accion.editarFacturaEmitida), isTrue);
    });
  });
}
