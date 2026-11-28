/// Elige el transporte al compilar: el navegador usa WebSocket; móvil y
/// escritorio usan socket TCP.
library;

export 'canal_tcp.dart' if (dart.library.js_interop) 'canal_ws.dart';
