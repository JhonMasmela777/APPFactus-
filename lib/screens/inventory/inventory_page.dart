import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/producto.dart';
import '../../services/inventory_service.dart';

const Color colorPrincipal = Color(0xFF00A67D);

class FormatoMiles extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final soloNumeros = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (soloNumeros.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final formateado = soloNumeros.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return TextEditingValue(
      text: formateado,
      selection: TextSelection.collapsed(offset: formateado.length),
    );
  }
}

class InventarioPage extends StatefulWidget {
  const InventarioPage({super.key});

  @override
  State<InventarioPage> createState() => _InventarioPageState();
}

class _InventarioPageState extends State<InventarioPage> {
  final InventoryService servicio = InventoryService();
  final TextEditingController buscarController = TextEditingController();

  @override
  void dispose() {
    buscarController.dispose();
    super.dispose();
  }

  String dinero(double valor) {
    final numero = valor.toStringAsFixed(0);
    final formateado = numero.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (match) => '.',
    );

    return '\$$formateado';
  }

  Future<void> abrirCategorias() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SeleccionCategoriaPage()),
    );
  }

  Future<void> confirmarEliminacion(Producto producto) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Eliminar producto'),
            content: Text(
              '¿Deseas eliminar ${producto.marca} ${producto.modelo}?\n\n'
              'Si este producto está incluido en una venta con otros artículos, '
              'se retirará únicamente este producto y se recalcularán los '
              'valores de la venta.\n\n'
              'Si la venta contiene solamente este producto, también se '
              'eliminarán su comprobante, cuenta por cobrar y abonos asociados.\n\n'
              'Esta acción no se puede deshacer.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Eliminar todo'),
              ),
            ],
          ),
    );

    if (confirmar != true) return;

    try {
      await servicio.eliminarProducto(producto);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Producto y registros relacionados eliminados correctamente.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  String descripcionProducto(Producto producto) {
    final datos = <String>[];

    for (final entrada in producto.especificaciones.entries) {
      final valor = entrada.value.toString().trim();

      if (valor.isNotEmpty) {
        datos.add('${_nombreCampo(entrada.key)}: $valor');
      }
    }

    datos.add('Costo: ${dinero(producto.costo)}');
    datos.add('Precio de venta: ${dinero(producto.precioVenta)}');

    if (producto.estado == 'vendido' &&
        producto.metodoPago.toLowerCase() == 'crédito') {
      datos.add('Abono: ${dinero(producto.abonoInicial)}');
      datos.add('Saldo pendiente: ${dinero(producto.saldoPendiente)}');
    }

    return datos.join('\n');
  }

  String _nombreCampo(String clave) {
    const nombres = {
      'memoriaRam': 'Memoria RAM',
      'discoSolido': 'Disco sólido',
      'discoMecanico': 'Disco mecánico',
      'tarjetaVideo': 'Tarjeta de video',
      'fuentePoder': 'Fuente de poder',
      'tipoChasis': 'Tipo de chasis',
      'tipoPanel': 'Tipo de panel',
      'pulgadas': 'Pulgadas',
      'tipoRam': 'Tipo de RAM',
      'tipoDdr': 'Tipo DDR',
      'tipoDisco': 'Tipo de disco',
      'capacidad': 'Capacidad',
      'tamañoDisco': 'Tamaño del disco',
      'memoria': 'Memoria',
      'poderW': 'Potencia',
      'tipoFuente': 'Tipo de fuente',
      'color': 'Color',
      'tamaño': 'Tamaño',
      'procesador': 'Procesador',
      'almacenamiento': 'Almacenamiento',
    };

    return nombres[clave] ?? clave;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventario'),
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: abrirCategorias,
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Agregar producto'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: buscarController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar por marca, modelo o categoría',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: StreamBuilder<List<Producto>>(
                stream: servicio.obtenerProductos(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Error al cargar inventario: ${snapshot.error}',
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final productos = snapshot.data ?? [];
                  final busqueda = buscarController.text.toLowerCase();

                  final filtrados =
                      productos.where((p) {
                        return p.marca.toLowerCase().contains(busqueda) ||
                            p.modelo.toLowerCase().contains(busqueda) ||
                            p.categoria.toLowerCase().contains(busqueda);
                      }).toList();

                  final disponibles =
                      productos.where((p) => p.estado == 'disponible').length;

                  final unidades = productos
                      .where((p) => p.estado == 'disponible')
                      .fold<int>(0, (total, p) => total + p.cantidad);

                  return Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.inventory_2, color: colorPrincipal),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Productos: ${productos.length}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Text('Disponibles: $disponibles'),
                        ],
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 10),
                          child: Text(
                            'Unidades disponibles: $unidades',
                            style: const TextStyle(color: Colors.black54),
                          ),
                        ),
                      ),
                      Expanded(
                        child:
                            filtrados.isEmpty
                                ? const Center(
                                  child: Text(
                                    'Todavía no hay productos registrados.',
                                  ),
                                )
                                : ListView.builder(
                                  itemCount: filtrados.length,
                                  itemBuilder: (context, index) {
                                    final producto = filtrados[index];

                                    return Card(
                                      margin: const EdgeInsets.symmetric(
                                        vertical: 7,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(16),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Chip(
                                                    avatar: Icon(
                                                      producto.estado ==
                                                              'disponible'
                                                          ? Icons.check_circle
                                                          : Icons.shopping_bag,
                                                      color:
                                                          producto.estado ==
                                                                  'disponible'
                                                              ? colorPrincipal
                                                              : Colors.orange,
                                                    ),
                                                    label: Text(
                                                      producto.estado ==
                                                              'disponible'
                                                          ? 'Disponible'
                                                          : 'Vendido',
                                                    ),
                                                    backgroundColor:
                                                        producto.estado ==
                                                                'disponible'
                                                            ? const Color(
                                                              0xFFDFFFEF,
                                                            )
                                                            : Colors
                                                                .orange
                                                                .shade100,
                                                  ),
                                                ),
                                                IconButton(
                                                  tooltip: 'Eliminar producto',
                                                  onPressed:
                                                      () =>
                                                          confirmarEliminacion(
                                                            producto,
                                                          ),
                                                  icon: const Icon(
                                                    Icons.delete_outline,
                                                    color: Colors.red,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                const CircleAvatar(
                                                  backgroundColor: Color(
                                                    0xFFDFFFEF,
                                                  ),
                                                  child: Icon(
                                                    Icons.devices,
                                                    color: colorPrincipal,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        producto.marca.isEmpty
                                                            ? producto.categoria
                                                            : producto.marca,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 17,
                                                        ),
                                                      ),
                                                      Text(
                                                        producto.modelo.isEmpty
                                                            ? producto.categoria
                                                            : producto.modelo,
                                                        style: const TextStyle(
                                                          color: Colors.black54,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const Divider(height: 24),
                                            Text(
                                              'Categoría: ${producto.categoria}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              descripcionProducto(producto),
                                              style: const TextStyle(
                                                fontSize: 14,
                                                height: 1.6,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------
// SELECCIÓN DE CATEGORÍAS
// ---------------------------------------------------------

class SeleccionCategoriaPage extends StatelessWidget {
  const SeleccionCategoriaPage({super.key});

  static const List<Map<String, dynamic>> categorias = [
    {
      'nombre': 'Portátiles',
      'icono': Icons.laptop,
      'descripcion': 'Equipos portátiles y laptops',
    },
    {
      'nombre': 'PC escritorio',
      'icono': Icons.desktop_windows,
      'descripcion': 'Computadores de escritorio',
    },
    {
      'nombre': 'Monitores',
      'icono': Icons.monitor,
      'descripcion': 'Pantallas y monitores',
    },
    {
      'nombre': 'Memorias RAM',
      'icono': Icons.memory,
      'descripcion': 'Memorias para PC y portátil',
    },
    {
      'nombre': 'Discos duros',
      'icono': Icons.storage,
      'descripcion': 'Discos sólidos y mecánicos',
    },
    {
      'nombre': 'Tarjetas gráficas',
      'icono': Icons.developer_board,
      'descripcion': 'Tarjetas de video',
    },
    {
      'nombre': 'Fuentes de poder',
      'icono': Icons.power,
      'descripcion': 'Fuentes de alimentación',
    },
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Seleccionar categoría'),
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            '¿Qué producto deseas registrar?',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Selecciona una categoría para abrir su formulario.',
            style: TextStyle(color: Colors.black54),
          ),
          const SizedBox(height: 20),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: categorias.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.12,
            ),
            itemBuilder: (context, index) {
              final categoria = categorias[index];

              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder:
                          (_) => FormularioProductoPage(
                            categoria: categoria['nombre'] as String,
                          ),
                    ),
                  );
                },
                child: Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          categoria['icono'] as IconData,
                          size: 38,
                          color: colorPrincipal,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          categoria['nombre'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          categoria['descripcion'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------
// FORMULARIO DINÁMICO POR CATEGORÍA
// ---------------------------------------------------------

class FormularioProductoPage extends StatefulWidget {
  final String categoria;

  const FormularioProductoPage({super.key, required this.categoria});

  @override
  State<FormularioProductoPage> createState() => _FormularioProductoPageState();
}

class _FormularioProductoPageState extends State<FormularioProductoPage> {
  final InventoryService servicio = InventoryService();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  final Map<String, TextEditingController> controladores = {};

  final TextEditingController marcaController = TextEditingController();
  final TextEditingController modeloController = TextEditingController();
  final TextEditingController costoController = TextEditingController();
  final TextEditingController precioController = TextEditingController();

  bool guardando = false;

  List<Map<String, String>> obtenerCampos() {
    switch (widget.categoria) {
      case 'Portátiles':
        return [
          {'clave': 'procesador', 'nombre': 'Procesador'},
          {'clave': 'memoriaRam', 'nombre': 'Memoria RAM'},
          {'clave': 'almacenamiento', 'nombre': 'Almacenamiento'},
          {'clave': 'color', 'nombre': 'Color'},
          {'clave': 'tamaño', 'nombre': 'Tamaño'},
        ];

      case 'PC escritorio':
        return [
          {'clave': 'procesador', 'nombre': 'Procesador'},
          {'clave': 'memoriaRam', 'nombre': 'Memoria RAM'},
          {'clave': 'discoSolido', 'nombre': 'Disco sólido'},
          {'clave': 'discoMecanico', 'nombre': 'Disco mecánico'},
          {'clave': 'tarjetaVideo', 'nombre': 'Tarjeta de video'},
          {'clave': 'fuentePoder', 'nombre': 'Fuente de poder'},
          {'clave': 'tipoChasis', 'nombre': 'Tipo de chasis'},
        ];

      case 'Monitores':
        return [
          {'clave': 'tipoPanel', 'nombre': 'Tipo de panel'},
          {'clave': 'pulgadas', 'nombre': 'Pulgadas'},
        ];

      case 'Memorias RAM':
        return [
          {'clave': 'capacidad', 'nombre': 'Capacidad'},
          {'clave': 'tipoRam', 'nombre': 'Tipo de RAM (PC o portátil)'},
          {'clave': 'tipoDdr', 'nombre': 'Tipo DDR'},
        ];

      case 'Discos duros':
        return [
          {'clave': 'tipoDisco', 'nombre': 'Tipo de disco'},
          {'clave': 'capacidad', 'nombre': 'Capacidad'},
          {'clave': 'tamañoDisco', 'nombre': 'Tamaño del disco'},
        ];

      case 'Tarjetas gráficas':
        return [
          {'clave': 'memoria', 'nombre': 'Memoria'},
          {'clave': 'tipoDdr', 'nombre': 'Tipo DDR'},
        ];

      case 'Fuentes de poder':
        return [
          {'clave': 'poderW', 'nombre': 'Potencia en W'},
          {'clave': 'tipoFuente', 'nombre': 'Tipo de fuente'},
        ];

      default:
        return [];
    }
  }

  @override
  void initState() {
    super.initState();

    for (final campo in obtenerCampos()) {
      controladores[campo['clave']!] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final controller in controladores.values) {
      controller.dispose();
    }

    marcaController.dispose();
    modeloController.dispose();
    costoController.dispose();
    precioController.dispose();

    super.dispose();
  }

  String obtenerValor(String clave) {
    return controladores[clave]?.text.trim() ?? '';
  }

  Widget campoTexto(
    TextEditingController controller,
    String etiqueta, {
    bool obligatorio = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: etiqueta,
          border: const OutlineInputBorder(),
        ),
        validator: (value) {
          if (obligatorio && (value == null || value.trim().isEmpty)) {
            return 'Este campo es obligatorio';
          }

          return null;
        },
      ),
    );
  }

  Widget campoNumero(
    TextEditingController controller,
    String etiqueta, {
    bool obligatorio = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          FormatoMiles(),
        ],
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixText: '\$ ',
          border: const OutlineInputBorder(),
        ),
        validator: (value) {
          if (obligatorio && (value == null || value.trim().isEmpty)) {
            return 'Este campo es obligatorio';
          }

          if (value != null && value.trim().isNotEmpty) {
            final numero = double.tryParse(value.replaceAll('.', '').trim());

            if (numero == null || numero < 0) {
              return 'Ingresa un valor válido';
            }

            if (etiqueta == 'Precio de venta' && numero <= 0) {
              return 'El precio debe ser mayor que cero';
            }
          }

          return null;
        },
      ),
    );
  }

  Future<void> guardarProducto() async {
    if (guardando) return;

    if (!formKey.currentState!.validate()) return;

    final especificaciones = <String, dynamic>{};

    for (final entrada in controladores.entries) {
      especificaciones[entrada.key] = entrada.value.text.trim();
    }

    final costo = double.parse(costoController.text.replaceAll('.', ''));
    final precio = double.parse(precioController.text.replaceAll('.', ''));

    final producto = Producto(
      id: '',
      categoria: widget.categoria,
      marca: marcaController.text.trim(),
      modelo: modeloController.text.trim(),
      serial: '',
      seriales: const [],
      cantidad: 1,
      procesador: obtenerValor('procesador'),
      ram:
          obtenerValor('memoriaRam').isNotEmpty
              ? obtenerValor('memoriaRam')
              : obtenerValor('capacidad'),
      almacenamiento: obtenerValor('almacenamiento'),
      especificaciones: especificaciones,
      costo: costo,
      precioVenta: precio,
    );

    setState(() => guardando = true);

    try {
      await servicio.registrarProducto(producto);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Producto registrado correctamente.')),
      );

      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) {
        setState(() => guardando = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final campos = obtenerCampos();

    return Scaffold(
      appBar: AppBar(
        title: Text('Registrar ${widget.categoria}'),
        backgroundColor: colorPrincipal,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650),
          child: Form(
            key: formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Información del producto',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),

                campoTexto(marcaController, 'Marca'),

                campoTexto(
                  modeloController,
                  'Modelo / referencia',
                  obligatorio: false,
                ),

                for (final campo in campos)
                  campoTexto(controladores[campo['clave']]!, campo['nombre']!),

                const Divider(height: 30),

                Text(
                  'Información financiera',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),

                campoNumero(costoController, 'Costo de compra'),

                campoNumero(precioController, 'Precio de venta'),

                const SizedBox(height: 20),

                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: guardando ? null : guardarProducto,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorPrincipal,
                      foregroundColor: Colors.white,
                    ),
                    icon:
                        guardando
                            ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                            : const Icon(Icons.save),
                    label: Text(
                      guardando ? 'Guardando...' : 'Guardar producto',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
