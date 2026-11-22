class Venta {
  final String id;
  final String cliente;
  final String metodoPago;
  final List<Map<String, dynamic>> productos;
  final double total;
  final DateTime fecha;

  const Venta({
    required this.id,
    required this.cliente,
    required this.metodoPago,
    required this.productos,
    required this.total,
    required this.fecha,
  });

  factory Venta.fromMap(String id, Map<String, dynamic> data) {
    return Venta(
      id: id,
      cliente: data['cliente'] ?? '',
      metodoPago: data['metodoPago'] ?? '',
      productos: List<Map<String, dynamic>>.from(
        (data['productos'] ?? []).map(
          (item) => Map<String, dynamic>.from(item),
        ),
      ),
      total: (data['total'] as num?)?.toDouble() ?? 0,
      fecha: (data['fecha'] as dynamic)?.toDate() ?? DateTime.now(),
    );
  }
}
