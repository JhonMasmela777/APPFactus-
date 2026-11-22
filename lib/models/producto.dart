class Producto {
  final String id;
  final String categoria;
  final String marca;
  final String modelo;
  final String serial;
  final String procesador;
  final String ram;
  final String almacenamiento;
  final double costo;
  final double precioVenta;
  final String estado;

  // Información de la venta
  final String metodoPago;
  final double abonoInicial;
  final double saldoPendiente;

  const Producto({
    required this.id,
    required this.categoria,
    required this.marca,
    required this.modelo,
    required this.serial,
    required this.procesador,
    required this.ram,
    required this.almacenamiento,
    required this.costo,
    required this.precioVenta,
    this.estado = 'disponible',
    this.metodoPago = '',
    this.abonoInicial = 0,
    this.saldoPendiente = 0,
  });

  factory Producto.fromMap(String id, Map<String, dynamic> data) {
    return Producto(
      id: id,
      categoria: data['categoria'] ?? '',
      marca: data['marca'] ?? '',
      modelo: data['modelo'] ?? '',
      serial: data['serial'] ?? '',
      procesador: data['procesador'] ?? '',
      ram: data['ram'] ?? '',
      almacenamiento: data['almacenamiento'] ?? '',
      costo: (data['costo'] as num?)?.toDouble() ?? 0,
      precioVenta: (data['precioVenta'] as num?)?.toDouble() ?? 0,
      estado: data['estado'] ?? 'disponible',
      metodoPago: data['metodoPago'] ?? '',
      abonoInicial: (data['abonoInicial'] as num?)?.toDouble() ?? 0,
      saldoPendiente: (data['saldoPendiente'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'categoria': categoria,
      'marca': marca,
      'modelo': modelo,
      'serial': serial,
      'procesador': procesador,
      'ram': ram,
      'almacenamiento': almacenamiento,
      'costo': costo,
      'precioVenta': precioVenta,
      'estado': estado,
      'metodoPago': metodoPago,
      'abonoInicial': abonoInicial,
      'saldoPendiente': saldoPendiente,
      'fechaRegistro': DateTime.now(),
    };
  }
}
