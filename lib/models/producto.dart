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

  // Información de inventario
  final int cantidad;
  final List<String> seriales;
  final Map<String, dynamic> especificaciones;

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
    this.cantidad = 1,
    this.seriales = const [],
    this.especificaciones = const {},
    this.metodoPago = '',
    this.abonoInicial = 0,
    this.saldoPendiente = 0,
  });

  factory Producto.fromMap(String id, Map<String, dynamic> data) {
    final serialActual = data['serial']?.toString() ?? '';

    final serialesGuardados = data['seriales'];

    List<String> listaSeriales;

    if (serialesGuardados is List) {
      listaSeriales =
          serialesGuardados
              .map((item) => item.toString())
              .where((item) => item.isNotEmpty)
              .toList();
    } else if (serialActual.isNotEmpty) {
      // Compatibilidad con productos antiguos.
      listaSeriales = [serialActual];
    } else {
      listaSeriales = [];
    }

    final especificacionesGuardadas = data['especificaciones'];

    return Producto(
      id: id,
      categoria: data['categoria']?.toString() ?? '',
      marca: data['marca']?.toString() ?? '',
      modelo: data['modelo']?.toString() ?? '',
      serial: serialActual,
      procesador: data['procesador']?.toString() ?? '',
      ram: data['ram']?.toString() ?? '',
      almacenamiento: data['almacenamiento']?.toString() ?? '',
      costo: (data['costo'] as num?)?.toDouble() ?? 0,
      precioVenta: (data['precioVenta'] as num?)?.toDouble() ?? 0,
      estado: data['estado']?.toString() ?? 'disponible',
      cantidad: (data['cantidad'] as num?)?.toInt() ?? 1,
      seriales: listaSeriales,
      especificaciones:
          especificacionesGuardadas is Map
              ? Map<String, dynamic>.from(especificacionesGuardadas)
              : {},
      metodoPago: data['metodoPago']?.toString() ?? '',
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
      'seriales': seriales,
      'procesador': procesador,
      'ram': ram,
      'almacenamiento': almacenamiento,
      'especificaciones': especificaciones,
      'cantidad': cantidad,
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
