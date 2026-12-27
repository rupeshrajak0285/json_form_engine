import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:json_form_engine/json_form_engine.dart';

DynamicFormController _attached(
  Object json, {
  DynamicFormController? controller,
}) {
  final c = controller ?? DynamicFormController();
  addTearDown(c.dispose);
  return c..attach(FormParser.parse(json));
}

Object? _eval(String source, [Map<String, dynamic> data = const {}]) =>
    FormExpression.parse(source).evaluate(data);

void main() {
  group('FormExpression', () {
    test('arithmetic, precedence and functions', () {
      expect(_eval('1 + 2 * 3'), 7);
      expect(_eval('(1 + 2) * -3'), -9);
      expect(_eval('10 - 2 - 3'), 5);
      expect(_eval('price * qty', {'price': '2.5', 'qty': 4}), 10);
      expect(_eval('round(10 / 3, 2)'), 3.33);
      expect(_eval('1 / 0'), isNull);
      expect(_eval('price * 2'), isNull);
      expect(_eval("first + ' ' + last", {'first': 'A', 'last': 'B'}), 'A B');
      expect(_eval('if(isEmpty(nick), name, nick)', {'name': 'N'}), 'N');
    });

    test('logic, nested paths and list columns', () {
      expect(
        _eval("age >= 18 && country == 'IN'", {'age': 20, 'country': 'IN'}),
        isTrue,
      );
      expect(_eval("d > '2024-01-01'", {'d': '2025-01-01'}), isTrue);
      expect(
        _eval('address.city', {
          'address': {'city': 'Pune'},
        }),
        'Pune',
      );
      expect(
        _eval('sum(items.price)', {
          'items': [
            {'price': 2},
            {'price': 3},
          ],
        }),
        5,
      );
      expect(_eval('{first-name}', {'first-name': 'x'}), 'x');
    });

    test('malformed input throws', () {
      for (final bad in ['1 +', '(1', 'nope(1)', '1 2', '#']) {
        expect(() => FormExpression.parse(bad), throwsFormatException);
      }
    });
  });

  group('logic', () {
    test('computed chains update and start clean', () {
      final c = _attached({
        'fields': [
          {'type': 'decimal', 'id': 'total', 'compute': 'sub + tax'},
          {'type': 'decimal', 'id': 'tax', 'compute': 'sub * 0.1'},
          {'type': 'decimal', 'id': 'sub', 'compute': 'price * qty'},
          {'type': 'number', 'id': 'price', 'initialValue': 100},
          {'type': 'number', 'id': 'qty', 'initialValue': 1},
        ],
      });
      expect(c.getValue('total'), 110);
      expect(c.isDirty, isFalse);
      c.setValue('qty', 2);
      expect(c.getValue('total'), 220);
      c.setValue('qty', 1);
      expect(c.isDirty, isFalse);
    });

    test('mutually dependent computed fields terminate', () {
      final c = _attached([
        {'type': 'number', 'id': 'a', 'compute': 'b + 1', 'initialValue': 1},
        {'type': 'number', 'id': 'b', 'compute': 'a + 1', 'initialValue': 1},
      ]);
      expect(c.getValue('a'), isA<num>());
    });

    test('expression conditions and new operators', () {
      final c = _attached([
        {'type': 'number', 'id': 'age'},
        {'type': 'text', 'id': 'license', 'visibleWhen': 'age >= 18'},
      ]);
      expect(c.state('license').visible.value, isFalse);
      c.setValue('age', 18);
      expect(c.state('license').visible.value, isTrue);

      bool check(String op, Object? value, Object? actual) =>
          ConditionEvaluator.evaluate(
            Condition.fromJson({'field': 'f', 'operator': op, 'value': value}),
            {'f': actual},
          );
      expect(check('notIn', ['a'], 'b'), isTrue);
      expect(check('between', [1, 5], 5), isTrue);
      expect(check('between', [1, 5], 6), isFalse);
      expect(check('matches', r'^\d+$', '12'), isTrue);
      expect(check('greaterThan', '2024-01-01', '2024-02-01'), isTrue);
      ConditionEvaluator.registerOperator(
        'even',
        (a, _) => a is int && a.isEven,
      );
      expect(check('even', null, 4), isTrue);
    });

    test('required child of a hidden group does not block submit', () {
      final c = _attached([
        {'type': 'switch', 'id': 'business'},
        {
          'type': 'group',
          'id': 'company',
          'visibleWhen': 'business == true',
          'fields': [
            {'type': 'text', 'id': 'gst', 'required': true},
          ],
        },
      ]);
      expect(c.submit(), {'business': null});
      c.setValue('business', true);
      expect(c.submit(), isNull);
    });

    test('nested groups round-trip', () {
      final c =
          _attached([
            {
              'type': 'group',
              'id': 'address',
              'nested': true,
              'fields': [
                {'type': 'text', 'id': 'address.city', 'name': 'city'},
              ],
            },
          ])..setFormData({
            'address': {'city': 'Pune'},
          }, asInitial: true);
      expect(c.isDirty, isFalse);
      expect(c.getValue('address.city'), 'Pune');
      expect(c.getFormData(), {
        'address': {'city': 'Pune'},
      });
    });

    test('loosely typed server JSON does not crash', () {
      final c = _attached([
        {'type': 'text', 'id': 'a', 'required': 'true', 'maxLength': '3'},
        {
          'type': 'number',
          'id': 'n',
          'validators': [
            {'type': 'min', 'value': '5'},
          ],
        },
        {'type': 'text', 'id': 'r', 'regex': '[', 'initialValue': 'x'},
      ]);
      c.setFormData({'a': 'abcd', 'n': 2});
      expect(c.validate(), isFalse);
      expect(c.getErrors().keys, ['a', 'n']);
    });
  });

  group('structure', () {
    test('addField registers children; removeField removes them', () {
      final c = _attached([
        {'type': 'text', 'id': 'a'},
        {'type': 'text', 'id': 'z'},
      ]);
      final group = FieldConfig.fromJson({
        'type': 'group',
        'id': 'g',
        'nested': true,
        'fields': [
          {'type': 'text', 'id': 'b', 'initialValue': 'B'},
        ],
      });
      for (var i = 0; i < 2; i++) {
        c.addField(group, index: 1);
        expect(c.fieldOrder, ['a', 'g', 'b', 'z']);
        expect(c.getFormData()['g'], {'b': 'B'});
        expect(c.isDirty, isFalse);
      }
      c.removeField('g');
      expect(c.fieldOrder, ['a', 'z']);
    });

    test('repeater syncs, validates and limits rows', () {
      final c = _attached({
        'fields': [
          {
            'type': 'repeater',
            'id': 'items',
            'minItems': 1,
            'maxItems': 2,
            'fields': [
              {'type': 'number', 'id': 'price', 'required': true},
            ],
          },
          {'type': 'number', 'id': 'total', 'compute': 'sum(items.price)'},
        ],
      });
      final r = c.repeater('items');
      expect(r.rows, hasLength(1));
      expect(c.isDirty, isFalse);
      expect(c.validate(), isFalse);
      r.rows.first.controller.setValue('price', 5);
      r.add({'price': 7});
      r.add();
      expect(r.rows, hasLength(2));
      expect(c.getValue('total'), 12);
      expect(c.validate(), isTrue);
      r.removeAt(0);
      expect(c.getFormData()['items'], [
        {'price': 7},
      ]);
      c.reset();
      expect(r.rows, hasLength(1));
      expect(c.isDirty, isFalse);
    });
  });

  group('async', () {
    test('a slow, outdated options answer is ignored', () async {
      final answers = <String, Completer<List<OptionItem>>>{};
      final c = _attached(
        [
          {'type': 'text', 'id': 'country'},
          {'type': 'dropdown', 'id': 'state', 'dependsOn': 'country'},
        ],
        controller: DynamicFormController(
          optionsLoader: (id, data) =>
              (answers['${data['country']}'] = Completer()).future,
        ),
      );
      c.setValue('country', 'A');
      c.setValue('country', 'B');
      answers['B']!.complete([const OptionItem(label: 'b', value: 'b')]);
      await pumpEventQueue();
      answers['A']!.complete([const OptionItem(label: 'a', value: 'a')]);
      await pumpEventQueue();
      expect(c.state('state').options.value.single.value, 'b');
    });

    test('loader failures are reported, then recoverable', () async {
      var fail = true;
      final c = _attached(
        [
          {'type': 'dropdown', 'id': 's'},
        ],
        controller: DynamicFormController(
          optionsLoader: (_, _) async => fail
              ? throw StateError('offline')
              : [const OptionItem(label: 'a', value: 'a')],
        ),
      );
      await pumpEventQueue();
      expect(c.state('s').optionsError.value, isStateError);
      fail = false;
      await c.reloadOptions('s');
      expect(c.state('s').optionsError.value, isNull);
      expect(c.state('s').options.value, hasLength(1));
    });

    test('async validators gate submitAsync and fail closed', () async {
      final c = _attached(
        [
          {
            'type': 'text',
            'id': 'user',
            'validators': [
              {'type': 'async', 'name': 'free'},
            ],
          },
        ],
        controller: DynamicFormController(
          asyncValidators: {
            'free': (v, _) async => switch (v) {
              'boom' => throw StateError('x'),
              'taken' => 'Taken',
              _ => null,
            },
          },
        ),
      );
      c.setValue('user', 'taken');
      expect(await c.submitAsync(), isNull);
      expect(c.getErrors(), {'user': 'Taken'});
      c.setValue('user', 'boom');
      expect(await c.submitAsync(), isNull);
      c.setValue('user', 'ok');
      expect(await c.submitAsync(), {'user': 'ok'});
      expect(c.submitting.value, isFalse);
    });
  });

  group('sources', () {
    test('JSON Schema', () {
      final c = _attached({
        'type': 'object',
        'required': ['name'],
        'properties': {
          'name': {'type': 'string', 'minLength': 2},
          'plan': {
            'enum': ['free', 'pro'],
          },
          'address': {r'$ref': r'#/$defs/address'},
          'tags': {
            'type': 'array',
            'items': {'type': 'string'},
          },
        },
        r'$defs': {
          'address': {
            'type': 'object',
            'properties': {
              'city': {'type': 'string'},
            },
          },
        },
      });
      expect(c.state('plan').config.type, FieldType.dropdown);
      expect(c.validateField('name'), isNotNull);
      final record = {
        'name': 'Asha',
        'plan': 'pro',
        'address': {'city': 'Pune'},
        'tags': ['a', 'b'],
      };
      c.setFormData(record);
      expect(c.submit(), record);
    });

    test('a circular schema is rejected instead of hanging', () {
      expect(
        () => FormParser.parse({
          'properties': {
            'self': {r'$ref': '#'},
          },
        }),
        throwsFormatException,
      );
    });

    test('a plain record round-trips', () {
      final record = {
        'name': 'Asha',
        'age': 30,
        'born': '1996-02-03',
        'active': true,
        'address': {'title': 'Home', 'pin': 411001},
        'orders': [
          {'sku': 'x', 'qty': 1},
        ],
      };
      final c = DynamicFormController()..attach(FormParser.fromData(record));
      addTearDown(c.dispose);
      expect(c.state('born').config.type, FieldType.date);
      expect(c.isDirty, isFalse);
      expect(c.getFormData(), record);
    });

    test('translated texts follow the locale; data is untouched', () {
      final config = FormParser.parse({
        'fields': [
          {
            'type': 'text',
            'id': 'a',
            'label': {'en': 'Name', 'hi': 'नाम'},
          },
        ],
        'data': {
          'title': {'en': 'raw'},
        },
      }, locale: 'hi_IN');
      expect(config.fields.single.label, 'नाम');
      expect(config.initialData['title'], {'en': 'raw'});
    });
  });

  group('widgets', () {
    Future<void> pump(
      WidgetTester tester,
      Widget form, {
      ThemeData? theme,
      double width = 800,
    }) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(body: form),
        ),
      );
      await tester.pump();
    }

    final themed = {
      'theme': {
        'light': {'primary': '#112233'},
        'dark': {'primary': '#AABBCC'},
      },
      'fields': [
        {
          'type': 'text',
          'id': 'a',
          'style': {
            'variant': 'filled',
            'fillColor': {'light': '#FFF', 'dark': '#000'},
            'borderColor': 'primary',
          },
        },
      ],
    };

    testWidgets('theme follows the app, and themeMode overrides it', (
      tester,
    ) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      (Color, Color?) colors() {
        final field = find.byType(TextField);
        return (
          Theme.of(tester.element(field)).colorScheme.primary,
          tester.widget<TextField>(field).decoration!.fillColor,
        );
      }

      await pump(
        tester,
        DynamicForm(controller: c, json: themed),
        theme: ThemeData.light(),
      );
      expect(colors(), (const Color(0xFF112233), const Color(0xFFFFFFFF)));
      await tester.enterText(find.byType(TextField), 'kept');
      await pump(
        tester,
        DynamicForm(controller: c, json: themed, themeMode: ThemeMode.dark),
        theme: ThemeData.light(),
      );
      await tester.pumpAndSettle();
      expect(colors(), (const Color(0xFFAABBCC), const Color(0xFF000000)));
      expect(find.text('kept'), findsOneWidget);
    });

    testWidgets('columns are responsive and hidden fields free space', (
      tester,
    ) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      final form = DynamicForm(
        controller: c,
        json: const {
          'columns': {'compact': 1, 'medium': 2},
          'fields': [
            {'type': 'text', 'id': 'a'},
            {'type': 'text', 'id': 'b'},
            {'type': 'divider'},
            {'type': 'label', 'label': 'static'},
          ],
        },
      );
      await pump(tester, form);
      final fields = find.byType(TextField);
      expect(
        tester.getTopLeft(fields.at(0)).dy,
        tester.getTopLeft(fields.at(1)).dy,
      );
      expect(find.text('static'), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);
      c.hideField('a');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(TextField)).dx, 0);
      c.showField('a');
      await pump(tester, form, width: 400);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(fields.at(1)).dy,
        greaterThan(tester.getTopLeft(fields.at(0)).dy),
      );
    });

    testWidgets('decimal typing is not rewritten; sync survives new JSON', (
      tester,
    ) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      Map<String, Object> json(String label) => {
        'fields': [
          {'type': 'decimal', 'id': 'd', 'label': label},
        ],
      };
      await pump(tester, DynamicForm(controller: c, json: json('A')));
      await tester.enterText(find.byType(TextField), '1.');
      await tester.pump();
      expect(find.text('1.'), findsOneWidget);
      await pump(tester, DynamicForm(controller: c, json: json('B')));
      c.setValue('d', 9.5);
      await tester.pump();
      expect(find.text('9.5'), findsOneWidget);
    });

    testWidgets('dropdown and autocomplete follow outside changes', (
      tester,
    ) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      const items = [
        {'label': 'India', 'value': 'IN'},
        {'label': 'Japan', 'value': 'JP'},
      ];
      await pump(
        tester,
        DynamicForm(
          controller: c,
          json: const [
            {'type': 'dropdown', 'id': 'd', 'items': items},
            {'type': 'autocomplete', 'id': 'a', 'items': items},
          ],
        ),
      );
      c
        ..setValue('d', 'IN')
        ..setValue('a', 'JP');
      await tester.pumpAndSettle();
      expect(find.text('India'), findsOneWidget);
      expect(find.text('Japan'), findsOneWidget);
      c.reset();
      await tester.pumpAndSettle();
      expect(find.text('India'), findsNothing);
      expect(find.text('Japan'), findsNothing);
    });

    testWidgets('date picker opens when today is out of range', (tester) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      await pump(
        tester,
        DynamicForm(
          controller: c,
          json: const [
            {
              'type': 'date',
              'id': 'd',
              'firstDate': '2001-01-01',
              'lastDate': '2001-12-31',
            },
          ],
        ),
      );
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(c.getValue('d'), startsWith('2001-12-31'));
      expect(find.textContaining('2001-12-31'), findsOneWidget);
    });

    testWidgets('repeater rows can be added, filled and removed', (
      tester,
    ) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      await pump(
        tester,
        DynamicForm(
          controller: c,
          json: const [
            {
              'type': 'repeater',
              'id': 'r',
              'itemLabel': 'Item {index}',
              'fields': [
                {'type': 'text', 'id': 't'},
              ],
            },
          ],
        ),
      );
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Item 2'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'x');
      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      expect(c.getValue('r'), [
        {'t': 'x'},
      ]);
      expect(find.text('x'), findsOneWidget);
    });

    testWidgets('setLocale translates labels and keeps values', (tester) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      await pump(
        tester,
        DynamicForm(
          controller: c,
          showSubmitButton: true,
          json: const [
            {
              'type': 'text',
              'id': 'a',
              'label': {'en': 'Name', 'hi': 'नाम'},
            },
          ],
        ),
      );
      await tester.enterText(find.byType(TextField), 'v');
      c.setLocale('hi');
      await tester.pumpAndSettle();
      expect(find.text('नाम'), findsOneWidget);
      expect(find.text('v'), findsOneWidget);
    });

    testWidgets('every built-in type renders in light and dark', (
      tester,
    ) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        for (final type in FieldType.values) {
          final c = DynamicFormController();
          await pump(
            tester,
            DynamicForm(
              key: UniqueKey(),
              controller: c,
              themeMode: mode,
              json: {
                'fields': [
                  {
                    'type': type == FieldType.switchField
                        ? 'switch'
                        : type.name,
                    'id': 'x',
                    'label': 'L',
                    'items': ['a', 'b'],
                    'fields': [
                      {'type': 'text', 'id': 'child'},
                    ],
                  },
                ],
              },
            ),
            width: 360,
          );
          expect(tester.takeException(), isNull, reason: '$type $mode');
          await tester.pumpWidget(const SizedBox());
          c.dispose();
        }
      }
    });

    testWidgets('multi-step: nested errors block the next step', (
      tester,
    ) async {
      final c = DynamicFormController();
      addTearDown(c.dispose);
      await pump(
        tester,
        DynamicForm(
          controller: c,
          json: const {
            'steps': [
              {
                'title': 'One',
                'fields': [
                  {
                    'type': 'group',
                    'id': 'g',
                    'fields': [
                      {'type': 'text', 'id': 'a', 'required': true},
                    ],
                  },
                ],
              },
              {
                'title': 'Two',
                'fields': [
                  {'type': 'text', 'id': 'b'},
                ],
              },
            ],
          },
        ),
      );
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      expect(c.getErrors().keys, ['a']);
      expect(tester.widget<Stepper>(find.byType(Stepper)).currentStep, 0);
      c.setValue('a', 'ok');
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      expect(tester.widget<Stepper>(find.byType(Stepper)).currentStep, 1);
    });
  });
}
