/// El día de un respaldo, en la hora de acá, como se escribe en los asientos.
String fechaDeRespaldo(DateTime momento) {
  final DateTime m = momento.toLocal();
  return '${m.day.toString().padLeft(2, '0')}/${m.month.toString().padLeft(2, '0')}/${m.year}';
}

/// La hora de un momento, en la de acá, como se escribe en los asientos.
String horaDeAsiento(DateTime momento) {
  final DateTime m = momento.toLocal();
  return '${m.hour.toString().padLeft(2, '0')}:${m.minute.toString().padLeft(2, '0')}';
}
