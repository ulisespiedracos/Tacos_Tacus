enum EstadoComanda { pendiente, preparando, listo, entregada, cancelada }

/// Una linea de la comanda guarda una copia del nombre y el precio del
/// producto al momento de pedir, para que cambiar el menu no altere ventas pasadas.
class LineaComanda {
  final String productoId;
  final String nombre;
  final double precio;
  final int cantidad;
  final String notas;

  LineaComanda({
    required this.productoId,
    required this.nombre,
    required this.precio,
    required this.cantidad,
    this.notas = '',
  });

  double get subtotal => precio * cantidad;

  LineaComanda copyWith({int? cantidad, String? notas}) => LineaComanda(
        productoId: productoId,
        nombre: nombre,
        precio: precio,
        cantidad: cantidad ?? this.cantidad,
        notas: notas ?? this.notas,
      );

  Map<String, dynamic> toMap() => {
        'productoId': productoId,
        'nombre': nombre,
        'precio': precio,
        'cantidad': cantidad,
        'notas': notas,
      };

  factory LineaComanda.fromMap(Map<String, dynamic> map) => LineaComanda(
        productoId: map['productoId'] ?? '',
        nombre: map['nombre'] ?? '',
        precio: (map['precio'] ?? 0).toDouble(),
        cantidad: map['cantidad'] ?? 1,
        notas: map['notas'] ?? '',
      );
}

class Comanda {
  final String id;
  final int numero;
  final String cuentaId;
  // Mesa numerada ("04") o nombre del cliente si es para llevar.
  final String etiqueta;
  final bool paraLlevar;
  final EstadoComanda estado;
  final DateTime? creada;
  final DateTime? entregadaEn;
  final List<LineaComanda> lineas;

  Comanda({
    required this.id,
    this.numero = 0,
    required this.cuentaId,
    required this.etiqueta,
    required this.paraLlevar,
    required this.estado,
    required this.creada,
    this.entregadaEn,
    required this.lineas,
  });

  // El total no se guarda: se calcula sumando las lineas.
  double get total => lineas.fold(0, (suma, l) => suma + l.subtotal);

  int get productos => lineas.fold(0, (suma, l) => suma + l.cantidad);

  /// Una comanda sigue "en curso" hasta que se entrega o se cancela.
  bool get enCurso => estado == EstadoComanda.pendiente || estado == EstadoComanda.preparando || estado == EstadoComanda.listo;

  Comanda copyWith({EstadoComanda? estado, List<LineaComanda>? lineas, DateTime? entregadaEn}) => Comanda(
        id: id,
        numero: numero,
        cuentaId: cuentaId,
        etiqueta: etiqueta,
        paraLlevar: paraLlevar,
        estado: estado ?? this.estado,
        creada: creada,
        entregadaEn: entregadaEn ?? this.entregadaEn,
        lineas: lineas ?? this.lineas,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'numero': numero,
        'cuentaId': cuentaId,
        'etiqueta': etiqueta,
        'paraLlevar': paraLlevar,
        'estado': estado.name,
        'creada': creada?.toIso8601String(),
        'entregadaEn': entregadaEn?.toIso8601String(),
        'lineas': lineas.map((l) => l.toMap()).toList(),
      };

  factory Comanda.fromMap(Map<String, dynamic> map) {
    return Comanda(
      id: map['id'] ?? '',
      numero: map['numero'] ?? 0,
      cuentaId: map['cuentaId'] ?? '',
      etiqueta: map['etiqueta'] ?? '',
      paraLlevar: map['paraLlevar'] ?? false,
      estado: EstadoComanda.values.firstWhere(
        (e) => e.name == map['estado'],
        orElse: () => EstadoComanda.pendiente,
      ),
      // La hora la asigna el servidor.
      creada: DateTime.tryParse(map['creada'] ?? ''),
      entregadaEn: DateTime.tryParse(map['entregadaEn'] ?? ''),
      lineas: ((map['lineas'] ?? []) as List)
          .map((l) => LineaComanda.fromMap(Map<String, dynamic>.from(l)))
          .toList(),
    );
  }
}
