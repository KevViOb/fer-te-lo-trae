@Timeout(Duration(seconds: 120))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/estado_de_la_base_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/estado_de_respaldos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_hechos_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/adaptadores/salida/sistema/sistema_del_equipo_io.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/activar_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_diagnostico.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/guardia_de_soporte.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_hechos.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/correccion.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/titulo_de_asiento.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/conjunto_de_registros.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/registro.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autorizacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';
import '../aplicacion/equipo_de_prueba.dart';
import '../dominio/sincronizacion/registros_de_prueba.dart' show resumen;
import 'base_sembrada.dart';
import 'equipo_con_soporte.dart';
import 'equipo_sqlite.dart' show EquipoSqlite, sincronizar;

final String _soporte = PersonaDelNegocio.soporte.id;
final Periodo _septiembre = Periodo.mes(DiaContable.deTexto('2026-09-06'));

ConsultarBitacora _registroDe(EquipoConSoporte equipo, {RegistroDeHechos? hechos}) =>
    ConsultarBitacora(
      registro: hechos ?? RegistroDeHechosSqlite(equipo.db),
      guardia: equipo.guardia,
      bitacora: equipo.bitacora,
      reloj: equipo.reloj,
      identificadores: equipo.identificadores,
    );

ConsultarDiagnostico _diagnosticoDe(EquipoConSoporte equipo) => ConsultarDiagnostico(
      guardia: equipo.guardia,
      base: EstadoDeLaBaseSqlite(equipo.db),
      sistema: const SistemaDelEquipoIo(),
      copias: CopiasEnCarpeta(Directory('${carpetaTemporal().path}/respaldos')),
      respaldos: EstadoDeRespaldosSqlite(equipo.db),
      bitacora: equipo.bitacora,
      reloj: equipo.reloj,
      identificadores: equipo.identificadores,
    );

/// Cuenta las veces que se le pidió algo.
class _Contado implements RegistroDeHechos {
  _Contado(this._deVerdad);

  final RegistroDeHechos _deVerdad;
  int lecturas = 0;

  @override
  Future<List<HechoAsentado>> entre(
    DiaContable desde,
    DiaContable hasta, {
    required bool soloCambios,
  }) {
    lecturas++;
    return _deVerdad.entre(desde, hasta, soloCambios: soloCambios);
  }

  @override
  Future<ValoresDelHecho?> valoresDe(String id) {
    lecturas++;
    return _deVerdad.valoresDe(id);
  }

  @override
  Future<Map<String, String>> nombresDePersonas(Set<String> ids) {
    lecturas++;
    return _deVerdad.nombresDePersonas(ids);
  }

