import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/esquema.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/motor_transaccional_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/versiones_previas.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/repositorio_dispositivo_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_clientes_sqlite.dart';
import 'package:fertelotrae/adaptadores/salida/persistencia/secuencia_de_documentos_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/transacciones.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/codigo_cliente.dart';
import 'package:fertelotrae/nucleo/dominio/cliente/resultado_de_codigo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/dispositivo.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/equipo_del_negocio.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/resultado_de_numeracion.dart';
import 'package:fertelotrae/nucleo/dominio/numeracion/serie_de_numeracion.dart';

import 'package:fertelotrae/adaptadores/salida/persistencia/bitacora_sqlite.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/editar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/casos/registrar_cliente.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/bitacora.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
import 'package:fertelotrae/nucleo/aplicacion/puertos/salida/segundo_factor.dart';
import 'package:fertelotrae/nucleo/seguridad/accion.dart';
import 'package:fertelotrae/nucleo/seguridad/autenticacion.dart';
import 'package:fertelotrae/nucleo/seguridad/control_de_acceso.dart';
import 'package:fertelotrae/nucleo/seguridad/rol.dart';
import 'package:fertelotrae/nucleo/seguridad/sesion.dart';

import '../aplicacion/dobles.dart';

final DateTime _alta = DateTime.utc(2026, 8, 24, 16, 45);

Future<Database> _abrir() => databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: Esquema.version,
        onCreate: Esquema.crear,
        onUpgrade: Esquema.migrar,
      ),
    );

