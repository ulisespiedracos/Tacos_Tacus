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

  // Mandamos el objeto por la red
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nombre': nombre,
      'precio': precio,
      'categoria': categoria,
      'activo': activo,
    };
  }

  // Recibimos los datos de la red y los convertimos en un objeto
  factory Producto.fromMap(Map<String, dynamic> map) {
    return Producto(
      id: map['id'] ?? '',
      nombre: map['nombre'] ?? '',
      precio: (map['precio'] ?? 0).toDouble(),
      categoria: map['categoria'] ?? '',
      activo: map['activo'] ?? true,
    );
  }
}
