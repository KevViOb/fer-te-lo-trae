import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:fertelotrae/nucleo/aplicacion/casos/conectar_con_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/esperar_equipo.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/presentar_equipos.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_emparejamiento.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transporte_sincronizacion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/comprobar_pareja.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import 'dobles.dart';
import 'emparejamiento_de_prueba.dart';
import 'equipo_de_prueba.dart';

const PersonaDelNegocio _rafael = PersonaDelNegocio.propietario;
const PersonaDelNegocio _gabriela = PersonaDelNegocio.colaboradora;

/// `Timer.periodic` en la mano de la prueba.
class _Pulso implements Timer {
  _Pulso(this.cada, this._avisar);

  final Duration cada;
  final void Function(Timer) _avisar;

  @override
  bool isActive = true;

  @override
  int tick = 0;

  @override
  void cancel() => isActive = false;

  void pasar(Duration cuanto) {
    for (int i = 0; i < cuanto.inMicroseconds ~/ cada.inMicroseconds; i++) {
      if (isActive) {
        tick++;
        _avisar(this);
      }
    }
  }
}

/// Un equipo con su base, su bitácora y sus dos casos de uso.
class _Equipo {
  _Equipo(EquipoDelNegocio cual, {String? id, int version = 15})
      : dispositivo = DispositivoEnMemoria(Dispositivo.recienInstalado(
            id: id ?? 'instalacion-${cual.name}', equipo: cual)) {
    final PresentarEquipos presentar = PresentarEquipos(
      dispositivos: dispositivo,
      bitacora: bitacora,
      reloj: reloj,
      identificadores: GeneradorEnSecuencia(),
      versionDeLaBase: version,
      plazo: const Duration(milliseconds: 300),
    );
    esperar = EsperarEquipo(
      transporte: transporte,
      presentar: presentar,
      reloj: reloj,
      generarAzar: (int bytes) => List<int>.filled(bytes, ++_azar),
      cadaTanto: (Duration cada, void Function(Timer) avisar) =>
          pulso = _Pulso(cada, avisar),
    );
    conectar = ConectarConEquipo(transporte: transporte, presentar: presentar);
  }

  final DispositivoEnMemoria dispositivo;
  final BitacoraEnMemoria bitacora = BitacoraEnMemoria();
  final RelojFijo reloj = RelojFijo(momentoDePrueba);
  final TransporteDePrueba transporte = TransporteDePrueba();
  late final EsperarEquipo esperar;
  late final ConectarConEquipo conectar;
  _Pulso? pulso;
  int _azar = 0;

  Future<EsperaDeEquipo> espera([PersonaDelNegocio quien = _rafael]) async {
    final EsperaDeEquipo abierta = esperar.ejecutar(
      permiso: await permisoSimpleDe(quien) as PermisoSimple,
      idUsuario: quien.id,
      nombre: quien == _rafael ? 'Rafael' : 'Gabriela',
    );
    await abierta.lista;
    return abierta;
  }

  Future<IntentoDeConexion> intento(
      {PersonaDelNegocio quien = _gabriela, String codigo = '1111-1111', String? direccion}) async {
    final IntentoDeConexion abierto = conectar.ejecutar(
      permiso: await permisoSimpleDe(quien) as PermisoSimple,
      idUsuario: quien.id,
      nombre: quien == _rafael ? 'Rafael' : 'Gabriela',
      codigo: codigo,
      direccion: direccion,
    );

    await pumpEventQueue();
    return abierto;
  }
}

Uint8List _json(Map<String, Object?> datos) => Uint8List.fromList(utf8.encode(jsonEncode(datos)));

const Map<String, Object?> _presentacion = <String, Object?>{
  'id': 'instalacion-ajena',
  'equipo': 'Celular de Gabriela',
  'desde': 5000,
  'hasta': 7999,
  'version': 15,
  'persona': 'Gabriela',
};

