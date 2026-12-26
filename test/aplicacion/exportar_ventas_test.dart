import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/registro_de_ventas_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/xlsx/hoja_de_ventas_xlsx.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/exportar_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/hoja_de_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/registro_de_ventas.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/auditoria/asiento_bitacora.dart';
import 'package:fertelotrae/nucleo/dominio/caja/dia_contable.dart';
import 'package:fertelotrae/nucleo/dominio/caja/periodo.dart';
import 'package:fertelotrae/nucleo/dominio/caja/venta_exportada.dart';
import 'package:fertelotrae/nucleo/dominio/documento/estado_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/numero_de_documento.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';

import 'dobles.dart';
import 'equipo_de_prueba.dart';

final Periodo _diciembre = Periodo.mes(DiaContable.deTexto('2026-12-10'));

const String _cliente = 'Ana Ficticia';

final VentaExportada _venta = VentaExportada(
  numero: const NumeroDeDocumento(serie: SerieDeNumeracion.facturas, valor: 1),
  fechaHora: momentoDePrueba,
  diaContable: DiaContable.deTexto('2026-12-10'),
  codigoDeCliente: '0001',
  cliente: _cliente,
  estado: EstadoDeFactura.pagada,
  descuento: Colones.cero,
  envio: Colones.cero,
  total: Colones.de(1000),
  efectivo: Colones.de(1000),
  sinpe: Colones.cero,
  transferencia: Colones.cero,
  saldo: Colones.cero,
  vendio: 'Gabriela',
  motivoDeAnulacion: null,
);

/// Anota en [pasos] lo que ocurre, para poder afirmar el orden.
class _Registro implements RegistroDeVentas {
  _Registro(this.pasos);

  final List<String> pasos;
  Periodo? pedido;

  @override
  Future<List<VentaExportada>> del(Periodo periodo) async {
    pasos.add('consulta');
    pedido = periodo;
    return <VentaExportada>[_venta];
  }
}

class _Hoja implements HojaDeVentas {
  _Hoja(this.pasos);

  final List<String> pasos;

  @override
  Future<Uint8List> armar(List<VentaExportada> ventas) async {
    pasos.add('hoja');
    return Uint8List.fromList(<int>[ventas.length, 2, 3]);
  }
}

class _Guardador implements GuardadorDeArchivo {
  _Guardador(this.pasos, this.bitacora);

  final List<String> pasos;
  final BitacoraEnMemoria bitacora;
  ResultadoDeGuardado resultado = ResultadoDeGuardado.guardado;
  Object? fallo;
  Uint8List? bytes;
  String? nombre;
  void Function()? alGuardar;

  /// Cuántos asientos había cuando se le pidió guardar.
  int asientosAlGuardar = 0;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    pasos.add('guardar');
    asientosAlGuardar = bitacora.asientos.length;
    this.bytes = bytes;
    this.nombre = nombre;
    alGuardar?.call();
    if (fallo != null) {
      throw fallo!;
    }
    return resultado;
  }
}

/// Falla en el segundo asiento sin devolver un futuro.
class _BitacoraQueFallaDeGolpe extends BitacoraEnMemoria {
  @override
  Future<void> asentar(AsientoBitacora asiento, {UnidadDeTrabajo? uow}) {
    if (asientos.isNotEmpty) {
      throw StateError('la bitácora no pudo escribir');
    }
    return super.asentar(asiento, uow: uow);
  }
}