void main() {
  setUpAll(sqfliteFfiInit);

  late Database db;
  late RepositorioDispositivoSqlite dispositivos;
  late SecuenciaDeClientesSqlite codigos;
  late SecuenciaDeDocumentosSqlite documentos;
  late RepositorioClientesSqlite clientes;
  late EjecutorDeTransacciones ejecutor;

  setUp(() async {
    db = await _abrir();
    dispositivos = RepositorioDispositivoSqlite(db);
    codigos = const SecuenciaDeClientesSqlite();
    documentos = SecuenciaDeDocumentosSqlite(db);
    clientes = RepositorioClientesSqlite(db);
    ejecutor = EjecutorDeTransacciones(MotorTransaccionalSqlite(db));
  });

  tearDown(() async => db.close());

  Future<Dispositivo> registrar(EquipoDelNegocio equipo) async {
    final Dispositivo dispositivo =
        Dispositivo.recienInstalado(id: 'uuid-$equipo', equipo: equipo);
    await ejecutor.en((UnidadDeTrabajo uow) async {
      await dispositivos.registrar(dispositivo, uow);
      await documentos.iniciar(dispositivo.bloque, uow);
      await codigos.iniciar(dispositivo.bloque, uow);
    });
    return dispositivo;
  }

  Future<CodigoCliente> pedirCodigo() async {
    final ResultadoDeCodigo resultado =
        await ejecutor.en((UnidadDeTrabajo uow) => codigos.siguiente(uow));
    return (resultado as CodigoAsignado).codigo;
  }

  Future<Cliente> alta(String nombre, {String? whatsapp, String? correo}) =>
      ejecutor.en((UnidadDeTrabajo uow) async {
        final ResultadoDeCodigo resultado = await codigos.siguiente(uow);
        final Cliente cliente = Cliente(
          id: 'uuid-$nombre',
          codigo: (resultado as CodigoAsignado).codigo,
          nombre: nombre,
          whatsapp: whatsapp,
          correo: correo,
          creadoEn: _alta,
        );
        await clientes.guardar(cliente, uow);
        return cliente;
      });

  group('sin dispositivo registrado', () {
    test('pedir un código falla en vez de inventar un tramo', () async {
      await expectLater(pedirCodigo(), throwsA(isA<DispositivoNoRegistrado>()));
    });
  });

  group('el código sale del tramo del equipo', () {
    test('el primer cliente del celular de Rafael recibe el 0001', () async {
      await registrar(EquipoDelNegocio.celularRafael);

      expect((await pedirCodigo()).presentado, '0001');
      expect((await pedirCodigo()).presentado, '0002');
    });

    test('el primer cliente del celular de Gabriela recibe el 5000', () async {
      await registrar(EquipoDelNegocio.celularGabriela);

      expect((await pedirCodigo()).presentado, '5000');
    });

    test('el primer cliente de la computadora recibe el 8000', () async {
      await registrar(EquipoDelNegocio.computadora);

      expect((await pedirCodigo()).presentado, '8000');
    });

    test('la cuenta de clientes no toca las de facturas ni cotizaciones', () async {
      await registrar(EquipoDelNegocio.computadora);

      await pedirCodigo();
      await pedirCodigo();

      final ResultadoDeNumeracion factura = await ejecutor
          .en((UnidadDeTrabajo uow) => documentos.siguiente(SerieDeNumeracion.facturas, uow));

      expect((factura as NumeroAsignado).numero.valor, 8000,
          reason: 'Registrar clientes no puede consumir números de factura. Comparten tramo '
              'y no comparten cuenta, igual que las dos series entre sí.');
    });
  });

  group('una instalación nueva deja las tres cuentas', () {
    test('registrar el equipo crea factura, cotización y cliente', () async {
      final Dispositivo dispositivo = Dispositivo.recienInstalado(
          id: 'uuid-equipo', equipo: EquipoDelNegocio.celularGabriela);

      await ejecutor.en((UnidadDeTrabajo uow) async {
        await dispositivos.registrar(dispositivo, uow);
        await documentos.iniciar(dispositivo.bloque, uow);
        await codigos.iniciar(dispositivo.bloque, uow);
      });

      final List<Map<String, Object?>> filas = await db.query('secuencias');
      expect(
        filas.map((Map<String, Object?> f) => f['serie']).toSet(),
        <String>{'factura', 'cotizacion', SecuenciaDeClientesSqlite.clave},
      );
      for (final Map<String, Object?> fila in filas) {
        expect(fila['ultimo_asignado'], 4999,
            reason: 'Las tres nacen en el anterior al primero del tramo, así el primer pedido '
                'no es un caso especial que alguien tenga que acordarse de probar.');
      }
    });

    test('si algo falla en el medio no queda ninguna cuenta', () async {
      final Dispositivo dispositivo = Dispositivo.recienInstalado(
          id: 'uuid-equipo', equipo: EquipoDelNegocio.computadora);

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          await dispositivos.registrar(dispositivo, uow);
          await documentos.iniciar(dispositivo.bloque, uow);
          throw StateError('la instalación falló antes de crear la cuenta de clientes');
        }),
        throwsA(isA<StateError>()),
      );

      expect(await db.query('secuencias'), isEmpty);
      expect(await db.query('dispositivo'), isEmpty,
          reason: 'Un equipo registrado sin sus cuentas no puede emitir ni registrar clientes, '
              'y ninguna pantalla sabe resolver ese estado.');
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  group('lo que se guarda', () {
    test('la columna del código lleva el entero, no la cadena rellenada', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('María Rodríguez');

      final List<Map<String, Object?>> filas = await db.query('clientes');

      expect(filas.single['codigo'], 1);
      expect(filas.single['codigo'], isA<int>());
      expect(filas.single['codigo'], isNot('0001'),
          reason: 'Guardar el relleno rompería la aritmética del siguiente y cerraría el '
              'tipo en 9999, que es el mismo error que guardar un importe con el símbolo '
              'adentro.');
    });

    test('el cliente va y vuelve completo', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('María Rodríguez', whatsapp: '8888-8888', correo: 'maria@correo.com');

      final Cliente? leido = await clientes.porId('uuid-María Rodríguez');

      expect(leido, isNotNull);
      expect(leido!.nombre, 'María Rodríguez');
      expect(leido.whatsapp, '8888-8888');
      expect(leido.correo, 'maria@correo.com');
      expect(leido.codigo, const CodigoCliente(1));
    });

    test('el instante leído es igual al guardado, con == y no con isAfter', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('Alguien');

      final Cliente leido = (await clientes.porId('uuid-Alguien'))!;

      expect(leido.creadoEn, _alta);
      expect(leido.creadoEn.isUtc, isTrue,
          reason: 'Es el defecto que dio origen a MarcaDeTiempo: el mismo instante en hora '
              'local pasa con isAfter y falla con ==.');
    });

    test('WhatsApp y correo ausentes vuelven nulos', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('Sin datos');

      final Cliente leido = (await clientes.porId('uuid-Sin datos'))!;

      expect(leido.whatsapp, isNull);
      expect(leido.correo, isNull);
    });
  });

  group('buscar un cliente, contra base real', () {
    Future<void> tresClientes() async {
      await registrar(EquipoDelNegocio.computadora);
      await alta('Ana Pérez', whatsapp: '8888-1111', correo: 'ana@correo.com');
      await alta('Bruno Solís', whatsapp: '7777-2222', correo: 'bruno@otro.com');
      await alta('Carla Mora', whatsapp: '6666-3333');
    }

    List<String> nombres(List<Cliente> encontrados) =>
        encontrados.map((Cliente c) => c.nombre).toList();

    test('encuentra por nombre, con coincidencia parcial', () async {
      await tresClientes();

      expect(nombres(await clientes.buscar('per')), <String>['Ana Pérez']);
    });

    test('no distingue mayúsculas', () async {
      await tresClientes();

      expect(nombres(await clientes.buscar('BRUNO')), <String>['Bruno Solís']);
    });

    test('encuentra por WhatsApp y por correo', () async {
      await tresClientes();

      expect(nombres(await clientes.buscar('7777')), <String>['Bruno Solís']);
      expect(nombres(await clientes.buscar('ana@')), <String>['Ana Pérez']);
    });

    test('encuentra por código, comparándolo como texto', () async {
      await tresClientes();

      expect(nombres(await clientes.buscar('8001')), <String>['Bruno Solís']);
      expect(nombres(await clientes.buscar('800')), hasLength(3));
    });

    test('los devuelve ordenados por nombre, no por código', () async {
      await registrar(EquipoDelNegocio.computadora);
      await alta('Zulema Vega');
      await alta('Ana Pérez');

      expect(nombres(await clientes.buscar('a')), <String>['Ana Pérez', 'Zulema Vega']);
    });

    test('un cliente sin correo no rompe la búsqueda', () async {
      await tresClientes();

      expect(nombres(await clientes.buscar('Carla')), <String>['Carla Mora']);
      expect(nombres(await clientes.buscar('6666')), <String>['Carla Mora']);
    });

    test('un texto vacío no devuelve a todo el mundo', () async {
      await tresClientes();

      expect(await clientes.buscar(''), isEmpty);
      expect(await clientes.buscar('   '), isEmpty);
    });

    test('escribir % o _ no lista el padrón entero', () async {
      await tresClientes();

      expect(await clientes.buscar('%'), isEmpty);
      expect(await clientes.buscar('_'), isEmpty);
    });

    test('encuentra sin tildes lo que está escrito con tildes', () async {
      await tresClientes();

      expect(nombres(await clientes.buscar('perez')), <String>['Ana Pérez']);
      expect(nombres(await clientes.buscar('solis')), <String>['Bruno Solís']);
    });

    test('y también al revés: con tilde encuentra lo escrito sin ella', () async {
      await registrar(EquipoDelNegocio.computadora);
      await alta('Ana Perez');

      expect(nombres(await clientes.buscar('Pérez')), <String>['Ana Perez']);
    });

    test('la eñe NO se pliega: Muñoz y Munoz son apellidos distintos', () async {
      await registrar(EquipoDelNegocio.computadora);
      await alta('Ana Muñoz');
      await alta('Bruno Munoz');

      expect(nombres(await clientes.buscar('muñoz')), <String>['Ana Muñoz']);
      expect(nombres(await clientes.buscar('munoz')), <String>['Bruno Munoz']);
    });

    test('el teléfono se encuentra por sus dígitos, con o sin separadores ni 506', () async {
      await tresClientes();

      for (final String escrito in <String>['88881111', '8888 1111', '+506 8888-1111']) {
        expect(nombres(await clientes.buscar(escrito)), <String>['Ana Pérez'], reason: escrito);
      }
    });

    test('el código se encuentra como se muestra, con sus ceros', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('Ana Pérez');

      expect(nombres(await clientes.buscar('0001')), <String>['Ana Pérez']);
      expect(nombres(await clientes.buscar('1')), <String>['Ana Pérez']);
    });

    test('el padrón devuelve a todos, con todos sus datos', () async {
      await tresClientes();

      final List<Cliente> todos = await clientes.todos();

      expect(nombres(todos), unorderedEquals(<String>['Ana Pérez', 'Bruno Solís', 'Carla Mora']));
      final Cliente ana = todos.singleWhere((Cliente c) => c.nombre == 'Ana Pérez');
      expect(ana.whatsapp, '8888-1111');
      expect(ana.correo, 'ana@correo.com');
    });

    test('sin coincidencias devuelve la lista vacía, no null', () async {
      await tresClientes();

      expect(await clientes.buscar('Nadie'), isEmpty);
    });
  });

  group('editar conserva el código y el alta', () {
    test('cambia los datos y no toca ni el código ni el instante', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      final Cliente antes = await alta('María Rodríguez', whatsapp: '8888-8888');

      await ejecutor.en((UnidadDeTrabajo uow) => clientes.actualizarDatos(
            antes.conDatos(nombre: 'María R. Solano', whatsapp: '7777-7777'),
            leido: antes,
            uow: uow,
          ));
      final Cliente despues = (await clientes.porId(antes.id))!;

      expect(despues.nombre, 'María R. Solano');
      expect(despues.whatsapp, '7777-7777');
      expect(despues.codigo, antes.codigo);
      expect(despues.creadoEn, antes.creadoEn);
    });
  });

  group('corregir sin pisar lo de otra ventana', () {
    late Directory carpeta;
    late Database una;
    late Database otra;

    Future<Database> conectar() => databaseFactoryFfi.openDatabase(
          '${carpeta.path}/dos.db',
          options: OpenDatabaseOptions(
            version: Esquema.version,
            onCreate: Esquema.crear,
            onUpgrade: Esquema.migrar,
            singleInstance: false,
          ),
        );

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
      una = await conectar();
      otra = await conectar();
      await una.insert('clientes', <String, Object?>{
        'id': 'id-ana',
        'codigo': 7,
        'nombre': 'Ana Pérez',
        'creado_en': 0,
      });
    });

    tearDown(() async {
      await una.close();
      await otra.close();
      await carpeta.delete(recursive: true);
    });

    EditarCliente editarEn(Database base, {Bitacora? bitacora}) => EditarCliente(
          repositorio: RepositorioClientesSqlite(base),
          bitacora: bitacora ?? BitacoraSqlite(base),
          ejecutor: EjecutorDeTransacciones(MotorTransaccionalSqlite(base)),
          reloj: RelojFijo(_alta),
          identificadores: GeneradorEnSecuencia(base == una ? 1 : 100),
        );

    Future<PermisoSimple> permiso() async => await ControlDeAcceso(
          repositorioUsuarios: RepositorioUsuariosEnMemoria(),
          segundoFactor: SegundoFactorFalso(ResultadoSegundoFactor.concedido),
          bitacora: BitacoraEnMemoria(),
          reloj: RelojFijo(_alta),
          identificadores: GeneradorEnSecuencia(),
          autenticacion: Autenticacion(DerivadorFalso()),
        ).autorizar(
          const Sesion(idUsuario: 'id-ana-v', nombre: 'v', rol: Rol.colaboradora),
          Accion.administrarClientes,
        ) as PermisoSimple;

    Future<Cliente> leer(Database base) async =>
        (await RepositorioClientesSqlite(base).porId('id-ana'))!;

    Future<Cliente> corregir(Database base, Cliente leido, String whatsapp,
            {Bitacora? bitacora}) async =>
        editarEn(base, bitacora: bitacora).ejecutar(await permiso(), 'id-ana-v', leido,
            DatosDeCliente(nombre: leido.nombre, whatsapp: whatsapp));

    test('la segunda corrección no pisa a la primera, y trae lo actual', () async {
      final Cliente enUna = await leer(una);
      final Cliente enOtra = await leer(otra);
      await corregir(otra, enOtra, '6000-0000');

      await expectLater(
        corregir(una, enUna, '7000-0000'),
        throwsA(isA<ClienteCambiado>()
            .having((ClienteCambiado f) => f.actual.whatsapp, 'actual', '6000-0000')),
      );

      expect((await leer(una)).whatsapp, '6000-0000');
      expect(await una.query('bitacora'), hasLength(1));

      await corregir(una, await leer(una), '7000-0000');
      expect((await leer(otra)).whatsapp, '7000-0000');
      expect(await una.query('bitacora'), hasLength(2));
    });

    test('cada corrección avanza la marca y recuerda las que reemplazó', () async {
      Future<Set<DateTime>> previas() async =>
          VersionesPrevias.leer((await una.query('clientes')).single['versiones_previas']);
      final Cliente alta = await leer(una);
      expect(alta.modificadoEn, isNull);

      await corregir(una, alta, '6000-0000');
      expect((await leer(una)).modificadoEn, _alta);
      expect(await previas(), <DateTime>{alta.creadoEn});

      await corregir(otra, await leer(otra), '7000-0000');
      expect((await leer(una)).modificadoEn, _alta.add(const Duration(milliseconds: 1)));
      expect(await previas(), <DateTime>{alta.creadoEn, _alta});
    });

    test('si la otra lo cambió y lo dejó como estaba, tampoco se pisa', () async {
      final Cliente enUna = await leer(una);
      final int corregido = _alta.add(const Duration(days: 1)).millisecondsSinceEpoch;
      await otra.update('clientes', <String, Object?>{'modificado_en': corregido});

      await expectLater(corregir(una, enUna, '7000-0000'), throwsA(isA<ClienteCambiado>()));

      final Cliente alDia = await leer(una);
      await otra.update('clientes', <String, Object?>{'modificado_en': corregido + 1});
      await expectLater(corregir(una, alDia, '7000-0000'), throwsA(isA<ClienteCambiado>()));
      expect((await una.query('clientes')).single['modificado_en'], corregido + 1);
    });

    test('el alta guarda la marca que traiga', () async {
      final DateTime cuando = _alta.add(const Duration(days: 3));
      await EjecutorDeTransacciones(MotorTransaccionalSqlite(una)).en(
        (UnidadDeTrabajo uow) => RepositorioClientesSqlite(una).guardar(
          Cliente(
            id: 'id-beto',
            codigo: const CodigoCliente(8),
            nombre: 'Beto',
            creadoEn: _alta,
            modificadoEn: cuando,
          ),
          uow,
        ),
      );

      expect((await RepositorioClientesSqlite(una).porId('id-beto'))!.modificadoEn, cuando);
    });

    for (final (String campo, String valor) in <(String, String)>[
      ('nombre', 'Ana Pérez Rojas'),
      ('correo', 'ana@correo.example'),
    ]) {
      test('si la otra cambió solo el $campo, tampoco se pisa', () async {
        final Cliente enUna = await leer(una);
        await otra.update('clientes', <String, Object?>{campo: valor});

        await expectLater(corregir(una, enUna, '7000-0000'), throwsA(isA<ClienteCambiado>()));

        expect((await una.query('clientes')).single[campo], valor);
        expect((await leer(una)).whatsapp, isNull);
      });
    }

    for (final (String? whatsapp, String? correo) in <(String?, String?)>[
      (null, null),
      ('8888-0000', null),
      (null, 'ana@correo.example'),
      ('8888-0000', 'ana@correo.example'),
    ]) {
      test('leído con WhatsApp $whatsapp y correo $correo: entra si nada cambió y no pisa', () async {
        await una.update('clientes', <String, Object?>{'whatsapp': whatsapp, 'correo': correo});
        final Cliente leido = await leer(una);
        for (final (String campo, String? valor) in <(String, String?)>[
          ('whatsapp', whatsapp == null ? '6000-0000' : null),
          ('correo', correo == null ? 'otra@correo.example' : null),
        ]) {
          final Object? como = (await una.query('clientes')).single[campo];
          await otra.update('clientes', <String, Object?>{campo: valor});
          await expectLater(corregir(una, leido, '7000-0000'), throwsA(isA<ClienteCambiado>()));
          await otra.update('clientes', <String, Object?>{campo: como});
        }

        await corregir(una, leido, '7000-0000');
        expect((await leer(una)).whatsapp, '7000-0000');
      });

      test('con WhatsApp $whatsapp y correo $correo no viaja ningún nulo en la condición', () async {
        final _EscrituraAnotada anotada = _EscrituraAnotada();
        final Cliente leido = Cliente(
          id: 'id-ana',
          codigo: const CodigoCliente(7),
          nombre: 'Ana Pérez',
          whatsapp: whatsapp,
          correo: correo,
          creadoEn: _alta,
        );
        await EjecutorDeTransacciones(_MotorSobre(anotada)).en(
          (UnidadDeTrabajo uow) => RepositorioClientesSqlite(una)
              .actualizarDatos(leido.conDatos(nombre: 'Ana'), leido: leido, uow: uow),
        );

        expect(anotada.argumentos, <Object?>['id-ana', 'Ana Pérez', ?whatsapp, ?correo]);
      });
    }

    test('corregir un cliente que ya no está lo dice', () async {
      final Cliente leido = await leer(una);
      await otra.delete('clientes');

      await expectLater(corregir(una, leido, '7000-0000'), throwsA(isA<ClienteNoEncontrado>()));
      expect(await una.query('bitacora'), isEmpty);
    });

    test('si la bitácora falla, no se corrige', () async {
      final BitacoraEnMemoria rota = BitacoraEnMemoria()..falla = true;

      await expectLater(
        corregir(una, await leer(una), '7000-0000', bitacora: rota),
        throwsStateError,
      );

      expect((await leer(otra)).whatsapp, isNull);
    });
  });

  group('el código no se reutiliza', () {
    test('quitar una fila no devuelve su código a la cuenta', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('Primero');
      final Cliente segundo = await alta('Segundo');
      await alta('Tercero');

      await db.delete('clientes', where: 'id = ?', whereArgs: <Object?>[segundo.id]);

      expect((await pedirCodigo()).valor, 4,
          reason: 'Con COUNT(*) + 1 el siguiente habría sido el 3, que es el código que quedó '
              'libre. El contador vive en `secuencias` justamente para que no dependa de '
              'cuántas filas hay.');
    });
  });

  group('el tramo agotado, contra base real', () {
    Future<void> llevarAlUltimo(int hasta) => db.update(
          'secuencias',
          <String, Object?>{'ultimo_asignado': hasta},
          where: 'serie = ?',
          whereArgs: <Object?>[SecuenciaDeClientesSqlite.clave],
        );

    test('con el último todavía sin entregar, se entrega', () async {
      await registrar(EquipoDelNegocio.computadora);
      await llevarAlUltimo(9998);

      expect((await pedirCodigo()).valor, 9999,
          reason: 'Mientras quede uno el tramo no está agotado: ese último se entrega y es '
              'válido. Un error de uno acá regala o roba un código.');
    });

    test('con el último ya entregado, se rechaza', () async {
      await registrar(EquipoDelNegocio.computadora);
      await llevarAlUltimo(9999);

      final ResultadoDeCodigo resultado =
          await ejecutor.en((UnidadDeTrabajo uow) => codigos.siguiente(uow));

      expect(resultado, isA<TramoDeClientesAgotado>());
      final String motivo = (resultado as TramoDeClientesAgotado).motivo;
      expect(motivo.toLowerCase(), contains('soporte'));
      expect(motivo.toLowerCase(), isNot(contains('ampliar')),
          reason: 'Ampliar el rango no existe en la aplicación: la decisión lo descartó. '
              'Prometerlo deja a Rafael buscando un botón que no está.');
    });

    test('rechazar no consume ni deja el contador tocado', () async {
      await registrar(EquipoDelNegocio.computadora);
      await llevarAlUltimo(9999);

      await ejecutor.en((UnidadDeTrabajo uow) => codigos.siguiente(uow));

      final List<Map<String, Object?>> fila = await db.query(
        'secuencias',
        where: 'serie = ?',
        whereArgs: <Object?>[SecuenciaDeClientesSqlite.clave],
      );
      expect(fila.single['ultimo_asignado'], 9999);
    });
  });

  group('la transacción', () {
    test('si el alta falla después de tomar el código, el código no se quema', () async {
      await registrar(EquipoDelNegocio.celularRafael);

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          await codigos.siguiente(uow);
          throw StateError('el alta falló después de tomar el código');
        }),
        throwsA(isA<StateError>()),
      );

      expect((await pedirCodigo()).valor, 1,
          reason: 'El avance tiene que volver a donde estaba. Si no, un corte de energía '
              'entre tomar el código y guardar deja un código quemado.');
    }, timeout: const Timeout(Duration(seconds: 20)));

    test('si el guardado viola una restricción, no queda ni cliente ni avance', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('Primero');

      await expectLater(
        ejecutor.en((UnidadDeTrabajo uow) async {
          await codigos.siguiente(uow);

          await clientes.guardar(
            Cliente(
              id: 'uuid-Primero',
              codigo: const CodigoCliente(999),
              nombre: 'Repetido',
              creadoEn: _alta,
            ),
            uow,
          );
        }),
        throwsA(isA<DatabaseException>()),
      );

      expect(await db.query('clientes'), hasLength(1));
      expect((await pedirCodigo()).valor, 2);
    }, timeout: const Timeout(Duration(seconds: 20)));
  });

  group('dos equipos no producen el mismo código', () {
    test('la restricción de unicidad hace ruido si alguna vez chocaran', () async {
      await registrar(EquipoDelNegocio.celularRafael);
      await alta('Primero');

      await expectLater(
        db.insert('clientes', <String, Object?>{
          'id': 'otro-uuid',
          'codigo': 1,
          'nombre': 'Entrante de otro equipo',
          'creado_en': 0,
        }),
        throwsA(isA<DatabaseException>()),
        reason: 'Es defensa en profundidad, no la garantía: la garantía la dan los tramos '
            'disjuntos. Esto existe para que, si dos equipos eligieron el mismo tramo, la '
            'sincronización falle ruidosamente en vez de dejar dos clientes con el mismo '
            'código. Detectarlo es la historia.',
      );
    });
  });

  group('la migración conserva lo anterior', () {
    late Directory carpeta;

    setUp(() async {
      carpeta = await Directory.systemTemp.createTemp('fertelotrae-prueba');
    });

    tearDown(() async => carpeta.delete(recursive: true));

    Future<Database> abrirEnLaVersionAnterior(String ruta) =>
        databaseFactoryFfi.openDatabase(
          ruta,
          options: OpenDatabaseOptions(
            version: 2,

            onCreate: Esquema.crear,
          ),
        );

    Future<Database> abrirMigrando(String ruta) => databaseFactoryFfi.openDatabase(
          ruta,
          options: OpenDatabaseOptions(
            version: Esquema.version,
            onCreate: Esquema.crear,
            onUpgrade: Esquema.migrar,
          ),
        );

    test('un equipo que ya venía andando conserva sus datos y estrena la cuenta', () async {
      final String ruta = '${carpeta.path}/prueba.db';

      final Database vieja = await abrirEnLaVersionAnterior(ruta);
      await vieja.insert('dispositivo', <String, Object?>{
        'id': 'uuid-equipo',
        'unico': 1,
        'equipo': EquipoDelNegocio.celularGabriela.clave,
        'bloque_desde': 5000,
        'bloque_hasta': 7999,
      });
      await vieja.insert('secuencias',
          <String, Object?>{'serie': 'factura', 'ultimo_asignado': 5017});
      await vieja.insert('secuencias',
          <String, Object?>{'serie': 'cotizacion', 'ultimo_asignado': 4999});
      await vieja.close();

      final Database nueva = await abrirMigrando(ruta);

      final List<Map<String, Object?>> secuencias = await nueva.query('secuencias');
      expect(secuencias, hasLength(3));
      expect(
        secuencias.firstWhere((Map<String, Object?> f) => f['serie'] == 'factura')[
            'ultimo_asignado'],
        5017,
        reason: 'La numeración que ya venía andando no se puede reiniciar al migrar.',
      );
      expect(
        secuencias.firstWhere((Map<String, Object?> f) =>
            f['serie'] == SecuenciaDeClientesSqlite.clave)['ultimo_asignado'],
        4999,
        reason: 'La semilla sale de bloque_desde - 1, leído de la fila del dispositivo.',
      );

      const SecuenciaDeClientesSqlite deLaNueva = SecuenciaDeClientesSqlite();
      final EjecutorDeTransacciones ejecutorNuevo =
          EjecutorDeTransacciones(MotorTransaccionalSqlite(nueva));
      final ResultadoDeCodigo primero =
          await ejecutorNuevo.en((UnidadDeTrabajo uow) => deLaNueva.siguiente(uow));

      expect((primero as CodigoAsignado).codigo.presentado, '5000');
      await nueva.close();
    });

    test('una instalación que nunca se abrió no estrena la cuenta con un tramo inventado',
        () async {
      final String ruta = '${carpeta.path}/vacia.db';

      final Database vieja = await abrirEnLaVersionAnterior(ruta);
      expect(await vieja.query('dispositivo'), isEmpty);
      await vieja.close();

      final Database nueva = await abrirMigrando(ruta);

      expect(await nueva.query('secuencias'), isEmpty,
          reason: 'Sin dispositivo no hay tramo del que sacar la semilla. Insertar la fila '
              'igual sería inventar el punto de partida de una numeración, que es justo lo '
              'que la decisión dice que la aplicación no puede hacer.');
      expect(await nueva.query('clientes'), isEmpty);
      await nueva.close();
    });

    test('los usuarios y la bitácora sobreviven a la migración', () async {
      final String ruta = '${carpeta.path}/con-datos.db';

      final Database vieja = await abrirEnLaVersionAnterior(ruta);
      await vieja.insert('bitacora', <String, Object?>{
        'id': 'asiento-1',
        'momento': 1750000000000,
        'autor_id': 'id-rafael',
        'tipo': 'sesion.iniciada',
        'detalle': 'entró rafael',
      });
      await vieja.close();

      final Database nueva = await abrirMigrando(ruta);

      expect(await nueva.query('bitacora'), hasLength(1));
      await nueva.close();
    });
  });
}

/// Una conexión que solo anota con qué condición le pidieron actualizar.
class _EscrituraAnotada implements DatabaseExecutor {
  List<Object?>? argumentos;

  /// Las versiones reemplazadas se leen antes de escribir.
  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async =>
      <Map<String, Object?>>[];

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    argumentos = whereArgs;
    return 1;
  }

  @override
  Object? noSuchMethod(Invocation llamada) =>
      throw UnimplementedError('esta conexión no hace ${llamada.memberName}');
}

class _MotorSobre implements MotorTransaccional {
  _MotorSobre(this._contexto);

  final Object _contexto;

  @override
  Future<T> enTransaccion<T>(Future<T> Function(Object contexto) trabajo) => trabajo(_contexto);
}
