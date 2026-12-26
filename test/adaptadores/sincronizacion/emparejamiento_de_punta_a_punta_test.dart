import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/salida/sincronizacion/transporte_por_red_local.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/conectar_con_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/esperar_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/presentar_equipos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/comprobar_pareja.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import '../../aplicacion/dobles.dart';
import '../../aplicacion/emparejamiento_de_prueba.dart';
import '../../aplicacion/equipo_de_prueba.dart';
import 'red_de_prueba.dart';

class _Equipo {
  _Equipo(this.propia, EquipoDelNegocio cual,
      {required int puerto, String? id, DerivadorDeClave? derivador}) {
    final RelojFijo reloj = RelojFijo(momentoDePrueba);
    final PresentarEquipos presentar = PresentarEquipos(
      dispositivos: DispositivoEnMemoria(
          Dispositivo.recienInstalado(id: id ?? 'instalacion-${cual.name}', equipo: cual)),
      bitacora: bitacora,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
      versionDeLaBase: 15,
    );
    final TransportePorRedLocal transporteReal = transporte(propia,
        puerto: puerto, pregunta: const <String>[equipoA], derivador: derivador);
    esperar = EsperarEquipo(
      transporte: transporteReal,
      presentar: presentar,
      reloj: reloj,
      generarAzar: azarDePrueba(31),
    );
    conectar = ConectarConEquipo(transporte: transporteReal, presentar: presentar);
  }

  final String propia;
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  late final EsperarEquipo esperar;
  late final ConectarConEquipo conectar;

  List<String> get asentado =>
      bitacora.asientos.map((AsientoBitacora asiento) => asiento.tipo).toList();
}

