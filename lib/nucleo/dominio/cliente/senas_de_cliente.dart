import '../valor/texto_plegado.dart';
import 'buscador_de_clientes.dart';

/// Con qué se reconoce a la misma persona.
List<String> senasDeCliente({required String nombre, String? whatsapp}) {
  final String digitos = BuscadorDeClientes.digitosDe(whatsapp ?? '');
  return <String>[
    'nombre ${plegado(nombre)}',
    if (digitos.isNotEmpty) 'whatsapp $digitos',
  ];
}
