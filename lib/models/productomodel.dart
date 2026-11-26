class Producto {
  final String id;
  final String nombre;
  final double precio;
  final String categoria;
  final bool activo;

  Producto({
    required this.id,
    required this.nombre,
    required this.precio,
    required this.categoria,
    this.activo = true,
  });

  // Mandamos el objeto a la BD
  Map<String, dynamic> toMap() {
    return {
      'nombre': nombre,
      'precio': precio,
      'categoria': categoria,
      'activo': activo,
    };
  }

  // Recibimos los datos desde la BD y los convertimos en algo legible para Flutter
  factory Producto.fromMap(String id, Map<String, dynamic> map) {
    return Producto(
      id: id,
      nombre: map['nombre'] ?? '',
      precio: (map['precio'] ?? 0).toDouble(),
      categoria: map['categoria'] ?? '',
      activo: map['activo'] ?? true,
    );
  }
}
