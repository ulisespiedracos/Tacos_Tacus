/// Protocolo de paso de mensajes entre las aplicaciones y el servidor.
///
/// Un mismo formato (objetos JSON) viaja por dos transportes:
///   · Socket TCP  (móvil y escritorio), puerto 4040. TCP entrega un flujo de
///     bytes, así que cada mensaje termina en salto de línea.
///   · WebSocket   (web), puerto 4041. El navegador no permite sockets TCP
///     puros; cada trama WebSocket ya es un mensaje completo.
///
/// Cliente → servidor
///   {"tipo":"hola","rol":"mesero","plataforma":"android"}
///   {"tipo":"accion","id":7,"accion":"enviarComanda","datos":{...}}
///   {"tipo":"ping"}
///
/// Servidor → cliente
///   {"tipo":"estado","version":12,"estado":{...}}        (a todos, tras cada cambio)
///   {"tipo":"respuesta","id":7,"ok":true,"datos":{...}}  (solo a quien pidió)
///   {"tipo":"evento","evento":"comandaNueva",...}        (a los demás)
///   {"tipo":"pong"}
library;

import 'dart:convert';

const puertoTcp = 4040;
const puertoWeb = 4041;

/// Un extremo de la conexión, sin importar el transporte.
abstract class Canal {
  /// Mensajes recibidos. Lo que no sea un objeto JSON se entrega como `null`.
  Stream<Map<String, dynamic>?> get mensajes;

  void enviar(Map<String, dynamic> mensaje);

  void cerrar();
}

String codificar(Map<String, dynamic> mensaje) => jsonEncode(mensaje);

Map<String, dynamic>? decodificar(Object? texto) {
  if (texto is! String) return null;
  try {
    final valor = jsonDecode(texto);
    return valor is Map<String, dynamic> ? valor : null;
  } on FormatException {
    return null;
  }
}
