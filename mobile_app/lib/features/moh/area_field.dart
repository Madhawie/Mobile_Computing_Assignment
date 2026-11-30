import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../shared/widgets/widgets.dart';

/// PHM area: pick one seen in the records, or type a new one. It must be an
/// area of this MOH (`<mohId>-…`), the server's rule.
class AreaField extends StatelessWidget {
  const AreaField({
    super.key,
    required this.controller,
    required this.mohId,
    required this.knownAreas,
    required this.example,
  });

  final TextEditingController controller;
  final String mohId;
  final List<String> knownAreas;
  final String example;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledField(
          label: t.areaLabel,
          controller: controller,
          hint: t.areaHint(example),
          validator: (v) {
            final a = (v ?? '').trim().toLowerCase();
            return a.startsWith('$mohId-') && a.length > mohId.length + 1 ? null : t.areaRequired(example);
          },
        ),
        if (knownAreas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final a in knownAreas) ActionChip(label: Text(a), onPressed: () => controller.text = a)],
            ),
          ),
      ],
    );
  }
}
