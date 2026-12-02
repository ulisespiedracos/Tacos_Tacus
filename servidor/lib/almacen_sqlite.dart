/// Base de datos relacional del sitio S1 (servidor), en SQLite.
///
/// Implementa el esquema global del documento de diseño. El servidor conserva el
/// estado en memoria (clase Negocio) y escribe en esta base solo lo que cambió,
/// dentro de una transacción, después de cada acción.
library;

import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'package:tacos/models/cuentamodel.dart';
import 'package:tacos/models/productomodel.dart';
import 'package:tacos/nucleo/negocio.dart';

const _esquema = '''
CREATE TABLE IF NOT EXISTS producto (
  id_producto VARCHAR(12) PRIMARY KEY,
  nombre      VARCHAR(60) NOT NULL,
  precio      NUMERIC(8,2) NOT NULL CHECK (precio > 0),
  categoria   VARCHAR(30) NOT NULL,
  activo      BOOLEAN NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS mesa (
  numero CHAR(2) PRIMARY KEY
);

CREATE TABLE IF NOT EXISTS cuenta (
  id_cuenta          VARCHAR(12) PRIMARY KEY,
  numero_mesa        CHAR(2) REFERENCES mesa(numero),
  nombre_cliente     VARCHAR(40),
  para_llevar        BOOLEAN NOT NULL,
  estado             VARCHAR(10) NOT NULL CHECK (estado IN ('abierta','pagada','cancelada')),
  abierta_en         TIMESTAMP NOT NULL,
  cerrada_en         TIMESTAMP,
  motivo_cancelacion VARCHAR(40),
  CHECK ((para_llevar AND nombre_cliente IS NOT NULL AND numero_mesa IS NULL)
      OR (NOT para_llevar AND numero_mesa IS NOT NULL)),
  CHECK ((estado = 'cancelada') = (motivo_cancelacion IS NOT NULL))
);
-- Una mesa solo puede tener una cuenta abierta a la vez.
CREATE UNIQUE INDEX IF NOT EXISTS ux_cuenta_mesa_abierta ON cuenta(numero_mesa) WHERE estado = 'abierta';

CREATE TABLE IF NOT EXISTS pago (
  id_cuenta      VARCHAR(12) PRIMARY KEY REFERENCES cuenta(id_cuenta),
  metodo         VARCHAR(8) NOT NULL CHECK (metodo IN ('efectivo','tarjeta')),
  monto_recibido NUMERIC(8,2) NOT NULL,
  ticket         INTEGER NOT NULL UNIQUE,
  fecha_pago     TIMESTAMP NOT NULL
);

CREATE TABLE IF NOT EXISTS comanda (
  id_comanda   VARCHAR(12) PRIMARY KEY,
  id_cuenta    VARCHAR(12) NOT NULL REFERENCES cuenta(id_cuenta),
  numero       INTEGER NOT NULL UNIQUE,
  etiqueta     VARCHAR(40) NOT NULL,
  para_llevar  BOOLEAN NOT NULL,
  estado       VARCHAR(10) NOT NULL CHECK (estado IN ('pendiente','preparando','listo','entregada','cancelada')),
  creada       TIMESTAMP NOT NULL,
  entregada_en TIMESTAMP
);
CREATE INDEX IF NOT EXISTS ix_comanda_estado ON comanda(estado);

CREATE TABLE IF NOT EXISTS linea_comanda (
  id_comanda  VARCHAR(12) REFERENCES comanda(id_comanda),
  renglon     SMALLINT,
  id_producto VARCHAR(12) NOT NULL REFERENCES producto(id_producto),
  nombre      VARCHAR(60) NOT NULL,
  precio      NUMERIC(8,2) NOT NULL,
  cantidad    SMALLINT NOT NULL CHECK (cantidad > 0),
  notas       VARCHAR(80) NOT NULL DEFAULT '',
  PRIMARY KEY (id_comanda, renglon)
);

CREATE TABLE IF NOT EXISTS configuracion (
  id           SMALLINT PRIMARY KEY CHECK (id = 1),
  numero_mesas SMALLINT NOT NULL CHECK (numero_mesas BETWEEN 1 AND 30),
  hora_corte   CHAR(5) NOT NULL,
  pin_hash     CHAR(64) NOT NULL,
  dia_cerrado  BOOLEAN NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS cierre_dia (
  id_cierre       INTEGER PRIMARY KEY,
  fecha           DATE NOT NULL,
  cerrado_en      TIMESTAMP NOT NULL,
  automatico      BOOLEAN NOT NULL DEFAULT 0,
  ventas          NUMERIC(10,2) NOT NULL,
  efectivo        NUMERIC(10,2) NOT NULL,
  tarjeta         NUMERIC(10,2) NOT NULL,
  cuentas         INTEGER NOT NULL,
  cancelaciones   INTEGER NOT NULL,
  monto_cancelado NUMERIC(10,2) NOT NULL
);

-- Datos técnicos del servidor: contadores, jornada y ventas previas de la demostración.
CREATE TABLE IF NOT EXISTS estado_interno (
  clave TEXT PRIMARY KEY,
  valor TEXT NOT NULL
);
''';