void main() {
  late int puerto;
  late PermisoSimple deRafael;
  late PermisoSimple deGabriela;

  setUp(() async {
    puerto = await puertoLibre();
    deRafael = await permisoSimpleDe(PersonaDelNegocio.propietario) as PermisoSimple;
    deGabriela = await permisoSimpleDe(PersonaDelNegocio.colaboradora) as PermisoSimple;
  });

  Future<EsperaDeEquipo> esperarEn(_Equipo equipo) async {
    final EsperaDeEquipo espera = equipo.esperar.ejecutar(
        permiso: deRafael, idUsuario: PersonaDelNegocio.propietario.id, nombre: 'Rafael');
    addTearDown(espera.cerrar);
    expect(await espera.lista, isTrue);
    return espera;
  }

  IntentoDeConexion conectarDesde(_Equipo equipo, String codigo, [String? direccion]) {
    final IntentoDeConexion intento = equipo.conectar.ejecutar(
      permiso: deGabriela,
      idUsuario: PersonaDelNegocio.colaboradora.id,
      nombre: 'Gabriela',
      codigo: codigo,
      direccion: direccion,
    );
    addTearDown(intento.cerrar);
    return intento;
  }

  Future<void> puertoCerrado() async => expectLater(
      Socket.connect(equipoA, puerto), throwsA(isA<SocketException>()),
      reason: 'El puerto quedó abierto.');

  test('se conectan, se presentan, y quien mira la red no se entera de nada', () async {
    final _Equipo pc = _Equipo(equipoA, EquipoDelNegocio.computadora,
        puerto: puerto, derivador: DerivadorPbkdf2());
    final _Equipo celular = _Equipo(equipoB, EquipoDelNegocio.celularGabriela,
        puerto: puerto, derivador: DerivadorPbkdf2());
    final Intermediario medio = await Intermediario.abrir(equipoA, puerto);
    addTearDown(medio.cerrar);

    final EsperaDeEquipo espera = await esperarEn(pc);
    final String codigo = espera.codigo!.presentado;
    final IntentoDeConexion intento =
        conectarDesde(celular, codigo.toLowerCase(), '${medio.direccionDelIntermediario}');
    final EquiposConectados enElCelular = await intento.resultado as EquiposConectados;
    final EquiposConectados enLaPc = await espera.resultado as EquiposConectados;
    expect(enElCelular.otro.equipo, 'Computadora');
    expect(enLaPc.otro.persona, 'Gabriela');
    await enElCelular.canal.enviar(Uint8List.fromList(<int>[1, 2, 3]));
    expect(await enLaPc.canal.recibir(), <int>[1, 2, 3]);
    await puertoCerrado();

    final String viajo = latin1.decode(medio.capturado.toBytes());
    expect(viajo.length, greaterThan(500));
    for (final String prohibido in <String>[
      codigo,
      codigo.replaceAll('-', ''),
      'Computadora',
      'Celular',
      'Rafael',
      'Gabriela',
      'instalacion',
      'desde',
      '5000',
    ]) {
      expect(viajo.contains(prohibido), isFalse, reason: prohibido);
    }
    expect(pc.asentado, <String>[AsientoDeSincronizacion.equiposConectados]);
    expect(celular.asentado, <String>[AsientoDeSincronizacion.equiposConectados]);

    await intento.cerrar();
    await enLaPc.canal.cerrado;
  });

  test('cinco códigos equivocados lo queman, los dos lo asientan y el puerto se cierra',
      () async {
    final _Equipo pc = _Equipo(equipoA, EquipoDelNegocio.computadora, puerto: puerto);
    final _Equipo celular = _Equipo(equipoB, EquipoDelNegocio.celularGabriela, puerto: puerto);
    final EsperaDeEquipo espera = await esperarEn(pc);
    final String bueno = espera.codigo!.presentado;
    expect(bueno, isNot('0000-0000'));
    for (int i = 1; i <= 5; i++) {
      final CodigoRechazado rechazo = await conectarDesde(celular, '0000-0000', equipoA).resultado
          as CodigoRechazado;
      expect(rechazo.quemado, i == 5);
    }
    expect(await espera.resultado, isA<CodigoQuemado>());
    await puertoCerrado();
    expect(await conectarDesde(celular, bueno, equipoA).resultado, isA<EquipoNoEncontrado>());
    expect(pc.asentado, <String>[AsientoDeSincronizacion.codigoQuemado]);
    expect(celular.asentado, <String>[AsientoDeSincronizacion.codigoQuemado]);
  });

  test('con el mismo bloque los dos dicen por qué no, y no queda nada abierto', () async {
    final _Equipo una = _Equipo(equipoA, EquipoDelNegocio.computadora, puerto: puerto);
    final _Equipo otra =
        _Equipo(equipoB, EquipoDelNegocio.computadora, puerto: puerto, id: 'otra-instalacion');
    final EsperaDeEquipo espera = await esperarEn(una);

    final IntentoDeConexion intento = conectarDesde(otra, espera.codigo!.presentado);
    expect((await intento.resultado as ParejaRechazada).motivo, isA<MismoBloque>());
    expect((await espera.resultado as ParejaRechazada).motivo, isA<MismoBloque>());
    await puertoCerrado();
    expect(una.asentado, <String>[AsientoDeSincronizacion.parejaRechazada]);
    expect(otra.asentado, <String>[AsientoDeSincronizacion.parejaRechazada]);
  });

  test('salir de la pantalla en cualquiera de los dos lados corta al otro', () async {
    final _Equipo pc = _Equipo(equipoA, EquipoDelNegocio.computadora, puerto: puerto);
    final _Equipo celular = _Equipo(equipoB, EquipoDelNegocio.celularGabriela, puerto: puerto);
    final EsperaDeEquipo espera = await esperarEn(pc);
    final IntentoDeConexion intento = conectarDesde(celular, espera.codigo!.presentado, equipoA);
    final EquiposConectados enElCelular = await intento.resultado as EquiposConectados;
    await espera.resultado;
    await espera.cerrar();
    await enElCelular.canal.cerrado;
    await puertoCerrado();
  });
}
