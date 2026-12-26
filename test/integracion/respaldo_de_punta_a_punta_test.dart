library;

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/apertura_de_la_base.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/cierre_cifrado.dart';
import 'package:fertelotrae/adaptadores/salida/respaldo/copias_en_carpeta.dart';
import 'package:fertelotrae/adaptadores/salida/seguridad/derivador_pbkdf2.dart';
import 'package:fertelotrae/adaptadores/entrada/aplicacion_fer_te_lo_trae.dart';
import 'package:fertelotrae/adaptadores/entrada/dependencias.dart';
import 'package:fertelotrae/adaptadores/entrada/pantalla_de_ingreso.dart';
import 'package:fertelotrae/composicion/arranque.dart';
import 'package:fertelotrae/composicion/componer.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/iniciar_sesion.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/resultados_de_sincronizacion.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/abridor_de_archivo.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/almacen_de_copias.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/derivador_de_clave.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/guardador_de_archivo.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/confirmacion_de_descuentos.dart';
import 'package:fertelotrae/nucleo/dominio/descuento/descuento.dart';
import 'package:fertelotrae/nucleo/dominio/documento/borrador_de_factura.dart';
import 'package:fertelotrae/nucleo/dominio/documento/factura.dart';
import 'package:fertelotrae/nucleo/dominio/linea/linea_producto.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/pago/pago_efectivo.dart';
import 'package:fertelotrae/nucleo/dominio/sincronizacion/equipo_presentado.dart';
import 'package:fertelotrae/nucleo/dominio/valor/colones.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/credencial.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/sincronizacion/equipos_que_sincronizan.dart' show Cable;
import 'base_sembrada.dart';

const String _clave = 'contrasena-de-prueba-1';

class _BaseDeMentira implements Database {
  bool cerrada = false;

  @override
  Future<void> close() async => cerrada = true;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

/// Los dos selectores de archivo.
class _Selectores implements GuardadorDeArchivo, AbridorDeArchivo {
  Uint8List? archivo;

  @override
  Future<ResultadoDeGuardado> guardar(Uint8List bytes, String nombre) async {
    archivo = bytes;
    return ResultadoDeGuardado.guardado;
  }

  @override
  Future<Uint8List?> abrir() async => archivo;
}

int _azar = 0;

/// Sin azar de verdad, que acá no se prueba.
List<int> _sal(int bytes) => List<int>.generate(bytes, (int i) => (_azar++ + i) % 256);

class _Equipo {
  /// Con [guardadorDeProduccion] se usa el que arma `main.dart`.
  _Equipo({_Selectores? selectores, bool guardadorDeProduccion = false})
      : carpeta = carpetaTemporal(),
        selectores = selectores ?? _Selectores() {
    const CierreCifrado cierre =
        CierreCifrado(generarAzar: _sal, iteraciones: 1000, minimoDeIteraciones: 1);
    arranque = guardadorDeProduccion
        ? componerArranque(
            carpeta: carpeta,
            fabrica: databaseFactoryFfi,
            derivador: const _Barato(),
            cierre: cierre,
            abridor: this.selectores,
          )
        : componerArranque(
            carpeta: carpeta,
            fabrica: databaseFactoryFfi,
            derivador: const _Barato(),
            cierre: cierre,
            abridor: this.selectores,
            guardador: this.selectores,
          );
    addTearDown(cerrar);
  }

  final Directory carpeta;
  final _Selectores selectores;
  late final ArranqueFerTeLoTrae arranque;
  Database? db;
  late Dependencias d;

  File get archivoDeLaBase => File('${carpeta.path}${Platform.pathSeparator}fertelotrae.db');

  Future<List<CopiaGuardada>> get copias =>
      CopiasEnCarpeta(Directory('${carpeta.path}${Platform.pathSeparator}respaldos')).listar();

  Future<void> abrir() async {
    db = ((await arranque.abrir()) as BaseAbierta).db;
    d = await arranque.componer(db!);
  }

