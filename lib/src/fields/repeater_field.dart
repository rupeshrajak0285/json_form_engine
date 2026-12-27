import 'package:flutter/material.dart';

import '../controllers/dynamic_form_controller.dart';
import '../models/field_config.dart';
import '../widgets/field_grid.dart';
import 'field_label.dart';

/// Renderer for `repeater` fields: a list of sub-forms the user can extend.
///
/// ```json
/// {"type": "repeater", "id": "items", "label": "Items",
///  "minItems": 1, "maxItems": 5, "itemLabel": "Item {index}",
///  "fields": [{"type": "text", "id": "name", "label": "Name"}]}
/// ```
class DynamicRepeaterField extends StatelessWidget {
  /// Creates a repeater field.
  const DynamicRepeaterField({
    super.key,
    required this.field,
    required this.controller,
  });

  /// Field configuration.
  final FieldConfig field;

  /// Owning form controller.
  final DynamicFormController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state(field.id);
    final repeater = controller.repeater(field.id);
    final l10n = controller.l10n;
    final itemLabel = field.ex<String>('itemLabel') ?? '{index}';
    return ListenableBuilder(
      listenable: Listenable.merge([
        repeater.revision,
        state.enabled,
        state.error,
      ]),
      builder: (context, _) {
        final editable = state.enabled.value && !field.readOnly;
        final rows = repeater.rows;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FieldLabel(field: field),
            for (final (i, row) in rows.indexed)
              Card.outlined(
                key: ValueKey(row.id),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              itemLabel.replaceAll('{index}', '${i + 1}'),
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            tooltip: l10n.message('remove'),
                            onPressed: editable && repeater.canRemove
                                ? () => repeater.removeAt(i)
                                : null,
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: AbsorbPointer(
                          absorbing: !editable,
                          child: FieldGrid(
                            fields: field.fields,
                            controller: row.controller,
                            columns: field.extra['columns'],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.add),
                label: Text(
                  field.ex<String>('addLabel') ?? l10n.message('add'),
                ),
                onPressed: editable && repeater.canAdd ? repeater.add : null,
              ),
            ),
            FieldErrorText(state.error.value),
          ],
        );
      },
    );
  }
}
