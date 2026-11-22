import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/producto.dart';
import '../../services/inventory_service.dart';
import '../../services/sales_service.dart';

class SalesPage extends StatefulWidget {
  const SalesPage({super.key});

  @override
  State<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends State<SalesPage> {
  final InventoryService inventario = InventoryService();
  final SalesService ventas = SalesService();

  final TextEditingController clienteController = TextEditingController();

  final TextEditingController abonoController = TextEditingController();

  final Set<String> seleccionados = {};

  String metodoPago = 'Efectivo';
  bool guardando = false;

  @override
  void dispose() {
    clienteController.dispose();
    abonoController.dispose();
    super.dispose();
  }

  // Formato de dinero con separador de miles.
  String dinero(double valor) {
    final numero = valor.toStringAsFixed(0);

    final formateado = numero.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return '\$$formateado';
  }

  // Obtener el abono como valor numérico.
  double obtenerAbono() {
    return double.tryParse(abonoController.text.replaceAll('.', '')) ?? 0;
  }

  // Registrar una venta.
  Future<void> confirmarVenta(List<Producto> disponibles) async {
    final cliente = clienteController.text.trim();

    if (cliente.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el nombre del cliente.')),
      );
      return;
    }

    final productos =
        disponibles.where((p) => seleccionados.contains(p.id)).toList();

    if (productos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona al menos un equipo.')),
      );
      return;
    }

    final total = productos.fold<double>(
      0,
      (suma, producto) => suma + producto.precioVenta,
    );

    final abono = metodoPago == 'Crédito' ? obtenerAbono() : 0.0;