  Future<void> cerrar() async => db?.close();

  Future<void> instalar(EquipoDelNegocio cual) async {
    await abrir();
    await d.registrarDispositivo.ejecutar(cual);
  }

  Future<void> crearPropietario() async => d.crearPropietario.ejecutar(
        nombre: 'rafael',
        contrasena: _clave,
        recuperacion: await d.prepararRecuperacion.ejecutar(),
      );

  Future<Sesion> entrar() async =>
      ((await d.iniciarSesion.ejecutar(nombre: 'rafael', contrasena: _clave)) as SesionIniciada)
          .sesion;

  Future<Permiso> permiso(Sesion sesion, Accion accion) =>
      d.controlDeAcceso.autorizar(sesion, accion, pedirContrasenaDelPropietario: () async => _clave);

  Future<int> vender() async {
    final Sesion sesion = await entrar();
    final BorradorDeFactura borrador = BorradorDeFactura()
      ..agregar(LineaProducto(
        id: d.identificadores.nuevo(),
        orden: 1,
        descripcion: 'Tenis',
        cantidad: 1,
        precioUnitario: Colones.de(10000),
        descuento: const SinDescuento(),
        talla: '38',
      ));
    borrador.agregarPago(PagoEfectivo(
      id: d.identificadores.nuevo(),
      monto: borrador.total,
      fechaHora: d.reloj.momentoActual,
      efectivoEntregado: borrador.total,
    ));
    final Factura factura = (await d.emitirFactura.ejecutar(
      permiso: await permiso(sesion, Accion.emitirFacturaYCotizacion) as PermisoSimple,
      idUsuario: sesion.idUsuario,
      dispositivoId: (await d.dispositivoRegistrado())!.id,
      borrador: borrador,
      confirmacion: ConfirmacionDeDescuentos(borrador.descuentosExcesivos),
    ))
        .documento as Factura;
    return factura.numero.valor;
  }
}

/// Los dos por los casos de uso que arma `main.dart`, con un cable en memoria en vez de la red.
Future<(SincronizacionGuardada, SincronizacionGuardada)> _sincronizar(
    _Equipo uno, _Equipo otro) async {
  Future<EquipoPresentado> presentado(_Equipo e, EquipoDelNegocio cual) async => EquipoPresentado(
        id: (await e.d.dispositivoRegistrado())!.id,
        equipo: cual.nombre,
        bloque: cual.bloque,
        versionDeLaBase: Esquema.version,
        persona: 'Rafael',
      );
  final EquipoPresentado deUno = await presentado(uno, EquipoDelNegocio.computadora);
  final EquipoPresentado deOtro = await presentado(otro, EquipoDelNegocio.celularGabriela);
  final Cable cable = Cable();

  Future<SincronizacionEnCurso> arrancar(_Equipo e, bool empiezo) async {
    final Sesion sesion = await e.entrar();
    return e.d.armarSincronizacion().sincronizar.ejecutar(
          permiso: await e.permiso(sesion, Accion.sincronizarDispositivos) as PermisoSimple,
          idUsuario: sesion.idUsuario,
          canal: empiezo ? cable.a : cable.b,
          otro: empiezo ? deOtro : deUno,
          empiezo: empiezo,
          aprobar: () => e.permiso(sesion, Accion.aprobarEquipo),
        );
  }

  final SincronizacionEnCurso a = await arrancar(uno, true);
  final SincronizacionEnCurso b = await arrancar(otro, false);
  final List<ResultadoDeSincronizacion> fin =
      await Future.wait(<Future<ResultadoDeSincronizacion>>[a.resultado, b.resultado])
          .timeout(const Duration(seconds: 8));
  return (fin[0] as SincronizacionGuardada, fin[1] as SincronizacionGuardada);
}

Future<Uint8List> _sacar(_Equipo de) async {
  final Sesion sesion = await de.entrar();
  await de.d.sacarRespaldo.ejecutar(
    permiso: await de.permiso(sesion, Accion.exportarRespaldo) as PermisoSensible,
    idUsuario: sesion.idUsuario,
    contrasena: _clave,
  );
  return de.selectores.archivo!;
}

Future<void> _restaurar(_Equipo en, Uint8List archivo) async => en.d.restaurarRespaldo
    .enEquipoNuevo(await en.d.restaurarRespaldo.abrir(archivo, _clave));

/// Copia la única venta, con sus líneas y pagos, hasta que haya [cuantas].
Future<void> _multiplicar(Database db, int cuantas) async {
  final Map<String, Object?> venta = (await db.query('documentos')).single;
  final List<Map<String, Object?>> lineas = await db.query('lineas_documento');
  final List<Map<String, Object?>> pagos = await db.query('pagos');
  final Batch lote = db.batch();
  for (int i = 1; i < cuantas; i++) {
    final String id = 'venta-$i';
    lote.insert('documentos',
        <String, Object?>{...venta, 'id': id, 'numero': (venta['numero']! as int) + i});
    for (final Map<String, Object?> linea in lineas) {
      lote.insert('lineas_documento', <String, Object?>{...linea, 'id': 'l-$i', 'documento_id': id});
    }
    for (final Map<String, Object?> pago in pagos) {
      lote.insert('pagos', <String, Object?>{...pago, 'id': 'p-$i', 'documento_id': id});
    }
  }
  await lote.commit(noResult: true);
}

/// Anota con qué título se abrió el diálogo, y cancela.
class _Plataforma extends FilePickerPlatform {
  final List<String> titulos = <String>[];

  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    titulos.add(dialogTitle ?? '');
    return null;
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    titulos.add(dialogTitle ?? '');
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(sqfliteFfiInit);

