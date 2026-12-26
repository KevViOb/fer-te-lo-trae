/// La aplicación compuesta como en un equipo, para tocarle los botones.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/aplicacion_fer_te_lo_trae.dart';
import 'package:fertelotrae/adaptadores/entrada/dependencias.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/apertura_de_la_base.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/composicion/arranque.dart';
import 'package:fertelotrae/composicion/componer.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import 'base_sembrada.dart';

const String claveDePrueba = 'contrasena-de-prueba-1';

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

/// La aplicación, sobre una base de verdad en una carpeta que se borra.
class AplicacionArmada {
  AplicacionArmada(this.t);

  final WidgetTester t;
  late Database db;
  late Dependencias d;
  late ArranqueFerTeLoTrae arranque;

  /// La base trabaja fuera del reloj falso.
  Future<void> real() async {
    for (int i = 0; i < 500; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 6)));
      await t.pump(const Duration(milliseconds: 20));
      if (i > 40 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        return;
      }
    }
  }

  Future<void> armar({bool conGabriela = false}) async {
    final Directory carpeta = carpetaTemporal();
    await t.runAsync(() async {
      arranque = componerArranque(
          carpeta: carpeta, fabrica: databaseFactoryFfi, derivador: const _Barato());
      db = ((await arranque.abrir()) as BaseAbierta).db;
      addTearDown(() async => db.close());
      d = await arranque.componer(db);

      await d.registrarDispositivo.ejecutar(EquipoDelNegocio.celularRafael);
      await d.crearPropietario.ejecutar(
          nombre: 'rafael',
          contrasena: claveDePrueba,
          recuperacion: await d.prepararRecuperacion.ejecutar());
      if (conGabriela) {
        final Sesion rafael = ((await d.iniciarSesion.ejecutar(nombre: 'rafael', contrasena: claveDePrueba))
                as SesionIniciada)
            .sesion;
        await d.crearColaboradora.ejecutar(
          permiso: await d.controlDeAcceso.autorizar(rafael, Accion.administrarUsuarios,
              pedirContrasenaDelPropietario: () async => claveDePrueba) as PermisoSensible,
          idUsuario: rafael.idUsuario,
          nombre: 'gabriela',
          contrasena: claveDePrueba,
        );
      }
      d = await arranque.componer(db);
    });
    await t.pumpWidget(AplicacionFerTeLoTrae(d));
    await real();
  }

  Future<void> tocarEn(Finder donde) async {
    await t.ensureVisible(donde);
    await t.pump();
    await t.tap(donde);
    await real();
  }

  Future<void> tocar(String texto) async {
    expect(find.text(texto), findsOneWidget, reason: texto);
    await tocarEn(find.text(texto));
  }

  Future<void> ingresar([String nombre = 'rafael']) async {
    await t.enterText(find.byType(TextField).first, nombre);
    await t.enterText(find.byType(TextField).last, claveDePrueba);
    await tocar('Entrar');
  }

  Future<void> menu() => tocarEn(find.byKey(const Key('menu-de-la-persona')));

  Future<void> salir() async {
    await menu();
    await tocar('Cerrar sesión');
  }

  Future<void> cerrar() => t.pumpWidget(const SizedBox());

  Future<void> romper(String tabla) =>
      t.runAsync(() => db.execute('ALTER TABLE $tabla RENAME TO ${tabla}_aparte'));

  Future<void> reponer(String tabla) =>
      t.runAsync(() => db.execute('ALTER TABLE ${tabla}_aparte RENAME TO $tabla'));
}

void ventanaChica(WidgetTester t) {
  t.view.physicalSize = const Size(320, 568);
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> letrasDeVerdad(WidgetTester t) async {
  await t.runAsync(() async {
    final FontLoader carga = FontLoader('Noto Sans');
    for (final String peso in <String>['Regular', 'Bold']) {
      carga.addFont(File('assets/tipografias/NotoSans-$peso.ttf')
          .readAsBytes()
          .then((Uint8List bytes) => ByteData.view(bytes.buffer)));
    }
    await carga.load();
  });
}
