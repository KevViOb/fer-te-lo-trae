import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/aplicar_descuento.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _cuando = DateTime.utc(2026, 8, 28, 10, 0);

const Sesion _rafael = Sesion(
  idUsuario: 'id-rafael',
  nombre: 'rafael',
  rol: Rol.propietario,
);

const Sesion _gabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

const Sesion _soporte = Sesion(
  idUsuario: 'id-soporte',
  nombre: 'soporte',
  rol: Rol.soporte,
);

Future<Permiso> _permiso(Sesion sesion, Accion accion) async => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_cuando),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion);

BorradorDeFactura _conUnaLinea({int precio = 30000, int cantidad = 1}) {
  final BorradorDeFactura borrador = BorradorDeFactura();
  borrador.agregar(
    LineaProducto(
      id: 'id-linea',
      orden: 0,
      descripcion: 'Tenis',
      cantidad: cantidad,
      precioUnitario: Colones.de(precio),
      descuento: const SinDescuento(),
    ),
  );
  return borrador;
}

void main() {
  const AplicarDescuento caso = AplicarDescuento();

  group('el descuento llega a la línea', () {
    test('un monto fijo baja el subtotal del borrador', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple permiso =
          await _permiso(_rafael, Accion.aplicarDescuentos) as PermisoSimple;

      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 1,
        descuento: DescuentoMonto(5000),
      );

      expect(borrador.lineas.single.subtotal, Colones.de(25000));
      expect(borrador.total, Colones.de(25000));
    });

    test('un porcentaje también, y sobre el precio bruto', () async {
      final BorradorDeFactura borrador = _conUnaLinea(precio: 10000, cantidad: 3);
      final PermisoSimple permiso =
          await _permiso(_rafael, Accion.aplicarDescuentos) as PermisoSimple;

      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 1,
        descuento: DescuentoPorcentaje(10),
      );

      expect(borrador.lineas.single.montoDescuento, Colones.de(3000));
      expect(borrador.total, Colones.de(27000));
    });

    test('cambiar de tipo reemplaza, no acumula', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple permiso =
          await _permiso(_rafael, Accion.aplicarDescuentos) as PermisoSimple;

      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 1,
        descuento: DescuentoMonto(5000),
      );
      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 1,
        descuento: DescuentoPorcentaje(10),
      );

      expect(borrador.total, Colones.de(27000));
      expect(borrador.lineas.single.descuento, DescuentoPorcentaje(10));
    });

    test('quitarlo devuelve la línea a su precio bruto', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple permiso =
          await _permiso(_rafael, Accion.aplicarDescuentos) as PermisoSimple;

      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 1,
        descuento: DescuentoMonto(5000),
      );

      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 1,
        descuento: const SinDescuento(),
      );

      expect(borrador.total, Colones.de(30000));
      expect(borrador.lineas.single.descuento, const SinDescuento());
    });

    test('un orden que no existe no es un error', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple permiso =
          await _permiso(_rafael, Accion.aplicarDescuentos) as PermisoSimple;

      caso.ejecutar(
        permiso: permiso,
        idUsuario: _rafael.idUsuario,
        borrador: borrador,
        orden: 99,
        descuento: DescuentoMonto(5000),
      );

      expect(borrador.total, Colones.de(30000));
    });
  });

  group('la autorización', () {
    test('la colaboradora también puede descontar', () async {
      final Permiso permiso = await _permiso(_gabriela, Accion.aplicarDescuentos);

      expect(permiso, isA<PermisoSimple>());
    });

    test('a soporte se le niega', () async {
      final Permiso permiso = await _permiso(_soporte, Accion.aplicarDescuentos);

      expect(permiso, isA<Denegado>());
    });

    test('un permiso de otra puerta no sirve acá', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple deOtraPuerta =
          await _permiso(_rafael, Accion.emitirFacturaYCotizacion) as PermisoSimple;

      expect(
        () => caso.ejecutar(
          permiso: deOtraPuerta,
          idUsuario: _rafael.idUsuario,
          borrador: borrador,
          orden: 1,
          descuento: DescuentoMonto(5000),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
      expect(borrador.total, Colones.de(30000), reason: 'no puede haber quedado el efecto');
    });

    test('el permiso de otra persona tampoco', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple deRafael =
          await _permiso(_rafael, Accion.aplicarDescuentos) as PermisoSimple;

      expect(
        () => caso.ejecutar(
          permiso: deRafael,
          idUsuario: _gabriela.idUsuario,
          borrador: borrador,
          orden: 1,
          descuento: DescuentoMonto(5000),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('quitar también exige el permiso', () async {
      final BorradorDeFactura borrador = _conUnaLinea();
      final PermisoSimple deOtraPuerta =
          await _permiso(_rafael, Accion.emitirFacturaYCotizacion) as PermisoSimple;

      expect(
        () => caso.ejecutar(
          permiso: deOtraPuerta,
          idUsuario: _rafael.idUsuario,
          borrador: borrador,
          orden: 1,
          descuento: const SinDescuento(),
        ),
        throwsA(isA<PermisoInvalido>()),
      );
    });
  });
}