  test('el respaldo de la computadora se restaura en un teléfono, que vende en su tramo', () async {
    final _Equipo pc = _Equipo();
    await pc.instalar(EquipoDelNegocio.computadora);
    await pc.crearPropietario();
    expect(await pc.vender(), 8000);

    final Sesion sesion = await pc.entrar();
    await pc.d.sacarRespaldo.ejecutar(
      permiso: await pc.permiso(sesion, Accion.exportarRespaldo) as PermisoSensible,
      idUsuario: sesion.idUsuario,
      contrasena: _clave,
    );

    final _Equipo telefono = _Equipo(selectores: pc.selectores);
    await telefono.instalar(EquipoDelNegocio.celularGabriela);
    final Uint8List archivo = (await telefono.d.restaurarRespaldo.elegirArchivo())!;
    await telefono.d.restaurarRespaldo
        .enEquipoNuevo(await telefono.d.restaurarRespaldo.abrir(archivo, _clave));
    await telefono.crearPropietario();

    expect(await telefono.vender(), 5000);
    expect(await telefono.db!.query('documentos'), hasLength(2));
    expect((await telefono.d.consultarEstadoDeRespaldos.ejecutar()).avisoPendiente, isTrue);
  });

  test('la computadora copia al sincronizar y el teléfono no; dañada, se recupera y sigue', () async {
    final _Equipo pc = _Equipo();
    await pc.instalar(EquipoDelNegocio.computadora);
    await pc.crearPropietario();
    final _Equipo telefono = _Equipo();
    await telefono.instalar(EquipoDelNegocio.celularGabriela);
    await telefono.crearPropietario();
    expect(await pc.vender(), 8000);
    expect(await pc.vender(), 8001);
    expect(await telefono.vender(), 5000);

    final (SincronizacionGuardada enPc, SincronizacionGuardada enTelefono) =
        await _sincronizar(pc, telefono);

    expect(enPc.copia, CopiaDeSincronizacion.guardada);
    expect(enTelefono.copia, CopiaDeSincronizacion.noCorresponde);
    expect(await pc.copias, hasLength(1));
    expect(await telefono.copias, isEmpty);

    await pc.cerrar();
    final Uint8List bytes = pc.archivoDeLaBase.readAsBytesSync();
    bytes.fillRange(bytes.length ~/ 4, bytes.length * 3 ~/ 4, 0x5A);
    pc.archivoDeLaBase.writeAsBytesSync(bytes, flush: true);
    expect(await pc.arranque.abrir(), isA<BaseDanada>());

    await pc.arranque.recuperar
        .usarCopia((await pc.arranque.recuperar.copias()).single, _clave);
    await pc.abrir();

    await pc.entrar();
    expect((await pc.d.consultarEstadoDeRespaldos.ejecutar()).faltaElUltimoNumero, isTrue);
    await pc.entrar();
    expect((await pc.d.consultarEstadoDeRespaldos.ejecutar()).faltaElUltimoNumero, isFalse);
    expect(await pc.db!.query('documentos'), hasLength(3));
    expect(await pc.vender(), 8002);
    final File danada = pc.carpeta
        .listSync()
        .whereType<File>()
        .singleWhere((File f) => f.path.contains('fertelotrae-danada-'));
    expect(danada.readAsBytesSync(), bytes);
  });