    if (abono < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El abono no puede ser negativo.')),
      );
      return;
    }

    if (metodoPago == 'Crédito' && abono > total) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El abono no puede superar el total de la venta.'),
        ),
      );
      return;
    }

    setState(() {
      guardando = true;
    });

    try {
      await ventas.registrarVenta(
        cliente: cliente,
        metodoPago: metodoPago,
        productos: productos,
        abonoInicial: abono,
      );

      if (!mounted) return;

      setState(() {
        seleccionados.clear();
        clienteController.clear();
        abonoController.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Venta registrada correctamente!'),
          backgroundColor: Color(0xFF00A67D),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() {
          guardando = false;
        });
      }
    }
  }

  // Formulario de nueva venta.
  Widget construirFormulario(List<Producto> disponibles) {
    final seleccionadosProductos =
        disponibles.where((p) => seleccionados.contains(p.id)).toList();

    final total = seleccionadosProductos.fold<double>(
      0,
      (suma, producto) => suma + producto.precioVenta,
    );

    final abono = obtenerAbono();

    final saldoPendiente = (total - abono) < 0 ? 0.0 : total - abono;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Datos de la venta',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 16),

        // Nombre del cliente.
        TextField(
          controller: clienteController,
          decoration: const InputDecoration(
            labelText: 'Nombre del cliente',
            prefixIcon: Icon(Icons.person_outline),
            border: OutlineInputBorder(),
          ),
        ),

        const SizedBox(height: 14),

        // Método de pago.
        DropdownButtonFormField<String>(
          value: metodoPago,
          decoration: const InputDecoration(
            labelText: 'Método de pago',
            prefixIcon: Icon(Icons.payment),
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(value: 'Efectivo', child: Text('Efectivo')),
            DropdownMenuItem(
              value: 'Transferencia',
              child: Text('Transferencia'),
            ),
            DropdownMenuItem(value: 'Tarjeta', child: Text('Tarjeta')),
            DropdownMenuItem(value: 'Crédito', child: Text('Crédito')),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() {
                metodoPago = value;

                if (metodoPago != 'Crédito') {
                  abonoController.clear();
                }
              });
            }
          },
        ),

        // Información adicional cuando la venta es a crédito.
        if (metodoPago == 'Crédito') ...[
          const SizedBox(height: 16),

          TextField(
            controller: abonoController,
            keyboardType: TextInputType.number,
            inputFormatters: [MilesInputFormatter()],
            onChanged: (_) {
              setState(() {});
            },
            decoration: const InputDecoration(
              labelText: 'Abono inicial',
              hintText: 'Ejemplo: 150.000',
              prefixIcon: Icon(Icons.payments_outlined),
              prefixText: '\$ ',
              border: OutlineInputBorder(),
            ),
          ),

          const SizedBox(height: 12),

          // Resumen del crédito.
          Card(
            color: const Color(0xFFF1F8F5),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  filaResumen('Total de la venta', dinero(total)),

                  const SizedBox(height: 10),

                  filaResumen('Abono inicial', dinero(abono)),

                  const Divider(height: 22),

                  filaResumen(
                    'Saldo pendiente',
                    dinero(saldoPendiente),
                    destacado: true,
                  ),
                ],
              ),
            ),
          ),
        ],

        const SizedBox(height: 22),

        const Text(
          'Equipos disponibles',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),

        const SizedBox(height: 8),

        if (disponibles.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No hay equipos disponibles para vender.'),
          )
        else
          ...disponibles.map((producto) {
            return Card(
              child: CheckboxListTile(
                value: seleccionados.contains(producto.id),
                activeColor: const Color(0xFF00A67D),
                title: Text('${producto.marca} ${producto.modelo}'),
                subtitle: Text(
                  'Serial: ${producto.serial}\n'
                  'Precio: ${dinero(producto.precioVenta)}',
                ),
                onChanged: (marcado) {
                  setState(() {
                    if (marcado == true) {
                      seleccionados.add(producto.id);
                    } else {
                      seleccionados.remove(producto.id);
                    }
                  });
                },
              ),
            );
          }),

        const SizedBox(height: 18),

        // Total de la venta.
        Card(
          color: const Color(0xFFDFFFEF),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TOTAL DE LA VENTA',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  dinero(total),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF008B69),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 18),

        // Botón para confirmar.
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed:
                guardando || seleccionados.isEmpty
                    ? null
                    : () => confirmarVenta(disponibles),
            icon:
                guardando
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                    : const Icon(Icons.check_circle_outline),
            label: Text(guardando ? 'Registrando...' : 'Confirmar venta'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00A67D),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(16),
            ),
          ),
        ),
      ],
    );
  }

  // Fila reutilizable para los valores del crédito.
  Widget filaResumen(String titulo, String valor, {bool destacado = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          titulo,
          style: TextStyle(
            fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
            fontSize: destacado ? 16 : 14,
          ),
        ),
        Text(
          valor,
          style: TextStyle(
            fontWeight: destacado ? FontWeight.bold : FontWeight.w500,
            fontSize: destacado ? 17 : 14,
            color: destacado ? const Color(0xFF008B69) : Colors.black87,
          ),
        ),
      ],
    );
  }

  // Historial de ventas.
  Widget construirHistorial() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: ventas.obtenerVentas(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('Error al consultar las ventas.'));
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final documentos = snapshot.data!.docs;

        if (documentos.isEmpty) {
          return const Center(
            child: Text('Todavía no hay ventas registradas.'),
          );
        }

        return ListView.builder(
          itemCount: documentos.length,
          itemBuilder: (context, index) {
            final venta = documentos[index].data();

            final productos = List<Map<String, dynamic>>.from(
              (venta['productos'] ?? []).map(
                (item) => Map<String, dynamic>.from(item),
              ),
            );

            final fecha = (venta['fecha'] as Timestamp?)?.toDate();

            final metodo = venta['metodoPago'] ?? '';

            final total = (venta['total'] as num?)?.toDouble() ?? 0;

            final totalAbonado =
                (venta['totalAbonado'] as num?)?.toDouble() ?? 0;

            final saldoPendiente =
                (venta['saldoPendiente'] as num?)?.toDouble() ??
                (metodo == 'Crédito' ? total : 0);

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ExpansionTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFDFFFEF),
                  child: Icon(Icons.receipt_long, color: Color(0xFF00A67D)),
                ),

                title: Text(
                  venta['cliente'] ?? 'Cliente',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),

                subtitle: Text(
                  '${fecha?.toLocal().toString().substring(0, 16) ?? 'Fecha pendiente'}'
                  '\n$metodo',
                ),

                trailing: Text(
                  dinero(total),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),

                children: [
                  // Resumen del crédito en el historial.
                  if (metodo == 'Crédito')
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Card(
                        color: const Color(0xFFF1F8F5),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              filaResumen('Total de la venta', dinero(total)),
                              const SizedBox(height: 8),
                              filaResumen('Abonado', dinero(totalAbonado)),
                              const Divider(height: 20),
                              filaResumen(
                                'Deuda pendiente',
                                dinero(saldoPendiente),
                                destacado: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                  // Productos incluidos en la venta.
                  ...productos.map((producto) {
                    return ListTile(
                      dense: true,
                      title: Text('${producto['marca']} ${producto['modelo']}'),
                      subtitle: Text('Serial: ${producto['serial']}'),
                      trailing: Text(
                        dinero((producto['precio'] as num?)?.toDouble() ?? 0),
                      ),
                    );
                  }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas'),
        backgroundColor: const Color(0xFF00A67D),
        foregroundColor: Colors.white,
      ),
      body: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(
              labelColor: Color(0xFF00A67D),
              tabs: [
                Tab(icon: Icon(Icons.add_shopping_cart), text: 'Nueva venta'),
                Tab(icon: Icon(Icons.history), text: 'Historial'),
              ],
            ),

            Expanded(
              child: TabBarView(
                children: [
                  // Nueva venta.
                  StreamBuilder<List<Producto>>(
                    stream: inventario.obtenerProductos(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Error al cargar los productos.'),
                        );
                      }

                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final disponibles =
                          snapshot.data!
                              .where((p) => p.estado == 'disponible')
                              .toList();

                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: construirFormulario(disponibles),
                      );
                    },
                  ),

                  // Historial.
                  construirHistorial(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Formateador de números con puntos de miles.
class MilesInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitos = newValue.text.replaceAll(RegExp(r'\D'), '');

    if (digitos.isEmpty) {
      return const TextEditingValue();
    }

    final formateado = digitos.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return TextEditingValue(
      text: formateado,
      selection: TextSelection.collapsed(offset: formateado.length),
    );
  }
}