class AlmacenSqlite {
  AlmacenSqlite._(this._db, this.ruta) {
    _db.execute('PRAGMA foreign_keys = ON');
    _db.execute(_esquema);
  }

  /// Abre (o crea) la base en [ruta].
  factory AlmacenSqlite.abrir(String ruta) => AlmacenSqlite._(sqlite3.open(ruta), ruta);

  /// Base temporal para pruebas.
  factory AlmacenSqlite.enMemoria() => AlmacenSqlite._(sqlite3.openInMemory(), ':memory:');

  final Database _db;
  final String ruta;

  void cerrar() => _db.close();

  bool get estaVacia => _db.select('SELECT 1 FROM configuracion').isEmpty;

  /// Consulta de solo lectura, útil para pruebas y revisión.
  ResultSet consultar(String sql, [List<Object?> parametros = const []]) => _db.select(sql, parametros);

  // ------------------------------------------------------------- escritura
  void guardar(Cambios c, Negocio negocio) {
    if (c.vacio) return;
    _db.execute('BEGIN');
    try {
      for (final p in c.productos) {
        _producto(p);
      }
      if (c.config) _configuracion(negocio);
      for (final cuenta in c.cuentas) {
        _cuenta(cuenta);
      }
      for (final cierre in c.cierres) {
        _cierre(cierre);
      }
      if (c.interno) _interno(negocio);
      _db.execute('COMMIT');
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _producto(Producto p) {
    _db.execute('''
      INSERT INTO producto (id_producto, nombre, precio, categoria, activo) VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(id_producto) DO UPDATE SET nombre = excluded.nombre, precio = excluded.precio,
        categoria = excluded.categoria, activo = excluded.activo
    ''', [p.id, p.nombre, p.precio, p.categoria, p.activo ? 1 : 0]);
  }

  void _configuracion(Negocio n) {
    for (var i = 1; i <= n.numeroMesas; i++) {
      _db.execute('INSERT OR IGNORE INTO mesa (numero) VALUES (?)', [i.toString().padLeft(2, '0')]);
    }
    _db.execute('''
      INSERT INTO configuracion (id, numero_mesas, hora_corte, pin_hash, dia_cerrado) VALUES (1, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET numero_mesas = excluded.numero_mesas, hora_corte = excluded.hora_corte,
        pin_hash = excluded.pin_hash, dia_cerrado = excluded.dia_cerrado
    ''', [n.numeroMesas, n.horaCorte, n.pinHash, n.diaCerrado ? 1 : 0]);
  }

  void _cuenta(Cuenta c) {
    if (!c.paraLlevar) _db.execute('INSERT OR IGNORE INTO mesa (numero) VALUES (?)', [c.etiqueta]);
    _db.execute('''
      INSERT INTO cuenta (id_cuenta, numero_mesa, nombre_cliente, para_llevar, estado, abierta_en, cerrada_en, motivo_cancelacion)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id_cuenta) DO UPDATE SET estado = excluded.estado, cerrada_en = excluded.cerrada_en,
        motivo_cancelacion = excluded.motivo_cancelacion
    ''', [
      c.id,
      c.paraLlevar ? null : c.etiqueta,
      c.paraLlevar ? c.etiqueta : null,
      c.paraLlevar ? 1 : 0,
      c.estado.name,
      c.abiertaEn.toIso8601String(),
      c.cerradaEn?.toIso8601String(),
      c.motivoCancelacion,
    ]);
    if (c.estado == EstadoCuenta.pagada) {
      _db.execute('''
        INSERT OR REPLACE INTO pago (id_cuenta, metodo, monto_recibido, ticket, fecha_pago) VALUES (?, ?, ?, ?, ?)
      ''', [c.id, c.metodo!.name, c.recibido, c.ticket, c.cerradaEn!.toIso8601String()]);
    }
    for (final com in c.comandas) {
      _db.execute('''
        INSERT INTO comanda (id_comanda, id_cuenta, numero, etiqueta, para_llevar, estado, creada, entregada_en)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(id_comanda) DO UPDATE SET estado = excluded.estado, entregada_en = excluded.entregada_en
      ''', [
        com.id, c.id, com.numero, com.etiqueta, com.paraLlevar ? 1 : 0, com.estado.name,
        com.creada!.toIso8601String(), com.entregadaEn?.toIso8601String(),
      ]);
      // Las líneas se reescriben completas: una edición puede cambiar cuántas hay.
      _db.execute('DELETE FROM linea_comanda WHERE id_comanda = ?', [com.id]);
      for (var i = 0; i < com.lineas.length; i++) {
        final l = com.lineas[i];
        _db.execute('''
          INSERT INTO linea_comanda (id_comanda, renglon, id_producto, nombre, precio, cantidad, notas)
          VALUES (?, ?, ?, ?, ?, ?, ?)
        ''', [com.id, i + 1, l.productoId, l.nombre, l.precio, l.cantidad, l.notas]);
      }
    }
  }

  void _cierre(CierreDia c) {
    _db.execute('''
      INSERT OR REPLACE INTO cierre_dia
        (id_cierre, fecha, cerrado_en, automatico, ventas, efectivo, tarjeta, cuentas, cancelaciones, monto_cancelado)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ''', [c.id, c.fecha, c.cerradoEn.toIso8601String(), c.automatico ? 1 : 0, c.ventas, c.efectivo, c.tarjeta, c.cuentas, c.cancelaciones, c.montoCancelado]);
  }

  void _interno(Negocio n) {
    for (final e in n.internos().entries) {
      _db.execute('INSERT OR REPLACE INTO estado_interno (clave, valor) VALUES (?, ?)', [e.key, jsonEncode(e.value)]);
    }
  }

  // --------------------------------------------------------------- lectura
  /// Reconstruye el estado. Devuelve null si la base está vacía.
  /// Solo carga las cuentas cerradas de la jornada en curso: el resto es historial
  /// que queda en la base para los reportes.
  Negocio? cargar() {
    final config = _db.select('SELECT * FROM configuracion WHERE id = 1');
    if (config.isEmpty) return null;
    final cfg = config.first;

    final internos = {
      for (final f in _db.select('SELECT clave, valor FROM estado_interno')) f['clave'] as String: jsonDecode(f['valor'] as String),
    };
    final inicio = DateTime.tryParse('${internos['inicioJornada']}') ?? DateTime.fromMillisecondsSinceEpoch(0);

    final cuentas = _db.select(
      "SELECT * FROM cuenta WHERE estado = 'abierta' OR cerrada_en > ? ORDER BY abierta_en",
      [inicio.toIso8601String()],
    );
    final abiertas = <Map<String, dynamic>>[];
    final cerradas = <Map<String, dynamic>>[];
    for (final c in cuentas) {
      final mapa = _cuentaComoMapa(c);
      (c['estado'] == 'abierta' ? abiertas : cerradas).add(mapa);
    }

    return Negocio.desdeMapa({
      'numeroMesas': cfg['numero_mesas'],
      'horaCorte': cfg['hora_corte'],
      'diaCerrado': cfg['dia_cerrado'] == 1,
      'pinHash': cfg['pin_hash'],
      'productos': [
        for (final p in _db.select('SELECT * FROM producto ORDER BY rowid'))
          {'id': p['id_producto'], 'nombre': p['nombre'], 'precio': p['precio'], 'categoria': p['categoria'], 'activo': p['activo'] == 1},
      ],
      'abiertas': abiertas,
      'cerradas': cerradas,
      'cierres': [
        for (final c in _db.select('SELECT * FROM cierre_dia ORDER BY id_cierre'))
          {
            'id': c['id_cierre'], 'fecha': c['fecha'], 'cerradoEn': c['cerrado_en'], 'automatico': c['automatico'],
            'ventas': c['ventas'], 'efectivo': c['efectivo'], 'tarjeta': c['tarjeta'], 'cuentas': c['cuentas'],
            'cancelaciones': c['cancelaciones'], 'montoCancelado': c['monto_cancelado'],
          },
      ],
      'siguienteComanda': internos['siguienteComanda'],
      'siguienteTicket': internos['siguienteTicket'],
      'siguienteId': internos['siguienteId'],
      'inicioJornada': internos['inicioJornada'],
      'base': internos['base'],
    });
  }

  Map<String, dynamic> _cuentaComoMapa(Row c) {
    final pago = _db.select('SELECT * FROM pago WHERE id_cuenta = ?', [c['id_cuenta']]);
    final comandas = _db.select('SELECT * FROM comanda WHERE id_cuenta = ? ORDER BY numero', [c['id_cuenta']]);
    final paraLlevar = c['para_llevar'] == 1;
    return {
      'id': c['id_cuenta'],
      'etiqueta': paraLlevar ? c['nombre_cliente'] : c['numero_mesa'],
      'paraLlevar': paraLlevar,
      'abiertaEn': c['abierta_en'],
      'estado': c['estado'],
      'cerradaEn': c['cerrada_en'],
      'motivoCancelacion': c['motivo_cancelacion'],
      if (pago.isNotEmpty) ...{
        'metodo': pago.first['metodo'],
        'recibido': pago.first['monto_recibido'],
        'ticket': pago.first['ticket'],
      },
      'comandas': [
        for (final m in comandas)
          {
            'id': m['id_comanda'],
            'numero': m['numero'],
            'cuentaId': m['id_cuenta'],
            'etiqueta': m['etiqueta'],
            'paraLlevar': m['para_llevar'] == 1,
            'estado': m['estado'],
            'creada': m['creada'],
            'entregadaEn': m['entregada_en'],
            'lineas': [
              for (final l in _db.select('SELECT * FROM linea_comanda WHERE id_comanda = ? ORDER BY renglon', [m['id_comanda']]))
                {'productoId': l['id_producto'], 'nombre': l['nombre'], 'precio': l['precio'], 'cantidad': l['cantidad'], 'notas': l['notas']},
            ],
          },
      ],
    };
  }

  // -------------------------------------------------------------- respaldo
  /// Copia consistente de la base en [carpeta] (sitio S5). Conserva las últimas [conservar].
  String respaldar(String carpeta, {int conservar = 10, DateTime? ahora}) {
    final t = ahora ?? DateTime.now();
    String d(int n, [int w = 2]) => n.toString().padLeft(w, '0');
    final nombre = 'tacos_${t.year}${d(t.month)}${d(t.day)}_${d(t.hour)}${d(t.minute)}${d(t.second)}.db';
    Directory(carpeta).createSync(recursive: true);
    final destino = '$carpeta${Platform.pathSeparator}$nombre';
    if (File(destino).existsSync()) File(destino).deleteSync();
    _db.execute('VACUUM INTO ?', [destino]);
    final copias = Directory(carpeta)
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'tacos_\d{8}_\d{6}\.db$').hasMatch(f.path))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final vieja in copias.take((copias.length - conservar).clamp(0, copias.length))) {
      vieja.deleteSync();
    }
    return destino;
  }

  /// Reemplaza la base en [rutaBase] por una copia de respaldo. La actual se
  /// guarda con extensión .anterior por si hace falta volver.
  static void restaurar(String respaldo, String rutaBase) {
    if (!File(respaldo).existsSync()) throw ArgumentError('No existe el respaldo $respaldo');
    final base = File(rutaBase);
    if (base.existsSync()) base.copySync('$rutaBase.anterior');
    File(respaldo).copySync(rutaBase);
  }
}
