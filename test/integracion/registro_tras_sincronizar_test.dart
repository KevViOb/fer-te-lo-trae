@Timeout(Duration(seconds: 120))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/entrada/textos_del_registro.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/marca_de_tiempo.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_hechos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/asientos_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/consultar_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/diferencias.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/hecho_asentado.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/equipo_presentado.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/plan_de_fusion.dart';
import 'package:fertelotrae/nucleo/seguridad/persona_del_negocio.dart';

import 'equipo_sqlite.dart';

/// Como `SincronizarDatos`.
Future<void> _pasarse(EquipoSqlite uno, EquipoSqlite otro) async {
  final PlanDeFusion deUno = planDe(await uno.almacen.foto(), await otro.almacen.foto());
  final PlanDeFusion deOtro = planDe(await otro.almacen.foto(), await uno.almacen.foto());
  Future<void> guardar(EquipoSqlite equipo, PlanDeFusion plan, String con) =>
      equipo.almacen.incorporar(plan,
          asientos: asientosDeSincronizacion(
            plan: plan,
            recibido: cuentaDe(plan),
            otro: EquipoPresentado.recibido(
                id: 'otro', equipo: con, desde: 1, hasta: 2, versionDeLaBase: 20, persona: 'Gabi'),
            idUsuario: PersonaDelNegocio.propietario.id,
            momento: equipo.reloj.ahora,
            identificadores: equipo.ids,
            fechaDe: MarcaDeTiempo.aFechaObligatoria,
          ));
  await guardar(uno, deUno, 'Celular de Gabriela');
  await guardar(otro, deOtro, 'Celular de Rafael');
}

Future<HechoAsentado> _elUnico(EquipoSqlite equipo, String tipo) async =>
    (await RegistroDeHechosSqlite(equipo.db).entre(
            DiaContable.deTexto('2026-12-01'), DiaContable.deTexto('2026-12-31'), soloCambios: true))
        .singleWhere((HechoAsentado h) => h.tipo == tipo);

void main() {
  setUpAll(sqfliteFfiInit);

  late EquipoSqlite rafael;
  late EquipoSqlite gabriela;
  setUp(() async {
    rafael = await EquipoSqlite.nuevo(EquipoDelNegocio.celularRafael);
    gabriela = await EquipoSqlite.nuevo(EquipoDelNegocio.celularGabriela);
  });
  tearDown(() async {
    await rafael.db.close();
    await gabriela.db.close();
  });

  test('en un conflicto, lo descartado no se llama «antes»', () async {
    final Factura factura =
        await rafael.emitir(lineas: <LineaDocumento>[rafael.producto(15000, descripcion: 'Bolso')]);
    await _pasarse(rafael, gabriela);
    rafael.pasan(const Duration(minutes: 1));
    await rafael.corregir(factura.id, precio: 16000);
    gabriela.pasan(const Duration(minutes: 2));
    await gabriela.corregir(factura.id, precio: 17000);
    await _pasarse(rafael, gabriela);

    for (final EquipoSqlite equipo in <EquipoSqlite>[rafael, gabriela]) {
      final HechoAsentado hecho =
          await _elUnico(equipo, AsientoDeSincronizacion.conflictoDeVenta);
      final ValoresDelHecho valores = (await RegistroDeHechosSqlite(equipo.db).valoresDe(hecho.id))!;
      final CambioMostrado total = describirCambios(
        diferenciasEntre(valores.antes, valores.despues)!,
        const NombresDelRegistro(),
        dosVersiones: true,
      ).singleWhere((CambioMostrado c) => c.titulo == 'Total');

      expect((total.antes, total.despues), ('₡16 000', '₡17 000'));
    }
  });

  test('una venta que llega anulada se sabe que llegó anulada', () async {
    final Factura factura = await rafael.emitir();
    await _pasarse(rafael, gabriela);
    rafael.pasan(const Duration(minutes: 1));
    await rafael.anular(factura.id);
    await _pasarse(rafael, gabriela);

    final HechoAsentado hecho = await _elUnico(gabriela, AsientoDeSincronizacion.ventaCambiada);

    expect(hecho.llegoAnulada, isTrue);
    expect(hecho.loTrajoUnaSincronizacion, isTrue);
  });

  test('el dinero por resolver se lee con los nombres de hoy, sin guardarlos', () async {
    final Cliente ana = await rafael.registrarCliente('Ana Mora');
    final Factura factura = await rafael.emitir(cliente: ana.id, pagado: 0);
    await _pasarse(rafael, gabriela);
    await rafael.abonar(factura.id, 8000);
    await gabriela.abonar(factura.id, 9000);
    await _pasarse(rafael, gabriela);
    await rafael.editarCliente(ana.id, 'Ana Mora Solís');

    final HechoAsentado hecho = await _elUnico(rafael, AsientoDeSincronizacion.dineroPorResolver);
    final Map<String, String> clientes =
        await RegistroDeHechosSqlite(rafael.db).nombresDeClientes(hecho.codigosNombrados);
    expect(hecho.detalle, isNot(contains('Ana')));
    expect(clientes, <String, String>{'0001': 'Ana Mora Solís'});
    expect(hecho.dinero!.aNombreDe, '0001');
    expect(hecho.dinero!.abonos, <AbonoAsentado>[(codigo: '0001', monto: '₡17 000')]);
  });
}
