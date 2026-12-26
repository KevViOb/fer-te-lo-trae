/// [que] se equivocó, y cuántas veces van si no es la primera.
String conLasSeguidas(String que, int fallos) => fallos < 2 ? que : '$que; van $fallos seguidas';