  test('una base de la versión 17 deja la copia antes de pasar a la 21', () async {
    final _Equipo pc = _Equipo();
    final Database vieja = await abrirEn(pc.archivoDeLaBase.path, version: 17);
    await sembrar(vieja, version: 17);
    await vieja.close();
    expect(await pc.copias, isEmpty);

    await pc.abrir();

    expect(await pc.db!.getVersion(), 21);
    final CopiaGuardada copia = (await pc.copias).single;
    expect(copia.esquema, 17);
    expect(copia.equipo, EquipoDelNegocio.computadora);
  });

  test('main.dart saca los respaldos con su guardador y no con el de las ventas', () async {
    final _Plataforma plataforma = _Plataforma();
    final FilePickerPlatform original = FilePickerPlatform.instance;
    FilePickerPlatform.instance = plataforma;
    addTearDown(() => FilePickerPlatform.instance = original);
    final _Equipo pc = _Equipo(guardadorDeProduccion: true);
    await pc.instalar(EquipoDelNegocio.computadora);
    await pc.crearPropietario();

    final Sesion sesion = await pc.entrar();
    await pc.d.sacarRespaldo.ejecutar(
      permiso: await pc.permiso(sesion, Accion.exportarRespaldo) as PermisoSensible,
      idUsuario: sesion.idUsuario,
      contrasena: _clave,
    );

    expect(plataforma.titulos.single, contains('respaldo'));
  });

