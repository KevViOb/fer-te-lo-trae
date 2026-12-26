import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'dobles.dart';

final DateTime _ahora = DateTime.utc(2026, 8, 24, 15, 0);

const Sesion _gabriela = Sesion(
  idUsuario: 'id-gabriela',
  nombre: 'gabriela',
  rol: Rol.colaboradora,
);

const Sesion _rafael = Sesion(
  idUsuario: 'id-rafael',
  nombre: 'rafael',
  rol: Rol.propietario,
);

Future<Permiso> _autorizar(Sesion sesion, Accion accion) => ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: RelojFijo(_ahora),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(sesion, accion);

void main() {
  group('PermisoSimple sabe para qué y para quién se otorgó', () {
    test('con la acción y la persona correctas, no lanza', () async {
      final PermisoSimple permiso =
          await _autorizar(_gabriela, Accion.administrarClientes) as PermisoSimple;

      expect(
        () => permiso.exigirPara(Accion.administrarClientes, 'id-gabriela'),
        returnsNormally,
      );
    });

    test('un permiso de otra acción se rechaza', () async {
      final PermisoSimple permiso =
          await _autorizar(_gabriela, Accion.administrarClientes) as PermisoSimple;

      expect(
        () => permiso.exigirPara(Accion.emitirFacturaYCotizacion, 'id-gabriela'),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('un permiso de otra persona se rechaza', () async {
      final PermisoSimple permiso =
          await _autorizar(_gabriela, Accion.administrarClientes) as PermisoSimple;

      expect(
        () => permiso.exigirPara(Accion.administrarClientes, 'id-rafael'),
        throwsA(isA<PermisoInvalido>()),
      );
    });

    test('el permiso de administrar clientes no abre las cuentas por cobrar', () async {
      final PermisoSimple deClientes =
          await _autorizar(_gabriela, Accion.administrarClientes) as PermisoSimple;

      expect(
        () => deClientes.exigirPara(Accion.consultarCuentasPorCobrar, 'id-gabriela'),
        throwsA(isA<PermisoInvalido>()),
        reason: 'Consultar cuentas por cobrar es solo del propietario. Si el permiso de una '
            'puerta sirve para la otra, la matriz deja de valer una vez que el permiso está '
            'en la mano.',
      );
    });

    test('el mensaje dice qué se otorgó y qué se intentó', () async {
      final PermisoSimple permiso =
          await _autorizar(_rafael, Accion.administrarClientes) as PermisoSimple;

      try {
        permiso.exigirPara(Accion.sincronizarDispositivos, 'id-rafael');
        fail('Debió rechazar el permiso');
      } on PermisoInvalido catch (error) {
        expect(error.mensaje, contains('administrarClientes'));
        expect(error.mensaje, contains('sincronizarDispositivos'));
      }
    });
  });

  group('lo que la historia ya garantizaba sigue igual', () {
    test('el permiso sensible conserva su verificación', () async {
      final PermisoSensible permiso =
          await _autorizar(_rafael, Accion.anularFactura) as PermisoSensible;

      expect(() => permiso.exigirPara(Accion.anularFactura, 'id-rafael'), returnsNormally);
      expect(() => permiso.exigirPara(Accion.exportarRespaldo, 'id-rafael'),
          throwsA(isA<PermisoInvalido>()));
    });
  });
}
