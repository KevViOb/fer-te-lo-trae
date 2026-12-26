import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'sin_comentarios.dart';

const String _entidad = 'lib/nucleo/dominio/cliente/cliente.dart';
const String _puerto = 'lib/nucleo/aplicacion/puertos/salida/repositorio_clientes.dart';
const String _adaptador = 'lib/adaptadores/salida/persistencia/repositorio_clientes_sqlite.dart';

String _leer(String ruta) {
  final File archivo = File(ruta);
  expect(archivo.existsSync(), isTrue, reason: 'No existe $ruta');
  return archivo.readAsStringSync();
}

/// Los nombres de método declarados en un archivo, sin comentarios.
const List<String> _pantallas = <String>[
  'lib/adaptadores/entrada/control_de_periodo.dart',
  'lib/adaptadores/entrada/formulario_de_cliente.dart',

  'lib/adaptadores/entrada/detalle_de_factura.dart',
  'lib/adaptadores/entrada/fila_de_factura.dart',
  'lib/adaptadores/entrada/ancho_de_contenido.dart',
  'lib/adaptadores/entrada/tarjeta_de_fila.dart',
  'lib/adaptadores/entrada/logotipo.dart',
  'lib/adaptadores/entrada/titulo_de_barra.dart',
  'lib/adaptadores/entrada/dialogo_de_contrasena.dart',

  'lib/adaptadores/entrada/correccion_preparada.dart',
  'lib/adaptadores/entrada/dialogo_de_motivo.dart',
  'lib/adaptadores/entrada/pantalla_de_cierre_de_caja.dart',
  'lib/adaptadores/entrada/pantalla_de_clientes.dart',
  'lib/adaptadores/entrada/pantalla_de_compras.dart',
  'lib/adaptadores/entrada/pantalla_de_cotizaciones.dart',
  'lib/adaptadores/entrada/pantalla_de_deudores.dart',

  'lib/adaptadores/entrada/cobro_de_factura.dart',
  'lib/adaptadores/entrada/pantalla_de_abono_registrado.dart',
  'lib/adaptadores/entrada/pantalla_de_emision.dart',
  'lib/adaptadores/entrada/pantalla_de_facturas.dart',
  'lib/adaptadores/entrada/pantalla_de_reporte_de_cotizaciones.dart',
  'lib/adaptadores/entrada/pantalla_de_sincronizacion.dart',

  'lib/adaptadores/entrada/pantalla_de_registro.dart',
  'lib/adaptadores/entrada/textos_del_registro.dart',

  'lib/adaptadores/entrada/avance_y_resultado_de_sincronizacion.dart',
  'lib/adaptadores/entrada/textos_de_sincronizacion.dart',
  'lib/adaptadores/entrada/emparejamiento_en_pantalla.dart',

  'lib/adaptadores/entrada/aprobacion_de_equipo.dart',

  'lib/adaptadores/entrada/campo_secreto.dart',
  'lib/adaptadores/entrada/comunes_de_usuarios.dart',
  'lib/adaptadores/entrada/entrega_de_recuperacion.dart',
  'lib/adaptadores/entrada/pantalla_de_cambiar_contrasena.dart',
  'lib/adaptadores/entrada/pantalla_de_primera_contrasena.dart',
  'lib/adaptadores/entrada/pantalla_de_recuperacion.dart',
  'lib/adaptadores/entrada/pantalla_de_usuarios.dart',
  'lib/adaptadores/entrada/sin_capturas.dart',

  'lib/adaptadores/entrada/numero_escrito.dart',
  'lib/adaptadores/entrada/rastro_de_fallo.dart',

  'lib/adaptadores/entrada/aviso_de_instalacion.dart',
  'lib/adaptadores/entrada/eleccion_de_instalacion.dart',
  'lib/adaptadores/entrada/pantalla_de_numeracion.dart',
  'lib/adaptadores/entrada/pantalla_de_respaldos.dart',
  'lib/adaptadores/entrada/pantalla_de_restauracion.dart',
  'lib/adaptadores/entrada/pantallas_de_base_sin_abrir.dart',
  'lib/adaptadores/entrada/textos_de_respaldo.dart',
  'lib/adaptadores/entrada/sugerencias_de_articulo.dart',

  'lib/adaptadores/entrada/aplicacion_fer_te_lo_trae.dart',
  'lib/adaptadores/entrada/cuadricula_de_inicio.dart',
  'lib/adaptadores/entrada/forma_de_bloque.dart',
  'lib/adaptadores/entrada/modulos_de_inicio.dart',
  'lib/adaptadores/entrada/pantalla_de_inicio.dart',
  'lib/adaptadores/entrada/dependencias.dart',
  'lib/adaptadores/entrada/flujo_de_instalacion.dart',
  'lib/adaptadores/entrada/pantalla_de_ingreso.dart',
  'lib/adaptadores/entrada/pantalla_de_ingreso_con_el_equipo.dart',
  'lib/adaptadores/entrada/idioma_de_la_aplicacion.dart',
  'lib/adaptadores/entrada/boton_de_inicio.dart',
  'lib/adaptadores/entrada/una_sola_vez.dart',

  'lib/adaptadores/entrada/guardar_el_pdf.dart',

  'lib/adaptadores/entrada/aviso_de_soporte.dart',
  'lib/adaptadores/entrada/pantalla_de_diagnostico.dart',
  'lib/adaptadores/entrada/pantalla_de_ingreso_de_soporte.dart',
  'lib/adaptadores/entrada/pantalla_de_inicio_de_soporte.dart',
  'lib/adaptadores/entrada/pantalla_de_modo_soporte.dart',
  'lib/adaptadores/entrada/pantalla_del_codigo_de_soporte.dart',
  'lib/adaptadores/entrada/vigilancia_de_soporte.dart',
];

