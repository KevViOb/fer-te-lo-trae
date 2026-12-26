import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/transporte_por_red_local.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/trabajo_en_otro_hilo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/conectar_con_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/esperar_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/presentar_equipos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../../aplicacion/dobles.dart';
import '../../aplicacion/emparejamiento_de_prueba.dart';
import '../../aplicacion/sincronizacion/datos_de_dos_equipos.dart';
import '../../aplicacion/sincronizacion/equipos_que_sincronizan.dart';
import 'red_de_prueba.dart';

void main() {
  test('dos equipos se emparejan y se pasan megabytes, más de 32 mensajes por lado', () async {
    final int puerto = await puertoLibre();
    final PermisoSimple deRafael =
        await permisoSimpleDe(PersonaDelNegocio.propietario) as PermisoSimple;
    final Lado pc = Lado(
      EquipoDelNegocio.computadora,
      <Registro>[...deLaComputadora(), ...bitacoraGrande('pc', cuantos: 3000, cada: 300)],
      aparte: const TrabajoEnOtroHilo(),
      huella: const HuellaBarata(),
    );
    final Lado celular = Lado(
      EquipoDelNegocio.celularGabriela,
      <Registro>[...delCelular(), ...bitacoraGrande('cel', cuantos: 3000, cada: 300)],
      aparte: const TrabajoEnOtroHilo(),
      huella: const HuellaBarata(),
    );

    (EsperarEquipo, ConectarConEquipo) emparejar(Lado lado, String propia) {
      final PresentarEquipos presentar = PresentarEquipos(
        dispositivos: DispositivoEnMemoria(
            Dispositivo.recienInstalado(id: 'instalacion-${lado.cual.name}', equipo: lado.cual)),
        bitacora: BitacoraEnMemoria(),
        reloj: lado.reloj,
        identificadores: GeneradorEnSecuencia(),
        versionDeLaBase: 19,
      );
      final TransportePorRedLocal red = transporte(propia,
          puerto: puerto, pregunta: const <String>[equipoA], derivador: DerivadorPbkdf2());
      return (
        EsperarEquipo(
            transporte: red,
            presentar: presentar,
            reloj: lado.reloj,
            generarAzar: azarDePrueba(31)),
        ConectarConEquipo(transporte: red, presentar: presentar),
      );
    }

    final EsperaDeEquipo espera = emparejar(pc, equipoA).$1.ejecutar(
        permiso: deRafael, idUsuario: PersonaDelNegocio.propietario.id, nombre: 'Rafael');
    addTearDown(espera.cerrar);
    expect(await espera.lista, isTrue);
    final Intermediario medio = await Intermediario.abrir(equipoA, puerto);
    addTearDown(medio.cerrar);
    final IntentoDeConexion intento = emparejar(celular, equipoB).$2.ejecutar(
          permiso: deRafael,
          idUsuario: PersonaDelNegocio.propietario.id,
          nombre: 'Gabriela',
          codigo: espera.codigo!.presentado,
          direccion: '${medio.direccionDelIntermediario}',
        );
    addTearDown(intento.cerrar);
    final EquiposConectados enElCelular = await intento.resultado as EquiposConectados;
    final EquiposConectados enLaPc = await espera.resultado as EquiposConectados;

    final SincronizacionEnCurso delCel = celular.caso.ejecutar(
        permiso: deRafael,
        idUsuario: PersonaDelNegocio.propietario.id,
        canal: enElCelular.canal,
        otro: enElCelular.otro,
        empiezo: true,
        aprobar: celular.aprobar);
    final SincronizacionEnCurso deLaPc = pc.caso.ejecutar(
        permiso: deRafael,
        idUsuario: PersonaDelNegocio.propietario.id,
        canal: enLaPc.canal,
        otro: enLaPc.otro,
        empiezo: false,
        aprobar: pc.aprobar);

    final SincronizacionCompleta a = await delCel.resultado as SincronizacionCompleta;

    await intento.cerrar();
    expect(await deLaPc.resultado, isA<SincronizacionCompleta>());
    expect(a.recibido.bitacora, 11);
    expect(pc.almacen.huella, celular.almacen.huella);
    expect(medio.capturado.length, greaterThan(6000000));
    final String viajo = latin1.decode(medio.capturado.toBytes());
    for (final String prohibido in <String>['Ana Mora', 'Camisa', 'tipoDeAsiento']) {
      expect(viajo.contains(prohibido), isFalse, reason: prohibido);
    }
  }, timeout: const Timeout(Duration(seconds: 90)));
}
