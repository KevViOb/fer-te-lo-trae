import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autorizacion.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';

/// Una fila de la matriz tal como está escrita en la sección 3.3.
class _Fila {
  const _Fila(this.filaDelDocumento, this.acciones, this.propietario, this.colaboradora,
      this.soporte);

  final String filaDelDocumento;
  final List<Accion> acciones;
  final bool propietario;
  final bool colaboradora;
  final bool soporte;
}

const List<_Fila> _matrizDelDocumento = <_Fila>[
  _Fila('Emitir factura y cotización', <Accion>[Accion.emitirFacturaYCotizacion],
      true, true, false),
  _Fila('Aplicar descuentos', <Accion>[Accion.aplicarDescuentos], true, true, false),
  _Fila('Administrar clientes', <Accion>[Accion.administrarClientes], true, true, false),

  _Fila('Registrar una venta fiada', <Accion>[Accion.registrarVentaFiada], true, true, false),
  _Fila('Registrar abonos', <Accion>[Accion.registrarAbonos], true, false, false),
  _Fila('Consultar cuentas por cobrar', <Accion>[Accion.consultarCuentasPorCobrar],
      true, false, false),

  _Fila('Consultar lo que compró un cliente', <Accion>[Accion.consultarHistorialDeCliente],
      true, false, false),
  _Fila('Consultar cierre de caja y reportes', <Accion>[Accion.consultarCierreYReportes],
      true, false, false),

  _Fila('Exportar las ventas', <Accion>[Accion.exportarVentas], true, false, false),

  _Fila('Consultar las facturas emitidas', <Accion>[Accion.consultarFacturas],
      true, true, false),

  _Fila('Consultar las cotizaciones entregadas', <Accion>[Accion.consultarCotizaciones],
      true, true, false),
  _Fila('Anular una factura', <Accion>[Accion.anularFactura], true, false, false),
  _Fila('Editar una factura emitida', <Accion>[Accion.editarFacturaEmitida],
      true, false, false),
  _Fila('Consultar la bitácora', <Accion>[Accion.consultarBitacora], true, false, true),
  _Fila('Sincronizar dispositivos', <Accion>[Accion.sincronizarDispositivos],
      true, true, false),

  _Fila('Aprobar un equipo nuevo', <Accion>[Accion.aprobarEquipo], true, true, false),

  _Fila('Exportar un respaldo', <Accion>[Accion.exportarRespaldo], true, false, false),
  _Fila('Restaurar un respaldo', <Accion>[Accion.restaurarRespaldo], true, false, false),
  _Fila('Activar el modo soporte', <Accion>[Accion.activarModoSoporte], true, false, false),
  _Fila('Apagar el modo soporte', <Accion>[Accion.apagarModoSoporte], true, false, false),

  _Fila('Administrar los usuarios', <Accion>[Accion.administrarUsuarios], true, false, false),
  _Fila('Diagnosticar', <Accion>[Accion.diagnosticar], false, false, true),
];

void main() {
  const Autorizacion autorizacion = Autorizacion();

  group('matriz de autorización', () {
    for (final _Fila fila in _matrizDelDocumento) {
      for (final Accion accion in fila.acciones) {
        for (final MapEntry<Rol, bool> celda in <Rol, bool>{
          Rol.propietario: fila.propietario,
          Rol.colaboradora: fila.colaboradora,
          Rol.soporte: fila.soporte,
        }.entries) {
          test('«${fila.filaDelDocumento}» · ${celda.key.name} · ${accion.name}', () {
            expect(
              autorizacion.puede(celda.key, accion),
              celda.value,
              reason: 'La celda de la sección 3.3 dice ${celda.value ? 'Sí' : 'No'}.',
            );
          });
        }
      }
    }

    test('la matriz cubre las veintidós acciones, sin ninguna sin definir', () {
      final Set<Accion> declaradas = <Accion>{
        for (final _Fila f in _matrizDelDocumento) ...f.acciones,
      };
      expect(declaradas, Accion.values.toSet(),
          reason: 'Una acción sin fila en la matriz es una acción sin política de acceso.');

      expect(Accion.values.length, 22);
    });
  });

  group('el propietario no puede todo', () {
    test('diagnosticar es de soporte, no del propietario', () {
      expect(autorizacion.puede(Rol.propietario, Accion.diagnosticar), isFalse,
          reason: 'Corrige el criterio de aceptación original de la ficha, que decía «tengo acceso a todas '
              'las funciones».');
    });
  });

  group('mínimo privilegio del desarrollador', () {
    test('soporte no puede emitir, anular ni editar facturas', () {
      for (final Accion accion in <Accion>[
        Accion.emitirFacturaYCotizacion,
        Accion.anularFactura,
        Accion.editarFacturaEmitida,
      ]) {
        expect(autorizacion.puede(Rol.soporte, accion), isFalse);
      }
    });

    test('soporte solo puede diagnosticar y leer la bitácora', () {
      expect(
        Accion.values.where((Accion accion) => autorizacion.puede(Rol.soporte, accion)),
        unorderedEquals(<Accion>[Accion.diagnosticar, Accion.consultarBitacora]),
      );
    });
  });
}
