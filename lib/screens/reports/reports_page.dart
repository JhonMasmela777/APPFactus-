import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/reports_service.dart';

const Color colorPrincipal = Color(0xFF00A67D);

class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  static final ReportsService servicio = ReportsService();

  String formatoPesos(num valor) {
    final entero = valor.round().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < entero.length; i++) {
      buffer.write(entero[i]);

      final restantes = entero.length - i - 1;

      if (restantes > 0 && restantes % 3 == 0) {
        buffer.write('.');
      }
    }

    return '\$${buffer.toString()}';
  }

  DateTime? convertirFecha(dynamic fecha) {
    if (fecha is Timestamp) return fecha.toDate();
    if (fecha is DateTime) return fecha;
    return null;
  }

  void mostrarDetalleVenta(BuildContext context, Map<String, dynamic> datos) {
    final cliente = datos['cliente']?.toString() ?? 'Sin cliente';
    final metodo = datos['metodoPago']?.toString() ?? 'No indicado';

    final total = (datos['total'] as num?)?.toDouble() ?? 0;

    final abonado =
        (datos['totalAbonado'] as num?)?.toDouble() ??
        (datos['abonoInicial'] as num?)?.toDouble() ??
        0;

    final saldo =
        (datos['saldoPendiente'] as num?)?.toDouble() ??
        (total - abonado).clamp(0, total).toDouble();

    final metodoNormalizado = metodo.trim().toLowerCase();

    final esCredito =
        metodoNormalizado == 'crédito' || metodoNormalizado == 'credito';

    final pagada = saldo <= 0;

    final fecha = convertirFecha(datos['fecha']);

    final productos =
        datos['productos'] is List ? datos['productos'] as List : [];

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.receipt_long, color: colorPrincipal),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Detalle de la venta',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cliente,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                if (fecha != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Fecha: ${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                ],

                const SizedBox(height: 12),

                Row(
                  children: [
                    const Text(
                      'Método de pago: ',
                      style: TextStyle(fontWeight: FontWeight.w500),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color:
                            esCredito
                                ? Colors.orange.withValues(alpha: 0.12)
                                : Colors.green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        metodo,
                        style: TextStyle(
                          color:
                              esCredito
                                  ? Colors.orange.shade800
                                  : Colors.green.shade700,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),

                const Divider(height: 28),

                const Text(
                  'Información financiera',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),

                const SizedBox(height: 10),

                _filaDetalle('Total de la venta', formatoPesos(total)),

                if (esCredito) ...[
                  _filaDetalle(
                    'Abonos realizados',
                    formatoPesos(abonado),
                    color: Colors.green,
                  ),
                  _filaDetalle(
                    'Saldo pendiente',
                    formatoPesos(saldo),
                    color: saldo > 0 ? Colors.red : Colors.green,
                  ),

                  const SizedBox(height: 12),

                  Row(
                    children: [
                      const Text(
                        'Estado de la deuda: ',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        pagada ? 'Pagada' : 'Pendiente',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: pagada ? Colors.green : Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  _filaDetalle(
                    'Estado del pago',
                    'Pagado',
                    color: Colors.green,
                  ),
                ],

                if (productos.isNotEmpty) ...[
                  const Divider(height: 28),

                  const Text(
                    'Productos de la venta',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),

                  const SizedBox(height: 8),

                  ...productos.map((producto) {
                    if (producto is! Map) {
                      return const SizedBox.shrink();
                    }

                    final marca = producto['marca']?.toString() ?? '';
                    final modelo = producto['modelo']?.toString() ?? '';
                    final serial = producto['serial']?.toString() ?? '';

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.inventory_2_outlined,
                            size: 19,
                            color: colorPrincipal,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$marca $modelo'.trim().isEmpty
                                      ? 'Producto'
                                      : '$marca $modelo',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (serial.isNotEmpty)
                                  Text(
                                    'Serial: $serial',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (producto['precio'] is num)
                            Text(
                              formatoPesos(producto['precio'] as num),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Cerrar',
                style: TextStyle(color: colorPrincipal),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _filaDetalle(String titulo, String valor, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(titulo)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              valor,
              textAlign: TextAlign.end,
              style: TextStyle(fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F9),
      appBar: AppBar(
        title: const Text(
          'Reportes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: servicio.obtenerProductos(),
        builder: (context, productosSnapshot) {
          if (productosSnapshot.hasError) {
            return const Center(child: Text('Error al cargar el inventario.'));
          }

          if (!productosSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final productos = productosSnapshot.data!.docs;

          final totalProductos = productos.length;

          final disponibles =
              productos.where((p) => p.data()['estado'] == 'disponible').length;

          final vendidos =
              productos.where((p) => p.data()['estado'] == 'vendido').length;

          return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: servicio.obtenerVentas(),
            builder: (context, ventasSnapshot) {
              if (ventasSnapshot.hasError) {
                return const Center(child: Text('Error al cargar las ventas.'));
              }

              if (!ventasSnapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final ventas = ventasSnapshot.data!.docs;

              final totalVentas = ventas.fold<double>(
                0,
                (suma, venta) =>
                    suma + ((venta.data()['total'] as num?)?.toDouble() ?? 0),
              );

              final ahora = DateTime.now();

              final ventasMes = ventas
                  .where((venta) {
                    final fecha = convertirFecha(venta.data()['fecha']);

                    return fecha != null &&
                        fecha.year == ahora.year &&
                        fecha.month == ahora.month;
                  })
                  .fold<double>(
                    0,
                    (suma, venta) =>
                        suma +
                        ((venta.data()['total'] as num?)?.toDouble() ?? 0),
                  );

              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: servicio.obtenerCuentas(),
                builder: (context, cuentasSnapshot) {
                  if (cuentasSnapshot.hasError) {
                    return const Center(
                      child: Text('Error al cargar las cuentas por cobrar.'),
                    );
                  }

                  if (!cuentasSnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final cuentas = cuentasSnapshot.data!.docs;

                  final cuentasPendientes = cuentas.where(
                    (cuenta) => cuenta.data()['estado'] == 'pendiente',
                  );

                  final totalCartera = cuentasPendientes.fold<double>(
                    0,
                    (suma, cuenta) =>
                        suma +
                        ((cuenta.data()['saldoPendiente'] as num?)
                                ?.toDouble() ??
                            0),
                  );

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Resumen general',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 5),

                      Text(
                        'Indicadores actualizados desde la base de datos.',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),

                      const SizedBox(height: 20),

                      GridView.count(
                        crossAxisCount:
                            MediaQuery.of(context).size.width > 650 ? 4 : 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 1.45,
                        children: [
                          _Indicador(
                            titulo: 'Productos',
                            valor: totalProductos.toString(),
                            icono: Icons.inventory_2_outlined,
                            color: Colors.blue,
                          ),
                          _Indicador(
                            titulo: 'Disponibles',
                            valor: disponibles.toString(),
                            icono: Icons.check_circle_outline,
                            color: Colors.green,
                          ),
                          _Indicador(
                            titulo: 'Vendidos',
                            valor: vendidos.toString(),
                            icono: Icons.shopping_bag_outlined,
                            color: Colors.orange,
                          ),
                          _Indicador(
                            titulo: 'Cartera pendiente',
                            valor: formatoPesos(totalCartera),
                            icono: Icons.account_balance_wallet_outlined,
                            color: Colors.red,
                            compacto: true,
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      const Text(
                        'Resumen de ventas',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 12),

                      _ResumenVenta(
                        titulo: 'Ventas acumuladas',
                        valor: formatoPesos(totalVentas),
                        icono: Icons.trending_up,
                      ),

                      const SizedBox(height: 10),

                      _ResumenVenta(
                        titulo: 'Ventas de este mes',
                        valor: formatoPesos(ventasMes),
                        icono: Icons.calendar_month,
                      ),

                      const SizedBox(height: 24),

                      const Text(
                        'Ventas recientes',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 12),

                      if (ventas.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(
                              child: Text('Todavía no hay ventas registradas.'),
                            ),
                          ),
                        )
                      else
                        ...ventas.take(10).map((venta) {
                          final datos = venta.data();

                          final fecha = convertirFecha(datos['fecha']);

                          final cliente =
                              datos['cliente']?.toString() ?? 'Sin cliente';

                          final total =
                              (datos['total'] as num?)?.toDouble() ?? 0;

                          final metodo =
                              datos['metodoPago']?.toString() ?? 'No indicado';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              onTap: () {
                                mostrarDetalleVenta(context, datos);
                              },
                              leading: const CircleAvatar(
                                backgroundColor: Color(0xFFDFFFEF),
                                child: Icon(
                                  Icons.receipt_long,
                                  color: colorPrincipal,
                                ),
                              ),
                              title: Text(
                                cliente,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${fecha == null ? 'Fecha no disponible' : '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}'}\n$metodo\nToca para ver el detalle',
                              ),
                              isThreeLine: true,
                              trailing: Text(
                                formatoPesos(total),
                                style: const TextStyle(
                                  color: colorPrincipal,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          );
                        }),

                      const SizedBox(height: 20),

                      Center(
                        child: Text(
                          'APPFactus • Panel de reportes',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _Indicador extends StatelessWidget {
  final String titulo;
  final String valor;
  final IconData icono;
  final Color color;
  final bool compacto;

  const _Indicador({
    required this.titulo,
    required this.valor,
    required this.icono,
    required this.color,
    this.compacto = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Icon(icono, color: color, size: 26),
            Text(
              valor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compacto ? 17 : 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumenVenta extends StatelessWidget {
  final String titulo;
  final String valor;
  final IconData icono;

  const _ResumenVenta({
    required this.titulo,
    required this.valor,
    required this.icono,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFDFFFEF),
          child: Icon(icono, color: colorPrincipal),
        ),
        title: Text(titulo),
        trailing: Text(
          valor,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
    );
  }
}
