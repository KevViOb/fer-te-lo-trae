@Timeout(Duration(seconds: 60))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/dependencias.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/apertura_de_la_base.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/composicion/arranque.dart';
import 'package:fertelotrae/composicion/componer.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'base_sembrada.dart';

const String _clave = 'contrasena-de-prueba-1';

/// El de verdad, con dos vueltas.
class _Barato implements DerivadorDeClave {
  const _Barato();

  @override
  Future<List<int>> derivar({
    required String contrasena,
    required List<int> sal,
    required ParametrosDeDerivacion parametros,
  }) =>
      const DerivadorPbkdf2().derivar(
        contrasena: contrasena,
        sal: sal,
        parametros: ParametrosDeDerivacion(algoritmo: parametros.algoritmo, iteraciones: 2),
      );
}

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late Dependencias d;
  late Sesion rafael;

  setUp(() async {
    final Directory carpeta = carpetaTemporal();
    final ArranqueFerTeLoTrae arranque = componerArranque(
      carpeta: carpeta,
      fabrica: databaseFactoryFfi,
      derivador: const _Barato(),
    );
    db = ((await arranque.abrir()) as BaseAbierta).db;
    addTearDown(db.close);
    d = await arranque.componer(db);
    await d.registrarDispositivo.ejecutar(EquipoDelNegocio.computadora);
    await d.crearPropietario.ejecutar(
      nombre: 'rafael',
      contrasena: _clave,
      recuperacion: await d.prepararRecuperacion.ejecutar(),
    );
    rafael = ((await d.iniciarSesion.ejecutar(nombre: 'rafael', contrasena: _clave))
            as SesionIniciada)
        .sesion;
  });

  Future<PermisoConcedido> permiso(Sesion sesion, Accion accion) async =>
      await d.controlDeAcceso.autorizar(sesion, accion,
          pedirContrasenaDelPropietario: () async => _clave) as PermisoConcedido;

  Future<SoporteActivado> activar() async => d.activarSoporte.ejecutar(
        permiso: await permiso(rafael, Accion.activarModoSoporte) as PermisoSensible,
        idUsuario: rafael.idUsuario,
      );

  Future<Sesion> entrar(SoporteActivado activado) async =>
      ((await d.entrarComoSoporte.ejecutar(activado.codigo.presentado)) as EntroSoporte).sesion;

  test('activar dos veces da dos códigos, y el primero deja de servir', () async {
    final SoporteActivado primero = await activar();
    final SoporteActivado segundo = await activar();

    expect(segundo.codigo.presentado, isNot(primero.codigo.presentado));
    expect(await d.entrarComoSoporte.ejecutar(primero.codigo.presentado), isA<CodigoIncorrecto>());
    await entrar(segundo);
  });

  test('entra, lo mira todo, y al activarlo otra vez o apagarlo se le corta todo', () async {
    final Periodo hoy = Periodo.dia(DiaContable.delCalendario(DateTime.now()));
    for (final Future<void> Function() terminar in <Future<void> Function()>[
      () async => activar(),
      () async => d.apagarSoporte.ejecutar(
          permiso: await permiso(rafael, Accion.apagarModoSoporte), idUsuario: rafael.idUsuario),
    ]) {
      final Sesion soporte = await entrar(await activar());
      final PermisoConcedido diagnosticar = await permiso(soporte, Accion.diagnosticar);
      final PermisoConcedido consultar = await permiso(soporte, Accion.consultarBitacora);
      final List<Future<Object?> Function()> loSuyo = <Future<Object?> Function()>[
        () => d.consultarDiagnostico.ejecutar(permiso: diagnosticar, idUsuario: soporte.idUsuario),
        () => d.consultarBitacora.ejecutar(consultar, soporte.idUsuario, hoy, soloCambios: true),
      ];
      for (final Future<Object?> Function() mirar in loSuyo) {
        expect(await mirar(), isNotNull);
      }

      await terminar();

      for (final Future<Object?> Function() mirar in loSuyo) {
        await expectLater(mirar(), throwsA(isA<SoporteTerminado>()));
      }
    }
  });
}