void main() {
  group('ninguna pantalla escribe colores a mano', () {
    test('no hay literales de color en las pantallas', () {
      final RegExp literal = RegExp(r'Color\(0x|Colors\.');

      for (final String ruta in _pantallas) {
        expect(
          literal.hasMatch(sinComentarios(_leer(ruta))),
          isFalse,
          reason: 'La pantalla $ruta escribe un color. Los colores salen del tema central; si '
              'una pantalla escribe el suyo, la pasada visual de la historia tiene que tocarla '
              'en vez de cambiar el tema una sola vez.',
        );
      }
    });

    test('el inventario de pantallas esta completo', () {
      final List<File> pantallasEnDisco = Directory('lib/adaptadores/entrada')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();

      expect(pantallasEnDisco, isNotEmpty, reason: 'Este inventario vino vacío, así que el recorrido de abajo no miró ni un archivo y '
            'la prueba habría pasado sin comprobar nada. Es la lección: una prueba que no puede '
            'fallar no es evidencia de nada.');

      final List<String> sinDeclarar = pantallasEnDisco
          .map((File f) => f.path.replaceAll(r'\', '/'))
          .where((String ruta) => !_pantallas.contains(ruta))
          .toList();

      expect(sinDeclarar, isEmpty,
          reason: 'Hay pantallas fuera del inventario. Una lista que no se completa sola '
              'protege lo que alguien se acordo de poner, y nada mas.');
    });
  });

  group('el código del cliente no se puede cambiar', () {
    test('la entidad no expone ninguna forma de escribir el código', () {
      final String fuente = sinComentarios(_leer(_entidad));

      expect(fuente, contains('final CodigoCliente codigo;'),
          reason: 'Un campo no final se puede reasignar desde cualquier parte del archivo.');
      expect(fuente, isNot(contains('set codigo')),
          reason: 'Un setter de código convierte el requisito en una convención que cualquiera '
              'rompe sin darse cuenta.');
    });

    test('el método que copia con datos nuevos no admite un código distinto', () {
      final String fuente = sinComentarios(_leer(_entidad));
      final RegExp firma = RegExp(r'Cliente conDatos\(([^)]*)\)');
      final RegExpMatch? encontrada = firma.firstMatch(fuente);

      expect(encontrada, isNotNull, reason: 'No se encontró la firma de conDatos');
      expect(encontrada!.group(1), isNot(contains('codigo')),
          reason: 'Si conDatos aceptara un código, editar un cliente podría cambiárselo y el '
              'requisito dejaría de estar garantizado por la forma.');
    });

    test('el puerto no ofrece una operación que actualice el código', () {
      final String fuente = sinComentarios(_leer(_puerto));

      expect(fuente, contains('actualizarDatos'));
      expect(fuente, isNot(contains('actualizarCodigo')));
    });

    test('el adaptador no escribe la columna del código al actualizar', () {
      final String fuente = sinComentarios(_leer(_adaptador));
      final int inicio = fuente.indexOf('actualizarDatos');
      expect(inicio, greaterThanOrEqualTo(0));

      final int fin = fuente.indexOf('porId', inicio);
      final String cuerpo = fuente.substring(inicio, fin > 0 ? fin : fuente.length);

      expect(cuerpo, isNot(contains("'codigo'")),
          reason: 'La sentencia de actualización no puede tocar la columna del código. Es la '
              'última barrera: aunque la entidad lo conservara, escribirlo acá lo cambiaría.');
    });
  });

  group('eliminar un cliente no existe, y es una decisión', () {
    test('el puerto no declara ninguna operación de borrado', () {
      final String fuente = sinComentarios(_leer(_puerto));

      expect(fuente, isNot(contains('eliminar')));
      expect(fuente, isNot(contains('borrar')));
    });

    test('ningún archivo del proyecto borra de la tabla de clientes', () {
      final RegExp borrado = RegExp(r'''delete\s*\(\s*['"]clientes['"]''', caseSensitive: false);
      final RegExp sql = RegExp(r'DELETE\s+FROM\s+clientes', caseSensitive: false);

      final List<File> archivos = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((File f) => f.path.endsWith('.dart'))
          .toList();

      expect(archivos, isNotEmpty, reason: 'Este inventario vino vacío, así que el recorrido de abajo no miró ni un archivo y '
            'la prueba habría pasado sin comprobar nada. Es la lección: una prueba que no puede '
            'fallar no es evidencia de nada.');

      final List<String> infractores = archivos
          .where((File f) {
            final String fuente = sinComentarios(f.readAsStringSync());
            return borrado.hasMatch(fuente) || sql.hasMatch(fuente);
          })
          .map((File f) => f.path.replaceAll(r'\', '/'))
          .toList();

      expect(
        infractores,
        isEmpty,
        reason: 'Ningún requisito autoriza eliminar un cliente. Si esta operación hace falta, '
            'es un requisito nuevo con su historia, no una línea que aparece de pasada: los '
            'datos son de los clientes de Rafael, no de Rafael, y su retención se decide.',
      );
    });
  });
}