  @override
  Future<Map<String, String>> nombresDeClientes(Set<String> codigos) {
    lecturas++;
    return _deVerdad.nombresDeClientes(codigos);
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  late RelojFijo reloj;
  late EquipoConSoporte equipo;
  late Sesion soporte;

  setUp(() async {
    reloj = RelojFijo(unDia);
    equipo = await EquipoConSoporte.en('${carpetaTemporal().path}/base.db', reloj);
    await sembrar(equipo.db);
    soporte = await equipo.adentro(await equipo.activado());
  });

  /// Todo lo que soporte puede pedir, por la acción que se lo permite.
  Map<Accion, Map<String, Future<Object?> Function(PermisoConcedido permiso)>> puertas() {
    final ConsultarBitacora registro = _registroDe(equipo);
    final ConsultarDiagnostico diagnostico = _diagnosticoDe(equipo);
    return <Accion, Map<String, Future<Object?> Function(PermisoConcedido)>>{
      Accion.consultarBitacora: <String, Future<Object?> Function(PermisoConcedido)>{
        'abrir el registro': (PermisoConcedido p) =>
            registro.ejecutar(p, _soporte, _septiembre, soloCambios: false),
        'abrir un cambio': (PermisoConcedido p) async => registro.diferenciasDe(
            p,
            _soporte,
            (await RegistroDeHechosSqlite(equipo.db)
                    .entre(_septiembre.desde, _septiembre.hasta, soloCambios: false))
                .last),
      },
      Accion.diagnosticar: <String, Future<Object?> Function(PermisoConcedido)>{
        'ver el diagnóstico': (PermisoConcedido p) =>
            diagnostico.ejecutar(permiso: p, idUsuario: _soporte),
      },
    };
  }

  test('todo lo que soporte puede hacer deja un asiento con su identidad', () async {
    expect(
      puertas().keys,
      unorderedEquals(
          Accion.values.where((Accion a) => const Autorizacion().puede(Rol.soporte, a))),
    );
    for (final MapEntry<Accion, Map<String, Future<Object?> Function(PermisoConcedido)>> accion
        in puertas().entries) {
      final PermisoConcedido permiso = await equipo.permisoDe(soporte, accion.key);
      for (final MapEntry<String, Future<Object?> Function(PermisoConcedido)> puerta
          in accion.value.entries) {
        final int antes = (await equipo.asientos()).length;
        await puerta.value(permiso);
        final List<Fila> asientos = await equipo.asientos();
        expect(asientos, hasLength(antes + 1), reason: puerta.key);
        expect(asientos.last['autor_id'], _soporte, reason: puerta.key);
      }
    }
  });

  test('con el permiso en la mano, al caducar o apagarse nada contesta ni se asienta',
      () async {
    for (final Future<void> Function() terminar in <Future<void> Function()>[
      () async => reloj.ahora = reloj.ahora.add(const Duration(hours: 72)),
      equipo.apagado,
      () async => equipo.activado(),
    ]) {
      soporte = await equipo.adentro(await equipo.activado());
      final Map<Accion, PermisoConcedido> permisos = <Accion, PermisoConcedido>{
        for (final Accion accion in puertas().keys) accion: await equipo.permisoDe(soporte, accion),
      };
      await terminar();
      final int antes = (await equipo.asientos('soporte.%_visto')).length;

      for (final Accion accion in puertas().keys) {
        for (final MapEntry<String, Future<Object?> Function(PermisoConcedido)> puerta
            in puertas()[accion]!.entries) {
          await expectLater(puerta.value(permisos[accion]!), throwsA(isA<SoporteTerminado>()),
              reason: puerta.key);
        }
      }
      await expectLater(
          _registroDe(equipo).nombres(permisos[Accion.consultarBitacora]!, _soporte,
              personas: <String>{idDeRafael}),
          throwsA(isA<SoporteTerminado>()));
      expect(await equipo.asientos('soporte.%_visto'), hasLength(antes));
    }
  });

  test('si no se puede asentar que lo miró, no se le lee ni se le muestra nada', () async {
    final PermisoConcedido consultar = await equipo.permisoDe(soporte, Accion.consultarBitacora);
    final PermisoConcedido diagnosticar = await equipo.permisoDe(soporte, Accion.diagnosticar);
    final _Contado hechos = _Contado(RegistroDeHechosSqlite(equipo.db));
    final ConsultarBitacora registro = _registroDe(equipo, hechos: hechos);
    final HechoAsentado uno =
        (await registro.ejecutar(consultar, _soporte, _septiembre, soloCambios: false)).first;
    final ConsultarDiagnostico diagnostico = _diagnosticoDe(equipo);
    final Diagnostico visto =
        await diagnostico.ejecutar(permiso: diagnosticar, idUsuario: _soporte);
    hechos.lecturas = 0;

    for (final (String tipo, Future<Object?> Function() pedir)
        in <(String, Future<Object?> Function())>[
      (
        'soporte.registro_visto',
        () => registro.ejecutar(consultar, _soporte, _septiembre, soloCambios: false),
      ),
      ('soporte.registro_visto', () => registro.diferenciasDe(consultar, _soporte, uno)),
      (
        'soporte.diagnostico_visto',
        () => diagnostico.ejecutar(permiso: diagnosticar, idUsuario: _soporte),
      ),
      (
        'soporte.diagnostico_copiado',
        () => diagnostico.copiar(visto, permiso: diagnosticar, idUsuario: _soporte),
      ),
    ]) {
      await equipo.sinPoderAsentar(tipo);
      await expectLater(pedir(), throwsA(anything), reason: tipo);
      await equipo.yaPuedeAsentar();
    }

    expect(hechos.lecturas, 0);
  });

  test('el asiento de abrir el registro dice qué período se miró', () async {
    final PermisoConcedido permiso = await equipo.permisoDe(soporte, Accion.consultarBitacora);
    await _registroDe(equipo).ejecutar(permiso, _soporte, _septiembre, soloCambios: true);
    await _registroDe(equipo).ejecutar(permiso, _soporte, _septiembre, soloCambios: false);

    expect((await equipo.asientos('soporte.registro_visto')).map((Fila f) => f['detalle']), <String>[
      'Los cambios del 01/09/2026 al 30/09/2026',
      'Todo lo del 01/09/2026 al 30/09/2026',
    ]);
  });

  test('el de abrir un cambio dice cuál', () async {
    final PermisoConcedido permiso = await equipo.permisoDe(soporte, Accion.consultarBitacora);
    final DateTime momento = DateTime(2026, 9, 5, 14, 7);
    for (final (String tipo, String detalle) in <(String, String)>[
      (AsientoDeCorreccion.facturaAnulada, 'Factura F-0012 anulada. Motivo: era la F-0099'),
      (AsientoDeClientes.corregido, '0034'),
      (AsientoDeRespaldo.restaurado, 'Se restauró un respaldo del 01/09/2026'),
    ]) {
      await _registroDe(equipo).diferenciasDe(
          permiso,
          _soporte,
          HechoAsentado(
            id: 'x',
            momento: momento.toUtc(),
            tipo: tipo,
            detalle: detalle,
            idAutor: null,
            equipo: null,
            tieneValores: false,
          ));
    }

    expect((await equipo.asientos('soporte.registro_visto')).map((Fila f) => f['detalle']), <String>[
      'Un cambio del 05/09/2026 a las 14:07: ${tituloDeAsiento(AsientoDeCorreccion.facturaAnulada)}, F-0012',
      'Un cambio del 05/09/2026 a las 14:07: ${tituloDeAsiento(AsientoDeClientes.corregido)}, 0034',
      'Un cambio del 05/09/2026 a las 14:07: ${tituloDeAsiento(AsientoDeRespaldo.restaurado)}',
    ]);
  });

  test('solo se nombra a quien salió en lo que ya se mostró', () async {
    final PermisoConcedido permiso = await equipo.permisoDe(soporte, Accion.consultarBitacora);
    String conCliente(String codigo) => valoresDeFactura(
          lineas: const <LineaDocumento>[],
          descuentoTotal: const SinDescuento(),
          total: Colones.de(1000),
          pagos: const <Pago>[],
          deuda: Colones.cero,
          codigoDeCliente: codigo,
        );
    await equipo.db.insert('clientes',
        <String, Object?>{'id': 'c-9', 'codigo': 8009, 'nombre': 'Otra Persona', 'creado_en': 1});
    for (final (String id, String tipo, String detalle) in <(String, String, String)>[
      ('del-cliente', AsientoDeClientes.corregido, '8000'),
      ('de-la-factura', AsientoDeCorreccion.facturaCorregida, 'Factura F-8001 corregida'),
    ]) {
      await equipo.db.insert('bitacora', <String, Object?>{
        'id': id,
        'momento': DateTime(2026, 10, 5).millisecondsSinceEpoch,
        'tipo': tipo,
        'detalle': detalle,
        'autor_id': idDeRafael,
        if (id == 'de-la-factura') ...<String, Object?>{
          'valor_anterior': conCliente('8001'),
          'valor_nuevo': conCliente('8009'),
        },
      });
    }
    final ConsultarBitacora registro = _registroDe(equipo);
    Future<List<Set<String>>> nombrados() async {
      final NombresDelRegistro nombres = await registro.nombres(permiso, _soporte,
          personas: <String>{for (final PersonaDelNegocio p in PersonaDelNegocio.values) p.id},
          codigos: <String>{for (int i = 1; i <= 9999; i++) '$i'.padLeft(4, '0')});
      return <Set<String>>[nombres.personas.keys.toSet(), nombres.clientes.keys.toSet()];
    }

    expect(await nombrados(), <Set<String>>[<String>{}, <String>{}]);

    final List<HechoAsentado> hechos = await registro.ejecutar(
        permiso, _soporte, Periodo.mes(DiaContable.deTexto('2026-10-05')),
        soloCambios: true);
    expect(await nombrados(), <Set<String>>[<String>{idDeRafael}, <String>{'8000'}]);

    await registro.diferenciasDe(
        permiso, _soporte, hechos.singleWhere((HechoAsentado h) => h.id == 'de-la-factura'));
    expect(await nombrados(), <Set<String>>[
      <String>{idDeRafael},
      <String>{'8000', '8001', '8009'},
    ]);
  });

  test('lo que se le mostró al propietario no se le nombra a soporte', () async {
    final ConsultarBitacora registro = _registroDe(equipo);
    final PermisoConcedido suyo = await equipo.permisoDe(rafaelAdentro, Accion.consultarBitacora);
    await registro.ejecutar(suyo, idDeRafael, _septiembre, soloCambios: false);
    Future<Map<String, String>> personas(PermisoConcedido permiso, String quien) async =>
        (await registro.nombres(permiso, quien, personas: <String>{idDeRafael})).personas;

    expect(await personas(suyo, idDeRafael), hasLength(1));
    expect(
        await personas(await equipo.permisoDe(soporte, Accion.consultarBitacora), _soporte), isEmpty);
  });

  test('el propietario lo ve en el registro, marcado y como «Soporte»', () async {
    final PermisoConcedido deSoporte = await equipo.permisoDe(soporte, Accion.consultarBitacora);
    await _registroDe(equipo).ejecutar(deSoporte, _soporte, _septiembre, soloCambios: false);

    final PermisoConcedido permiso =
        await equipo.permisoDe(rafaelAdentro, Accion.consultarBitacora);
    final Periodo hoy = Periodo.dia(DiaContable.delCalendario(unDia.toLocal()));
    final ConsultarBitacora registro = _registroDe(equipo);
    final List<HechoAsentado> hechos =
        await registro.ejecutar(permiso, idDeRafael, hoy, soloCambios: false);
    final NombresDelRegistro nombres =
        await registro.nombres(permiso, idDeRafael, personas: <String>{_soporte});

    final Iterable<HechoAsentado> suyos = hechos.where((HechoAsentado h) => h.enModoSoporte);
    expect(suyos.map((HechoAsentado h) => h.tipo),
        unorderedEquals(<String>['soporte.entrada', 'soporte.registro_visto']));
    expect(suyos.map((HechoAsentado h) => nombres.quien(h.idAutor)).toSet(), <String>{'Soporte'});
  });

  test('una vida entera del modo llega completa, y desde el otro equipo vuelve igual', () async {
    final EquipoSqlite rafael = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
    final EquipoSqlite gabriela = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
    final EquipoConSoporte suyo = EquipoConSoporte(rafael.db, reloj, marca: 'soporte');
    final SoporteActivado activado = await suyo.activado();
    for (int i = 0; i < 6; i++) {
      await suyo.entrar.ejecutar('0000-0000');
    }
    reloj.ahora = reloj.ahora.add(const Duration(minutes: 1));
    final Sesion sesion = await suyo.adentro(activado);
    expect(await suyo.autorizar(sesion, Accion.anularFactura), isA<Denegado>());
    final PermisoConcedido diagnosticar = await suyo.permisoDe(sesion, Accion.diagnosticar);
    final PermisoConcedido consultar = await suyo.permisoDe(sesion, Accion.consultarBitacora);
    await _diagnosticoDe(suyo).copiar(
        await _diagnosticoDe(suyo).ejecutar(permiso: diagnosticar, idUsuario: _soporte),
        permiso: diagnosticar,
        idUsuario: _soporte);
    final ConsultarBitacora registro = _registroDe(suyo);
    final List<HechoAsentado> hechos = await registro.ejecutar(
        consultar, _soporte, Periodo.mes(DiaContable.delCalendario(unDia.toLocal())),
        soloCambios: false);
    await registro.diferenciasDe(consultar, _soporte, hechos.first);
    reloj.ahora = reloj.ahora.add(const Duration(hours: 72));
    await suyo.estado.ejecutar();
    await suyo.activado();
    await suyo.apagado();

    await sincronizar(rafael, gabriela);

    Future<Set<Object?>> todos(EquipoSqlite de) async => <Object?>{
          for (final Fila fila in await de.db.query('bitacora',
              where: "tipo LIKE 'soporte.%' OR autor_id = ?", whereArgs: <Object?>[_soporte]))
            fila.toString(),
        };
    final Set<Object?> aca = await todos(rafael);

    expect(aca, hasLength(16));
    expect(await todos(gabriela), aca);

    final EquipoSqlite computadora = await EquipoSqlite.nuevo(EquipoDelNegocio.computadora);
    await sincronizar(gabriela, computadora);
    expect(await todos(computadora), aca);
  });

  test('al sincronizar llega lo asentado con su marca, y el modo no viaja', () async {
    final EquipoSqlite rafael = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
    final EquipoSqlite gabriela = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
    addTearDown(rafael.db.close);
    addTearDown(gabriela.db.close);
    final EquipoConSoporte conSoporte = EquipoConSoporte(rafael.db, reloj, marca: 'soporte');
    await conSoporte.adentro(await conSoporte.activado());
    final Fila guardado = (await rafael.db.query('modo_soporte')).single;

    await sincronizar(rafael, gabriela);

    final List<Fila> llego = await gabriela.db
        .query('bitacora', where: 'tipo LIKE ?', whereArgs: <Object?>['soporte.%'], orderBy: 'rowid');
    expect(llego.map((Fila f) => (f['tipo'], f['autor_id'], f['equipo'])), <Object?>[
      ('soporte.activado', idDeRafael, 'celular_rafael'),
      ('soporte.entrada', _soporte, 'celular_rafael'),
    ]);
    expect(await gabriela.db.query('modo_soporte'), isEmpty);
    expect(await EquipoConSoporte(gabriela.db, reloj).estado.ejecutar(), isNull);

    final ConjuntoDeRegistros foto = await rafael.almacen.foto();
    final String viajo = jsonEncode(<Object?>[
      for (final ClaveDeRegistro clave in foto.indice(resumen).keys) foto.buscar(clave)!.aMapa(),
    ]);
    expect(viajo, contains('soporte.entrada'));
    expect(viajo, isNot(contains('modo_soporte')));
    expect(viajo, isNot(contains(jsonEncode(guardado['hash']))));
  });
}
