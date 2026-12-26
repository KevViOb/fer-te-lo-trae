/// «a», «a y b» o «a, b y c».
String enLista(List<String> cosas) => cosas.length < 2
    ? cosas.join()
    : '${cosas.sublist(0, cosas.length - 1).join(', ')} y ${cosas.last}';