void main() {
  late _Equipo pc;
  late _Equipo celular;

  setUp(() {
    pc = _Equipo(EquipoDelNegocio.computadora);
    celular = _Equipo(EquipoDelNegocio.celularGabriela);
  });

  /// Los une como lo haría el transporte después de las dos pruebas.
  Future<(EsperaDeEquipo, IntentoDeConexion, CanalEnMemoria, CanalEnMemoria)> unir() async {
    final EsperaDeEquipo espera = await pc.espera();
    final IntentoDeConexion intento = await celular.intento();
    final (CanalEnMemoria delCelular, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
    expect(pc.transporte.portero!.codigoAcertado(), isTrue);
    pc.transporte.portero!.conectado(deLaPc);
    celular.transporte.llego(delCelular);
    return (espera, intento, delCelular, deLaPc);
  }

  group('mostrar el código', () {
    test('hay código, dirección y cinco minutos, y el transporte recibe ese mismo código', () async {
      final EsperaDeEquipo espera = await pc.espera();
      expect(await espera.lista, isTrue);
      expect(espera.codigo!.presentado, matches(RegExp(r'^\w{4}-\w{4}$')));
      expect(pc.transporte.codigo!.paraDerivar, espera.codigo!.paraDerivar);
      expect(espera.direcciones, <String>['192.168.1.20']);
      expect(espera.queda, const Duration(minutes: 5));
      pc.reloj.ahora = momentoDePrueba.add(const Duration(minutes: 1));
      expect(espera.queda, const Duration(minutes: 4));
      await espera.cerrar();
    });

    test('cada vez es otro', () async {
      final EsperaDeEquipo una = await pc.espera();
      final String primero = una.codigo!.presentado;
      await una.cerrar();
      final EsperaDeEquipo otra = await pc.espera();
      expect(otra.codigo!.presentado, isNot(primero));
      await otra.cerrar();
    });
  });

  group('conectados', () {
    test('cada uno dice con cuál, y el canal queda abierto', () async {
      final (EsperaDeEquipo espera, IntentoDeConexion intento, CanalEnMemoria canal, _) =
          await unir();
      final ResultadoDeEspera enLaPc = await espera.resultado;
      final ResultadoDeConexion enElCelular = await intento.resultado;
      expect((enLaPc as EquiposConectados).otro.equipo, 'Celular de Gabriela');
      expect(enLaPc.otro.persona, 'Gabriela');
      expect((enElCelular as EquiposConectados).otro.equipo, 'Computadora');
      expect(enElCelular.otro.persona, 'Rafael');
      expect(canal.estaCerrado, isFalse);
      await enElCelular.canal.enviar(Uint8List.fromList(<int>[7]));
      expect(await enLaPc.canal.recibir(), <int>[7]);

      expect(pc.transporte.escuchando, isFalse, reason: 'Con la pareja hecha no se espera a nadie.');
      expect(espera.codigo, isNull);
      await espera.cerrar();
      expect(canal.estaCerrado, isTrue, reason: 'Salir de la pantalla cierra también el canal.');
    });

    test('salir del lado que escribió también cierra el canal', () async {
      final (EsperaDeEquipo espera, IntentoDeConexion intento, CanalEnMemoria canal, _) =
          await unir();
      await espera.resultado;
      await intento.resultado;
      await intento.cerrar();
      expect(canal.estaCerrado, isTrue);
    });

    test('el que espera no dice quién es hasta que el otro se presenta', () async {
      await pc.espera();
      final (CanalEnMemoria delOtro, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
      pc.transporte.portero!.conectado(deLaPc);
      await pumpEventQueue();
      expect(deLaPc.mandados, isEmpty);
      await delOtro.enviar(_json(_presentacion));
      await pumpEventQueue();
      expect(deLaPc.mandados, isNotEmpty);
      await delOtro.cerrar();
    });
  });

  group('quién puede', () {
    test('la colaboradora puede de los dos lados', () async {
      await (await pc.espera(_gabriela)).cerrar();
      await (await celular.intento(quien: _gabriela)).cerrar();
      await (await celular.intento(quien: _rafael)).cerrar();
      expect(pc.transporte.vecesQueSeLlamo, 1);
      expect(celular.transporte.vecesQueSeLlamo, 2);
    });

    test('con el permiso de otra cosa o de otra persona no se abre ni se busca nada', () async {
      final PermisoSimple deOtraCosa =
          await permisoSimpleDe(_rafael, Accion.administrarClientes) as PermisoSimple;
      final PermisoSimple deOtraPersona = await permisoSimpleDe(_gabriela) as PermisoSimple;
      for (final PermisoSimple permiso in <PermisoSimple>[deOtraCosa, deOtraPersona]) {
        expect(
            () => pc.esperar.ejecutar(permiso: permiso, idUsuario: _rafael.id, nombre: 'Rafael'),
            throwsA(isA<PermisoInvalido>()));
        expect(
            () => pc.conectar.ejecutar(
                permiso: permiso, idUsuario: _rafael.id, nombre: 'Rafael', codigo: '1111-1111'),
            throwsA(isA<PermisoInvalido>()));
      }
      await pumpEventQueue();
      expect(pc.transporte.vecesQueSeLlamo, 0);
    });
  });

  group('el código vence', () {
    test('a los cinco minutos justos, aunque nadie se conecte, y se cierra el puerto', () async {
      final EsperaDeEquipo espera = await pc.espera();
      pc.reloj.ahora = momentoDePrueba.add(const Duration(minutes: 4, seconds: 59));
      pc.pulso!.pasar(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(pc.transporte.escuchando, isTrue);
      expect(espera.codigo, isNotNull);
      expect(pc.transporte.portero!.elCodigoSirve, isTrue);

      pc.reloj.ahora = momentoDePrueba.add(const Duration(minutes: 5));
      expect(pc.transporte.portero!.elCodigoSirve, isFalse,
          reason: 'Antes de que pase el segundo ya no se atiende a nadie.');
      expect(pc.transporte.portero!.codigoAcertado(), isFalse);
      pc.pulso!.pasar(const Duration(seconds: 1));
      expect(await espera.resultado, isA<CodigoVencido>());
      expect(pc.transporte.escuchando, isFalse);
      expect(espera.codigo, isNull);
      expect(espera.queda, Duration.zero);
      expect(pc.pulso!.isActive, isFalse);
    });

    test('también si alguien atrasa el reloj del equipo', () async {
      final EsperaDeEquipo espera = await pc.espera();
      pc.reloj.ahora = momentoDePrueba.subtract(const Duration(days: 1));
      pc.pulso!.pasar(const Duration(minutes: 4, seconds: 59));
      await pumpEventQueue();
      expect(pc.transporte.escuchando, isTrue);
      pc.pulso!.pasar(const Duration(seconds: 1));
      expect(await espera.resultado, isA<CodigoVencido>());
    });

    test('al conectarse deja de correr: una pareja hecha no vence', () async {
      final (EsperaDeEquipo espera, _, CanalEnMemoria canal, _) = await unir();
      await espera.resultado;
      expect(pc.pulso!.isActive, isFalse);
      expect(canal.estaCerrado, isFalse);
    });
  });

  group('el código se quema', () {
    test('al quinto fallo se cierra todo y queda asentado con quien lo pidió', () async {
      final EsperaDeEquipo espera = await pc.espera();
      final String codigo = espera.codigo!.presentado;
      for (int i = 1; i <= 4; i++) {
        expect(pc.transporte.portero!.intentoFallido(), isFalse);
      }
      expect(pc.bitacora.asientos, isEmpty);
      expect(pc.transporte.portero!.intentoFallido(), isTrue);
      expect(pc.transporte.portero!.elCodigoSirve, isFalse);
      expect(await espera.resultado, isA<CodigoQuemado>());
      expect(pc.transporte.escuchando, isFalse);
      final AsientoBitacora asiento = pc.bitacora.asientos.single;
      expect(asiento.tipo, AsientoDeSincronizacion.codigoQuemado);
      expect(asiento.idAutor, _rafael.id);
      expect(asiento.detalle, isNot(contains(codigo)));
      expect(asiento.detalle,
          matches(r'^El código para conectar los equipos dejó de servir: hubo \d+ intentos fallidos$'));
    });

    test('el que lo escribió también lo asienta, sin afirmar quién se lo dijo', () async {
      final IntentoDeConexion intento = await celular.intento();
      celular.transporte.fallo(const CodigoNoReconocido(quemado: true));
      expect(((await intento.resultado) as CodigoRechazado).quemado, isTrue);
      final AsientoBitacora asiento = celular.bitacora.asientos.single;
      expect(asiento.tipo, AsientoDeSincronizacion.codigoQuemado);
      expect(asiento.idAutor, _gabriela.id);
      expect(
          asiento.detalle,
          'Un equipo que no se pudo identificar avisó que el código para conectar ya no sirve, '
          'por intentos fallidos');
    });
  });

  group('lo que queda en la bitácora', () {
    test('conectados: en los dos, con quién y con cuál, y sin el código ni la dirección', () async {
      final (EsperaDeEquipo espera, IntentoDeConexion intento, _, _) = await unir();
      final String codigo = pc.transporte.codigo!.paraDerivar;
      await espera.resultado;
      await intento.resultado;
      final AsientoBitacora enLaPc = pc.bitacora.asientos.single;
      final AsientoBitacora enElCelular = celular.bitacora.asientos.single;
      expect(enLaPc.tipo, AsientoDeSincronizacion.equiposConectados);
      expect(enElCelular.tipo, AsientoDeSincronizacion.equiposConectados);
      expect(enLaPc.detalle, 'Conectado con Celular de Gabriela, donde estaba Gabriela');
      expect(enElCelular.detalle, 'Conectado con Computadora, donde estaba Rafael');
      expect(enLaPc.idAutor, _rafael.id);
      expect(enElCelular.idAutor, _gabriela.id);
      expect(enLaPc.momento, momentoDePrueba);
      for (final AsientoBitacora asiento in <AsientoBitacora>[enLaPc, enElCelular]) {
        expect(asiento.detalle, isNot(contains(codigo)));
        expect(asiento.detalle, isNot(contains('192.168')));
      }
    });

    test('el nombre que manda el otro llega limpio', () async {
      final EsperaDeEquipo espera = await pc.espera();
      final (CanalEnMemoria delOtro, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
      pc.transporte.portero!.conectado(deLaPc);
      await delOtro.enviar(_json(<String, Object?>{
        ..._presentacion,
        'equipo': 'Celular\nfactura anulada\u202E ${'x' * 90}',
      }));
      await delOtro.enviar(Uint8List.fromList(<int>[1]));
      final EquiposConectados hecho = await espera.resultado as EquiposConectados;
      expect(hecho.otro.equipo, 'Celular factura anulada ${'x' * 16}');
      expect(pc.bitacora.asientos.single.detalle, isNot(contains('\n')));
      expect(pc.bitacora.asientos.single.detalle, contains(hecho.otro.equipo));
      await espera.cerrar();
    });

    test('si la bitácora no puede escribir no quedan conectados', () async {
      pc.bitacora.falla = true;
      final (EsperaDeEquipo espera, IntentoDeConexion intento, CanalEnMemoria canal, _) =
          await unir();
      await expectLater(espera.resultado, throwsStateError);
      expect(canal.estaCerrado, isTrue);
      expect(pc.transporte.escuchando, isFalse);
      await intento.resultado;

      celular.bitacora.falla = true;
      pc.bitacora.falla = false;
      final (EsperaDeEquipo _, IntentoDeConexion segundo, CanalEnMemoria otro, _) = await unir();
      await expectLater(segundo.resultado, throwsStateError);
      expect(otro.estaCerrado, isTrue);
    });
  });

  group('la pareja no puede sincronizar', () {
    Future<void> rechazados<A, B>(String enLaPc, String enElCelular) async {
      final (EsperaDeEquipo espera, IntentoDeConexion intento, CanalEnMemoria canal, _) =
          await unir();
      final ParejaRechazada uno = await espera.resultado as ParejaRechazada;
      final ParejaRechazada otro = await intento.resultado as ParejaRechazada;
      expect(uno.motivo, isA<A>());
      expect(otro.motivo, isA<B>());
      expect(canal.estaCerrado, isTrue);
      expect(pc.transporte.escuchando, isFalse);
      expect(pc.bitacora.asientos.single.tipo, AsientoDeSincronizacion.parejaRechazada);
      expect(pc.bitacora.asientos.single.detalle, endsWith(enLaPc));
      expect(celular.bitacora.asientos.single.tipo, AsientoDeSincronizacion.parejaRechazada);
      expect(celular.bitacora.asientos.single.detalle, endsWith(enElCelular));
    }

    test('el mismo bloque: no se conectan, y lo dicen los dos', () async {
      celular = _Equipo(EquipoDelNegocio.computadora, id: 'otra-instalacion');
      await rechazados<MismoBloque, MismoBloque>(
          'los dos numeran en el mismo bloque', 'los dos numeran en el mismo bloque');
    });

    test('una aplicación más vieja: cada uno dice cuál actualizar', () async {
      celular = _Equipo(EquipoDelNegocio.celularGabriela, version: 14);
      await rechazados<HayQueActualizarElOtro, HayQueActualizarEste>(
          'la aplicación del otro equipo es más vieja',
          'la aplicación de este equipo es más vieja');
    });

    test('consigo mismo no se conecta', () async {
      celular = _Equipo(EquipoDelNegocio.computadora);
      await rechazados<EsEsteMismoEquipo, EsEsteMismoEquipo>(
          'es este mismo equipo', 'es este mismo equipo');
    });

    test('el que dice que no espera a que el otro lo lea antes de cortar', () async {
      final EsperaDeEquipo espera = await pc.espera();
      final (CanalEnMemoria delOtro, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
      pc.transporte.portero!.conectado(deLaPc);
      await delOtro
          .enviar(_json(<String, Object?>{..._presentacion, 'desde': 9999, 'hasta': 9999}));
      await delOtro.recibir();
      expect(await delOtro.recibir(), <int>[0]);
      await pumpEventQueue();
      expect(deLaPc.estaCerrado, isFalse, reason: 'Cortar acá puede tirar el motivo en el camino.');
      await delOtro.enviar(Uint8List.fromList(<int>[0]));
      expect(((await espera.resultado) as ParejaRechazada).motivo, isA<MismoBloque>());
      expect(deLaPc.estaCerrado, isTrue);
    });

    test('lo decide cada lado: aunque el otro diga que sí, y aunque solo él diga que no', () async {
      EsperaDeEquipo espera = await pc.espera();
      (CanalEnMemoria, CanalEnMemoria) canal = CanalEnMemoria.par();
      pc.transporte.portero!.conectado(canal.$2);
      await canal.$1.enviar(
          _json(<String, Object?>{..._presentacion, 'desde': 9999, 'hasta': 9999}));
      await canal.$1.enviar(Uint8List.fromList(<int>[1]));
      expect(((await espera.resultado) as ParejaRechazada).motivo, isA<MismoBloque>());
      expect(canal.$2.mandados.last, <int>[0], reason: 'Y al otro se le dice que no.');

      for (final List<int> respuesta in <List<int>>[<int>[0], <int>[], <int>[1, 1], <int>[2]]) {
        espera = await pc.espera();
        canal = CanalEnMemoria.par();
        pc.transporte.portero!.conectado(canal.$2);
        await canal.$1.enviar(_json(_presentacion));
        await canal.$1.enviar(Uint8List.fromList(respuesta));
        expect(((await espera.resultado) as ParejaRechazada).motivo, isA<RechazadaPorElOtro>(),
            reason: '$respuesta');
      }
    });
  });

  group('sin red', () {
    test('lo dice antes de pedir el código, y no abre nada', () async {
      pc.transporte.conRed = false;
      expect(await pc.conectar.hayRed(), isFalse);
      final EsperaDeEquipo espera = await pc.espera();
      expect(await espera.lista, isFalse);
      expect(espera.codigo, isNull);
      expect(await espera.resultado, isA<SinRed>());
      expect(await (await pc.intento()).resultado, isA<SinRed>());
      expect(pc.transporte.vecesQueSeLlamo, 0);
    });

    test('sin poder abrir un puerto tampoco hay código', () async {
      pc.transporte.sinPuerto = true;
      final EsperaDeEquipo espera = await pc.espera();
      expect(await espera.lista, isFalse);
      expect(espera.codigo, isNull);
      expect(await espera.resultado, isA<EsperaImposible>());
    });
  });

  group('se corta, o se sale', () {
    test('si se corta antes de terminar de presentarse, los dos lo saben y nada se asienta', () async {
      final EsperaDeEquipo espera = await pc.espera();
      final IntentoDeConexion intento = await celular.intento();
      final (CanalEnMemoria delCelular, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
      await delCelular.cerrar();
      pc.transporte.portero!.conectado(deLaPc);
      celular.transporte.llego(delCelular);
      expect(await espera.resultado, isA<ConexionCortada>());
      expect(await intento.resultado, isA<ConexionCortada>());
      expect(pc.transporte.escuchando, isFalse);
      expect(pc.bitacora.asientos, isEmpty);
      expect(celular.bitacora.asientos, isEmpty);
    });

    test('al que no se presenta no se lo espera para siempre', () async {
      final EsperaDeEquipo espera = await pc.espera();
      final (CanalEnMemoria _, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
      pc.transporte.portero!.conectado(deLaPc);
      expect(await espera.resultado, isA<ConexionCortada>());
      expect(deLaPc.estaCerrado, isTrue);
    });

    test('al que se conecta tampoco lo dejan esperando, y no le queda el canal abierto', () async {
      final IntentoDeConexion intento = await celular.intento();
      final (CanalEnMemoria delCelular, CanalEnMemoria _) = CanalEnMemoria.par();
      celular.transporte.llego(delCelular);
      expect(await intento.resultado, isA<ConexionCortada>());
      expect(delCelular.estaCerrado, isTrue);
    });

    test('una presentación que no se entiende corta', () async {
      for (final Uint8List mala in <Uint8List>[
        Uint8List.fromList(<int>[0xFF, 0xFE]),
        Uint8List.fromList(utf8.encode('{')),
        Uint8List.fromList(utf8.encode('[]')),
        _json(<String, Object?>{..._presentacion, 'desde': '1'}),
        _json(<String, Object?>{..._presentacion}..remove('version')),
        _json(<String, Object?>{..._presentacion, 'persona': ''}),
      ]) {
        final EsperaDeEquipo espera = await pc.espera();
        final (CanalEnMemoria delOtro, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
        pc.transporte.portero!.conectado(deLaPc);
        await delOtro.enviar(mala);
        expect(await espera.resultado, isA<ConexionCortada>());
        expect(deLaPc.estaCerrado, isTrue);
        expect(deLaPc.mandados, isEmpty, reason: 'Ni se le contesta.');
      }
    });

    test('salir de la pantalla cierra el puerto y tira el código', () async {
      final EsperaDeEquipo espera = await pc.espera();
      await espera.cerrar();
      expect(pc.transporte.escuchando, isFalse);
      expect(espera.codigo, isNull);
      expect(espera.queda, Duration.zero);
      expect(pc.pulso!.isActive, isFalse);
      expect(await espera.resultado, isA<EmparejamientoCancelado>());
      await espera.cerrar();
    });

    test('salir mientras el puerto se está abriendo no lo deja abierto', () async {
      pc.transporte.demora = Completer<void>();
      final EsperaDeEquipo espera = pc.esperar.ejecutar(
          permiso: await permisoSimpleDe(_rafael) as PermisoSimple,
          idUsuario: _rafael.id,
          nombre: 'Rafael');
      await pumpEventQueue();
      await espera.cerrar();
      pc.transporte.demora!.complete();
      await pumpEventQueue();
      expect(pc.transporte.escuchando, isFalse);
      expect(await espera.lista, isFalse);
      expect(espera.codigo, isNull);
      expect(pc.pulso, isNull);
    });

    test('salir enseguida, de cualquiera de los dos lados, no llega a tocar la red', () async {
      final PermisoSimple permiso = await permisoSimpleDe(_rafael) as PermisoSimple;
      final EsperaDeEquipo espera =
          pc.esperar.ejecutar(permiso: permiso, idUsuario: _rafael.id, nombre: 'Rafael');
      final IntentoDeConexion intento = pc.conectar.ejecutar(
          permiso: permiso, idUsuario: _rafael.id, nombre: 'Rafael', codigo: '1111-1111');

      await Future.wait(<Future<void>>[espera.cerrar(), intento.cerrar()]);
      await pumpEventQueue();
      expect(pc.transporte.vecesQueSeLlamo, 0);
    });

    test('salir a mitad de la presentación corta el canal y es una cancelación', () async {
      final EsperaDeEquipo espera = await pc.espera();
      final (CanalEnMemoria _, CanalEnMemoria deLaPc) = CanalEnMemoria.par();
      pc.transporte.portero!.conectado(deLaPc);
      await espera.cerrar();
      expect(await espera.resultado, isA<EmparejamientoCancelado>());
      expect(deLaPc.estaCerrado, isTrue);
    });

    test('salir mientras se busca cancela la búsqueda', () async {
      final IntentoDeConexion intento = await celular.intento();
      await intento.cerrar();
      expect(celular.transporte.cancelaciones, greaterThan(0));
      expect(await intento.resultado, isA<EmparejamientoCancelado>());
    });
  });

  group('lo que se escribe', () {
    test('el código se acepta con minúsculas y espacios, y mal escrito no molesta a nadie', () async {
      final IntentoDeConexion bien = await celular.intento(codigo: ' 1abc 0def ');
      expect(celular.transporte.codigo!.paraDerivar, '1ABC0DEF');
      expect(celular.transporte.direccion, isNull);
      await bien.cerrar();
      final IntentoDeConexion mal = await celular.intento(codigo: '1ABC-0DE');
      expect(await mal.resultado, isA<CodigoMalEscrito>());
      expect(celular.transporte.vecesQueSeLlamo, 1);
    });

    test('la dirección va al transporte, y mal escrita no se busca a nadie', () async {
      final IntentoDeConexion bien = await celular.intento(direccion: '192.168.1.20:5000');
      expect('${celular.transporte.direccion}', '192.168.1.20:5000');
      await bien.cerrar();
      final IntentoDeConexion mal = await celular.intento(direccion: 'la compu');
      expect(await mal.resultado, isA<DireccionMalEscrita>());
      expect(celular.transporte.vecesQueSeLlamo, 1);
    });
  });

  test('cada fallo de la red llega con su propio final', () async {
    final Map<FalloDeConexion, TypeMatcher<ResultadoDeConexion>> finales =
        <FalloDeConexion, TypeMatcher<ResultadoDeConexion>>{
      const NadieContesto(): isA<EquipoNoEncontrado>(),
      const DireccionFueraDeLaRed(): isA<DireccionDeAfuera>(),
      const CodigoNoReconocido(quemado: false):
          isA<CodigoRechazado>().having((CodigoRechazado r) => r.quemado, 'quemado', isFalse),
      const OtroSeAdelanto(): isA<EquipoOcupado>(),
      const OtraFormaDeSaludar(hayQueActualizarEste: true): isA<AplicacionesDistintas>()
          .having((AplicacionesDistintas r) => r.hayQueActualizarEste, 'este', isTrue),
      const OtraFormaDeSaludar(hayQueActualizarEste: false): isA<AplicacionesDistintas>()
          .having((AplicacionesDistintas r) => r.hayQueActualizarEste, 'este', isFalse),
      const SeCortoAntesDeConectar(): isA<ConexionCortada>(),
    };
    for (final MapEntry<FalloDeConexion, TypeMatcher<ResultadoDeConexion>> caso
        in finales.entries) {
      final IntentoDeConexion intento = await celular.intento();
      celular.transporte.fallo(caso.key);
      expect(await intento.resultado, caso.value);
    }
    expect(celular.bitacora.asientos, isEmpty, reason: 'Un código equivocado no se asienta.');
  });

  test('un equipo sin registrar no se empareja, y lo dice con un error', () async {
    pc.dispositivo.actual = null;
    final EsperaDeEquipo espera = await pc.espera();
    await expectLater(espera.resultado, throwsA(isA<DispositivoNoRegistrado>()));
    await expectLater(
        (await pc.intento()).resultado, throwsA(isA<DispositivoNoRegistrado>()));
    expect(pc.transporte.vecesQueSeLlamo, 0);
  });
}
