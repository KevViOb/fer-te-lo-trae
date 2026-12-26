import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/ajustar_numeracion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/secuencia_de_documentos.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/politica_contrasena.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';
import 'package:fertelotrae/nucleo/seguridad/usuario.dart';

import '../aplicacion/dobles.dart';
import 'equipo_sqlite.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late EquipoSqlite equipo;
  late AjustarNumeracion caso;
  late PermisoSensible permiso;

  const String id = 'id-rafael';
  const SerieDeNumeracion f = SerieDeNumeracion.facturas;

  Future<PermisoSensible> permisoDe(Accion accion) async {
    final List<int> hash = await DerivadorFalso().derivar(
        contrasena: 'clave', sal: <int>[1], parametros: PoliticaContrasena.vigentes);
    return await ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(<Usuario>[
        Usuario(
          id: id,
          nombre: 'rafael',
          rol: Rol.propietario,
          credencial: Credencial(
              parametros: PoliticaContrasena.vigentes, sal: <int>[1], hash: hash),
        ),
      ]),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
      bitacora: BitacoraEnMemoria(),
      reloj: equipo.reloj,
      identificadores: equipo.ids,
      autenticacion: Autenticacion(DerivadorFalso()),
    ).autorizar(const Sesion(idUsuario: id, nombre: 'rafael', rol: Rol.propietario), accion,
        pedirContrasenaDelPropietario: () async => 'clave') as PermisoSensible;
  }

  setUp(() async {
    equipo = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    caso = AjustarNumeracion(
      dispositivos: RepositorioDispositivoSqlite(equipo.db),
      secuencias: SecuenciaDeDocumentosSqlite(equipo.db),
      ejecutor: EjecutorDeTransacciones(MotorTransaccionalSqlite(equipo.db)),
      bitacora: BitacoraSqlite(equipo.db),
      reloj: equipo.reloj,
      identificadores: equipo.ids,
    );
    permiso = await permisoDe(Accion.restaurarRespaldo);
  });

  Future<ResultadoDeAjuste> ajustar(int numero, {bool confirmado = false}) => caso.ejecutar(
      permiso: permiso, idUsuario: id, serie: f, numero: numero, confirmado: confirmado);

  Future<List<Object?>> asientos() async => (await equipo.db.query('bitacora',
          where: "tipo = 'respaldo.numeracion_ajustada'"))
      .map((Map<String, Object?> fila) => fila['detalle'])
      .toList();

  test('pone el último, solo en su serie, y queda asentado', () async {
    expect(await ajustar(8050), isA<NumeroAjustado>());

    expect(await equipo.ultimo('factura'), 8050);
    expect(await equipo.ultimo('cotizacion'), 7999);
    expect(await asientos(), <Object?>['Se puso F-8050 como último número entregado']);
  });

  test('más de cien de salto pide confirmar y no cambia nada', () async {
    final ResultadoDeAjuste r = await ajustar(8100);

    expect((r as HayQueConfirmar).salto, 101);
    expect(await equipo.ultimo('factura'), 7999);
    expect(await asientos(), isEmpty);

    expect(await ajustar(8099), isA<NumeroAjustado>());
    expect(await ajustar(8300, confirmado: true), isA<NumeroAjustado>());
    expect(await equipo.ultimo('factura'), 8300);
  });

  test('nunca hacia atrás', () async {
    await ajustar(8050);

    final ResultadoDeAjuste r = await ajustar(8049, confirmado: true);

    expect((r as NumeroYaEntregado).ultimo, 8050);
    expect((await ajustar(8050)), isA<NumeroYaEntregado>());
    expect(await equipo.ultimo('factura'), 8050);
    expect(await asientos(), hasLength(1));
  });

  test('con el tramo agotado no hay nada que adelantar', () async {
    await ajustar(9999, confirmado: true);

    expect((await ajustar(9999) as NumeroYaEntregado).ultimo, 9999);
  });

  test('fuera del tramo de este equipo se rechaza, por arriba y por abajo', () async {
    for (final int numero in <int>[1, 7999, 10000]) {
      await expectLater(ajustar(numero, confirmado: true),
          throwsA(isA<NumeroFueraDelTramo>()), reason: '$numero');
    }
    expect(await equipo.ultimo('factura'), 7999);
  });

  test('con el permiso de otra acción no toca nada', () async {
    permiso = await permisoDe(Accion.exportarRespaldo);

    await expectLater(ajustar(8010), throwsA(isA<PermisoInvalido>()));
    expect(await equipo.ultimo('factura'), 7999);
  });
}