void main() {
  late List<String> pasos;
  late BitacoraEnMemoria bitacora;
  late _Registro registro;
  late _Guardador guardador;
  late ExportarVentas exportar;
  late PermisoSensible permiso;

  setUp(() async {
    pasos = <String>[];
    bitacora = BitacoraEnMemoria();
    registro = _Registro(pasos);
    guardador = _Guardador(pasos, bitacora);
    exportar = ExportarVentas(
      registro: registro,
      hoja: _Hoja(pasos),
      guardador: guardador,
      bitacora: bitacora,
      reloj: RelojFijo(momentoDePrueba),
      identificadores: GeneradorEnSecuencia(),
    );
    permiso = await permisoDe(Accion.exportarVentas);
  });

  Future<ResultadoDeGuardado> pedir({PermisoSensible? con, String? como}) => exportar.ejecutar(
        permiso: con ?? permiso,
        idUsuario: como ?? idDeRafael,
        periodo: _diciembre,
      );

  test('consulta el período pedido, arma la hoja y la guarda con el nombre del período', () async {
    expect(await pedir(), ResultadoDeGuardado.guardado);

    expect(pasos, <String>['consulta', 'hoja', 'guardar']);
    expect(registro.pedido, _diciembre);
    expect(guardador.bytes, <int>[1, 2, 3]);
    expect(guardador.nombre, 'ventas-2026-12-01-a-2026-12-31.xlsx');
  });

  test('el permiso del cierre no sirve, y no se consulta nada', () async {
    final PermisoSensible delCierre = await permisoDe(Accion.consultarCierreYReportes);

    await expectLater(pedir(con: delCierre), throwsA(isA<PermisoInvalido>()));

    expect(pasos, isEmpty);
    expect(bitacora.asientos, isEmpty);
  });

  test('tampoco el permiso de otra persona', () async {
    await expectLater(pedir(como: 'otra-persona'), throwsA(isA<PermisoInvalido>()));

    expect(pasos, isEmpty);
  });

  test('queda quién, cuándo y qué período, antes de entregar el archivo', () async {
    await pedir();

    expect(guardador.asientosAlGuardar, 1);
    expect(bitacora.asientos, hasLength(1));
    final AsientoBitacora asiento = bitacora.asientos.single;
    expect(asiento.tipo, AsientoDeExportacion.ventasExportadas);
    expect(asiento.idAutor, idDeRafael);
    expect(asiento.momento, momentoDePrueba);
    expect(asiento.detalle, contains('2026-12-01'));
    expect(asiento.detalle, contains('2026-12-31'));
    expect(asiento.detalle, isNot(contains(_cliente)));
  });

  test('si la bitácora no puede escribir, no sale nada', () async {
    bitacora.falla = true;

    await expectLater(pedir(), throwsStateError);

    expect(guardador.bytes, isNull);
  });

  test('cancelar no es un error y deja su asiento', () async {
    guardador.resultado = ResultadoDeGuardado.cancelado;

    expect(await pedir(), ResultadoDeGuardado.cancelado);

    expect(bitacora.asientos.map((AsientoBitacora a) => a.tipo), <String>[
      AsientoDeExportacion.ventasExportadas,
      AsientoDeExportacion.exportacionSinGuardar,
    ]);
    expect(bitacora.asientos.last.idAutor, idDeRafael);
    expect(bitacora.asientos.last.detalle, contains('2026-12-01'));
  });

  test('si el guardado falla, lo dice sin ruta ni datos y queda asentado', () async {
    final Exception sinEspacio = Exception('no hay espacio');
    guardador.fallo = sinEspacio;

    await expectLater(pedir(), throwsA(isA<GuardadoFallido>()));

    expect(bitacora.asientos.map((AsientoBitacora a) => a.tipo), <String>[
      AsientoDeExportacion.ventasExportadas,
      AsientoDeExportacion.exportacionSinGuardar,
    ]);
  });

  test('aunque el segundo asiento falle, avisa que el guardado falló', () async {
    guardador
      ..fallo = Exception('no hay espacio')
      ..alGuardar = () => bitacora.falla = true;

    await expectLater(pedir(), throwsA(isA<GuardadoFallido>()));
  });

  test('aunque el segundo asiento falle de golpe, avisa que el guardado falló', () async {
    guardador.fallo = Exception('no hay espacio');
    exportar = ExportarVentas(
      registro: registro,
      hoja: _Hoja(pasos),
      guardador: guardador,
      bitacora: _BitacoraQueFallaDeGolpe(),
      reloj: RelojFijo(momentoDePrueba),
      identificadores: GeneradorEnSecuencia(),
    );

    await expectLater(pedir(), throwsA(isA<GuardadoFallido>()));
  });

  test('cada exportación deja su propio asiento', () async {
    await pedir();
    await pedir();

    expect(bitacora.porTipo(AsientoDeExportacion.ventasExportadas), hasLength(2));
  });

  test('ni el WhatsApp ni el correo del cliente están en ninguna parte del archivo', () async {
    sqfliteFfiInit();
    final Database db =
        await databaseFactoryFfi.openDatabase(inMemoryDatabasePath, options: Esquema.opciones);
    addTearDown(db.close);
    await db.insert('clientes', <String, Object?>{
      'id': 'c-1',
      'codigo': 1,
      'nombre': _cliente,
      'whatsapp': '8888-1234',
      'correo': 'ana@ejemplo.test',
      'creado_en': 0,
    });
    await db.insert('documentos', <String, Object?>{
      'id': 'f-1',
      'tipo': 'FACTURA',
      'serie': 'factura',
      'numero': 1,
      'cliente_id': 'c-1',
      'usuario_id': idDeRafael,
      'dispositivo_id': 'eq-1',
      'fecha_hora': momentoDePrueba.millisecondsSinceEpoch,
      'dia_contable': '2026-12-10',
      'estado': 'PAGADA',
      'subtotal': 1000,
      'tipo_desc_total': 'NINGUNO',
      'valor_desc_total': 0,
      'monto_desc_total': 0,
      'total': 1000,
    });
    final ExportarVentas deVerdad = ExportarVentas(
      registro: RegistroDeVentasSqlite(db),
      hoja: const HojaDeVentasXlsx(),
      guardador: guardador,
      bitacora: bitacora,
      reloj: RelojFijo(momentoDePrueba),
      identificadores: GeneradorEnSecuencia(),
    );

    await deVerdad.ejecutar(permiso: permiso, idUsuario: idDeRafael, periodo: _diciembre);

    expect(guardador.bytes, isNotNull);
    final String todo = <String>[
      for (final ArchiveFile f in ZipDecoder().decodeBytes(guardador.bytes!))
        utf8.decode(f.content),
    ].join();
    expect(todo, contains(_cliente));
    expect(todo, isNot(contains('8888-1234')));
    expect(todo, isNot(contains('ana@ejemplo.test')));
  });
}