  testWidgets('restaurado y vuelto a abrir, pide entrar por primera vez y no otro respaldo',
      (WidgetTester t) async {
    late final _Equipo telefono;
    await t.runAsync(() async {
      final _Equipo pc = _Equipo();
      await pc.instalar(EquipoDelNegocio.computadora);
      await pc.crearPropietario();
      await pc.vender();
      final Uint8List archivo = await _sacar(pc);

      telefono = _Equipo(selectores: pc.selectores);
      await telefono.instalar(EquipoDelNegocio.celularGabriela);
      await _restaurar(telefono, archivo);
      await telefono.cerrar();
      await telefono.abrir();
    });
    await t.pumpWidget(AplicacionFerTeLoTrae(telefono.d));

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
    expect(find.textContaining('La primera vez, entre con'), findsOneWidget);
    expect(find.text('Tengo un respaldo'), findsNothing);

    for (int i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 100));
    }
  });

  testWidgets('desde la instalación se vuelve a las copias del equipo y se usa una',
      (WidgetTester t) async {
    final _Equipo pc = _Equipo();

    Future<void> real() async {
      for (int i = 0; i < 1000; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
        await t.pump(const Duration(milliseconds: 100));
        if (i > 40 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
          return;
        }
      }
    }

    Future<void> tocar(String texto) async {
      await t.ensureVisible(find.text(texto));
      await t.pump();
      await t.tap(find.text(texto));
      await real();
    }

    await t.runAsync(() async {
      await pc.instalar(EquipoDelNegocio.computadora);
      await pc.crearPropietario();
      await pc.vender();
      final _Equipo telefono = _Equipo();
      await telefono.instalar(EquipoDelNegocio.celularGabriela);
      await telefono.crearPropietario();
      await _sincronizar(pc, telefono);
      await pc.cerrar();

      pc.archivoDeLaBase.deleteSync();
      final Database nueva = ((await pc.arranque.abrir(comoInstalacionNueva: true)) as BaseAbierta).db;
      await (await pc.arranque.componer(nueva))
          .registrarDispositivo
          .ejecutar(EquipoDelNegocio.computadora);
      await nueva.close();
    });
    await t.pumpWidget(ArranqueFerTeLoTrae(
      abrir: pc.arranque.abrir,
      componer: pc.arranque.componer,
      recuperar: pc.arranque.recuperar,
      reloj: pc.arranque.reloj,
      bloquearCapturas: pc.arranque.bloquearCapturas,
    ));
    await real();

    await tocar('Usar una copia de este equipo');
    expect(find.text('Seguir con un archivo'), findsNothing);
    await tocar('Volver');
    expect(find.text('Es un equipo nuevo'), findsOneWidget);

    await tocar('Usar una copia de este equipo');
    await t.tap(find.byType(ListTile));
    await t.pump();
    await t.enterText(find.byKey(const Key('contrasenaDeLaCopia')), _clave);
    await tocar('Recuperar con esta copia');

    expect(find.byType(PantallaDeIngreso), findsOneWidget);
    await t.runAsync(() async {
      final Database db = ((await pc.arranque.abrir()) as BaseAbierta).db;
      expect(await db.query('documentos'), hasLength(1));
      await db.close();
    });
    await t.pumpWidget(const SizedBox());
  });

  test('cinco mil ventas se sacan y se restauran en menos de diez segundos', () async {
    final _Equipo pc = _Equipo();
    await pc.instalar(EquipoDelNegocio.computadora);
    await pc.crearPropietario();
    await pc.vender();
    await _multiplicar(pc.db!, 5000);
    final _Equipo telefono = _Equipo(selectores: pc.selectores);
    await telefono.instalar(EquipoDelNegocio.celularGabriela);

    final Stopwatch reloj = Stopwatch()..start();
    await _restaurar(telefono, await _sacar(pc));

    expect(reloj.elapsed, lessThan(const Duration(seconds: 10)));
    expect(await telefono.db!.query('documentos'), hasLength(5000));
  });

  test('restaurar en otro equipo y sincronizar después no repite ni pierde', () async {
    final _Equipo pc = _Equipo();
    await pc.instalar(EquipoDelNegocio.computadora);
    await pc.crearPropietario();
    await pc.vender();
    final _Equipo telefono = _Equipo(selectores: pc.selectores);
    await telefono.instalar(EquipoDelNegocio.celularGabriela);
    await _restaurar(telefono, await _sacar(pc));
    await telefono.crearPropietario();
    expect(await telefono.vender(), 5000);
    expect(await pc.vender(), 8001);

    await _sincronizar(pc, telefono);

    for (final _Equipo equipo in <_Equipo>[pc, telefono]) {
      expect(await equipo.db!.query('documentos'), hasLength(3));
    }
    expect(await pc.vender(), 8002);
    expect(await telefono.vender(), 5001);
  });

  testWidgets('si no se puede componer, la base no queda abierta', (WidgetTester tester) async {
    final _BaseDeMentira base = _BaseDeMentira();
    final _Equipo pc = _Equipo();

    await tester.pumpWidget(ArranqueFerTeLoTrae(
      abrir: ({bool comoInstalacionNueva = false}) async => BaseAbierta(base),
      componer: (_) async => throw StateError('no se pudo'),
      recuperar: pc.arranque.recuperar,
      reloj: pc.arranque.reloj,
      bloquearCapturas: pc.arranque.bloquearCapturas,
    ));
    await tester.pump();

    expect(base.cerrada, isTrue);
  });
}
