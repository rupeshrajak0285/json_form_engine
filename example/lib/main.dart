// Demo app for json_form_engine: a registration form exercising text,
// selection, conditional logic, sliders, validation and dynamic options.
import 'package:json_form_engine/json_form_engine.dart';
import 'package:flutter/material.dart';

void main() => runApp(const DemoApp());

/// App-wide light / dark switch; the forms follow it automatically.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

/// Root demo app.
class DemoApp extends StatelessWidget {
  /// Creates the demo app.
  const DemoApp({super.key});

  ThemeData _theme(Brightness brightness) => ThemeData(
    colorSchemeSeed: Colors.indigo,
    brightness: brightness,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
    valueListenable: themeMode,
    builder: (context, mode, _) => MaterialApp(
      title: 'json_form_engine demo',
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: mode,
      home: const HomePage(),
    ),
  );
}

/// Toggles between light and dark.
class ThemeToggle extends StatelessWidget {
  /// Creates the toggle.
  const ThemeToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode),
      tooltip: isDark ? 'Light theme' : 'Dark theme',
      onPressed: () =>
          themeMode.value = isDark ? ThemeMode.light : ThemeMode.dark,
    );
  }
}

/// Landing page so the form is pushed as a route (demonstrates the
/// unsaved-changes discard guard on back navigation).
class HomePage extends StatelessWidget {
  /// Creates the home page.
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('json_form_engine'),
        actions: const [ThemeToggle()],
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              icon: const Icon(Icons.assignment),
              label: const Text('New Registration'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const DemoFormPage()),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.receipt_long),
              label: const Text('Order (rows, totals, columns)'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const OrderPage()),
              ),
            ),
            const SizedBox(height: 12),
            // Edit mode: same JSON form prefilled with an existing record.
            OutlinedButton.icon(
              icon: const Icon(Icons.edit),
              label: const Text('Edit Existing Record'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const DemoFormPage(
                    initialData: {
                      'name': 'Rupesh Rajak',
                      'email': 'rupeshrajak438@gmail.com',
                      'age': 28,
                      'country': 'IN',
                      'interests': ['Flutter', 'Odoo'],
                      'experience': 6.0,
                      'newsletter': true,
                      'terms': true,
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _registrationJson = {
  'id': 'registration',
  'title': 'Registration',
  // Back with unsaved changes → confirmation dialog. Set false to disable.
  'confirmDiscard': true,
  'fields': [
    {'type': 'sectionHeader', 'id': 'sec_account', 'label': 'Account'},
    {
      'type': 'text',
      'id': 'name',
      'label': 'Full Name',
      'prefixIcon': 'person',
      'validators': [
        'required',
        {'type': 'minLength', 'value': 3},
      ],
    },
    {
      'type': 'email',
      'id': 'email',
      'label': 'Email',
      'prefixIcon': 'email',
      'validators': ['required', 'email'],
    },
    {
      'type': 'password',
      'id': 'password',
      'label': 'Password',
      'prefixIcon': 'lock',
      'validators': ['required', 'passwordStrength'],
    },
    {
      'type': 'password',
      'id': 'confirm',
      'label': 'Confirm Password',
      'prefixIcon': 'lock',
      'validators': [
        'required',
        {'type': 'matchField', 'value': 'password'},
      ],
    },
    {'type': 'sectionHeader', 'id': 'sec_profile', 'label': 'Profile'},
    {
      'type': 'number',
      'id': 'age',
      'label': 'Age',
      'validators': [
        {'type': 'min', 'value': 13, 'message': 'Must be 13 or older'},
      ],
    },
    {
      'type': 'dropdown',
      'id': 'country',
      'label': 'Country',
      'items': [
        {'label': 'India', 'value': 'IN'},
        {'label': 'USA', 'value': 'US'},
        {'label': 'Germany', 'value': 'DE'},
      ],
    },
    {
      'type': 'dropdown',
      'id': 'state',
      'label': 'State',
      'optionsUrl': 'demo://states',
      'dependsOn': ['country'],
      'visibleWhen': {'field': 'country', 'operator': 'isNotEmpty'},
    },
    {
      'type': 'text',
      'id': 'license',
      'label': 'Driving License No.',
      'helperText': 'Enabled once age is 18+',
      'enabledWhen': {
        'field': 'age',
        'operator': 'greaterThanOrEqual',
        'value': 18,
      },
    },
    {'type': 'sectionHeader', 'id': 'sec_prefs', 'label': 'Preferences'},
    {
      'type': 'chips',
      'id': 'interests',
      'label': 'Interests',
      'multiple': true,
      'items': ['Flutter', 'Odoo', 'AI', 'Design'],
    },
    {
      'type': 'slider',
      'id': 'experience',
      'label': 'Years of experience',
      'min': 0,
      'max': 30,
      'divisions': 30,
    },
    {'type': 'rating', 'id': 'satisfaction', 'label': 'Rate this demo'},
    {'type': 'date', 'id': 'dob', 'label': 'Date of Birth'},
    {'type': 'colorPicker', 'id': 'favColor', 'label': 'Favorite Color'},
    {'type': 'sectionHeader', 'id': 'sec_media', 'label': 'Media'},
    {
      'type': 'image',
      'id': 'profilePhoto',
      'label': 'Profile Photo',
      'source': 'both', // bottom sheet: Gallery / Camera
      'imageQuality': 80,
    },
    {
      'type': 'image',
      'id': 'gallery',
      'label': 'Gallery Photos',
      'source': 'gallery',
      'multiple': true,
      'maxImages': 4,
    },
    {
      'type': 'file',
      'id': 'resume',
      'label': 'Resume (PDF)',
      'extensions': ['pdf'],
    },
    {'type': 'switch', 'id': 'newsletter', 'label': 'Subscribe to newsletter'},
    {
      'type': 'checkbox',
      'id': 'terms',
      'label': 'I accept the terms and conditions',
      'validators': ['required'],
    },
  ],
};

const _statesByCountry = {
  'IN': ['Maharashtra', 'Karnataka', 'Delhi'],
  'US': ['California', 'Texas', 'New York'],
  'DE': ['Bavaria', 'Berlin', 'Hesse'],
};

/// Page hosting the demo form.
class DemoFormPage extends StatefulWidget {
  /// Creates the page; pass [initialData] to open in edit mode.
  const DemoFormPage({super.key, this.initialData});

  /// Existing record to prefill (edit mode).
  final Map<String, dynamic>? initialData;

  @override
  State<DemoFormPage> createState() => _DemoFormPageState();
}

class _DemoFormPageState extends State<DemoFormPage> {
  late final DynamicFormController controller;
  String _variant = 'outlined';

  /// The same form JSON restyled at runtime — values survive the re-parse.
  Map<String, dynamic> get _json => {
    ..._registrationJson,
    'style': {
      'variant': _variant,
      // A light / dark pair and a theme role: both adapt to the theme.
      if (_variant == 'filled')
        'fillColor': {'light': '#EEF0FB', 'dark': '#23263A'},
      if (_variant == 'rounded') 'borderColor': 'primary',
    },
  };

  @override
  void initState() {
    super.initState();
    controller = DynamicFormController(
      optionsLoader: (fieldId, formData) async {
        // Simulated remote API for the dependent state dropdown.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final states =
            _statesByCountry[formData['country']] ?? const <String>[];
        return [for (final s in states) OptionItem(label: s, value: s)];
      },
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialData == null ? 'Registration' : 'Edit Registration',
        ),
        actions: [
          const ThemeToggle(),
          PopupMenuButton<String>(
            icon: const Icon(Icons.palette_outlined),
            tooltip: 'Field style',
            initialValue: _variant,
            onSelected: (v) => setState(() => _variant = v),
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'outlined', child: Text('Outlined')),
              PopupMenuItem(value: 'rounded', child: Text('Rounded')),
              PopupMenuItem(value: 'filled', child: Text('Filled')),
              PopupMenuItem(value: 'underline', child: Text('Underline')),
            ],
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: DynamicForm(
          controller: controller,
          json: _json,
          initialData: widget.initialData,
          showSubmitButton: true,
          onSubmit: (data) => showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Submitted'),
              content: SingleChildScrollView(child: Text('$data')),
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.small(
        tooltip: 'Reset',
        onPressed: controller.reset,
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

/// Order form: responsive columns, repeating rows, computed totals and its
/// own light / dark palette, all from JSON.
class OrderPage extends StatefulWidget {
  /// Creates the page.
  const OrderPage({super.key});

  @override
  State<OrderPage> createState() => _OrderPageState();
}

class _OrderPageState extends State<OrderPage> {
  final _controller = DynamicFormController();

  static const _json = {
    'theme': {
      'seedColor': '#00796B',
      'light': {
        'style': {'variant': 'filled'},
      },
      'dark': {
        'seedColor': '#80CBC4',
        'style': {'variant': 'filled'},
      },
    },
    'columns': {'compact': 1, 'medium': 2},
    'submitLabel': 'Place order',
    'fields': [
      {'type': 'text', 'id': 'customer', 'label': 'Customer', 'required': true},
      {
        'type': 'date',
        'id': 'delivery',
        'label': 'Delivery date',
        'firstDate': 'today',
        'lastDate': '+30',
      },
      {
        'type': 'repeater',
        'id': 'items',
        'label': 'Items',
        'minItems': 1,
        'itemLabel': 'Item {index}',
        'addLabel': 'Add item',
        'columns': {'compact': 1, 'medium': 3},
        'fields': [
          {'type': 'text', 'id': 'name', 'label': 'Name', 'required': true},
          {'type': 'number', 'id': 'qty', 'label': 'Qty', 'initialValue': 1},
          {'type': 'decimal', 'id': 'price', 'label': 'Price'},
          {
            'type': 'decimal',
            'id': 'amount',
            'label': 'Amount',
            'compute': 'qty * price',
            'span': 3,
          },
        ],
      },
      {
        'type': 'decimal',
        'id': 'total',
        'label': 'Total',
        'compute': 'round(sum(items.amount), 2)',
      },
      {
        'type': 'textarea',
        'id': 'approval',
        'label': 'Approval note',
        'rows': 1,
        'visibleWhen': 'total > 1000',
        'requiredWhen': 'total > 1000',
      },
    ],
  };

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Order'), actions: const [ThemeToggle()]),
    body: DynamicForm(
      controller: _controller,
      json: _json,
      padding: const EdgeInsets.all(16),
      showSubmitButton: true,
      onSubmit: (data) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$data'))),
    ),
  );
}
