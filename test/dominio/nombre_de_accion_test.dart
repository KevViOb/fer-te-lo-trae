import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/dominio/valor/texto_plegado.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/nombre_de_accion.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

/// El nombre del código, como palabra suelta.
bool _nombraElCodigo(String texto) => Accion.values
    .any((Accion accion) => RegExp('\\b${accion.name}\\b').hasMatch(texto));

void main() {
  test('cada acción tiene su nombre en español', () {
    for (final Accion accion in Accion.values) {
      expect(nombreDeAccion(accion), contains(' '), reason: accion.name);
      expect(_nombraElCodigo(nombreDeAccion(accion)), isFalse, reason: accion.name);
    }
    expect(Accion.values.map(nombreDeAccion).toSet(), hasLength(Accion.values.length));
  });

  test('cada nombre habla de su acción', () {
    const Map<String, List<String>> dicho = <String, List<String>>{
      'consultar': <String>['ver', 'consultar'], 'editar': <String>['corregir'],
      'exportar': <String>['exportar', 'sacar'], 'cuentas': <String>['debe'],
      'cobrar': <String>['debe'], 'bitacora': <String>['quien hizo'],
      'historial': <String>['compro'], 'dispositivos': <String>['equipos'],
      'emitida': <String>[''], 'respaldo': <String>['respaldo', 'equipo'],
    };
    for (final Accion accion in Accion.values) {
      for (final RegExpMatch m in RegExp('[A-Z]?[a-z]+|[A-Z]').allMatches(accion.name)) {
        final String palabra = m.group(0)!.toLowerCase();
        if (<String>{'y', 'de', 'por'}.contains(palabra)) {
          continue;
        }
        final List<String> raices = dicho[palabra] ??
            <String>[palabra.substring(0, palabra.length < 5 ? palabra.length : 5)];
        expect(raices.any(plegado(nombreDeAccion(accion)).contains), isTrue,
            reason: '${accion.name}: $palabra');
      }
    }
  });

  test('el permiso de restaurar cubre también marcar el equipo y ajustar la numeración', () {
    expect(nombreDeAccion(Accion.restaurarRespaldo), 'restaurar o poner al día este equipo');
  });

  test('el rechazo por rol asienta el nombre en español', () async {
    final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
    final ControlDeAcceso control = ControlDeAcceso(
      repositorioUsuarios: RepositorioUsuariosEnMemoria(),
      segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.negado),
      bitacora: bitacora,
      reloj: RelojFijo(DateTime.utc(2026, 12, 24)),
      identificadores: GeneradorEnSecuencia(),
      autenticacion: Autenticacion(DerivadorFalso()),
    );

    await control.rechazoPorRol(
      const Sesion(idUsuario: 'f', nombre: 'gabriela', rol: Rol.colaboradora),
      Accion.consultarCierreYReportes,
    );

    expect(
      bitacora.asientos.single.detalle,
      'El rol colaboradora no puede ${nombreDeAccion(Accion.consultarCierreYReportes)}',
    );
    expect(_nombraElCodigo(bitacora.asientos.single.detalle), isFalse);
  });
}
