import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/widgets.dart';
import '../moh_view_model.dart';

/// C3 · Monthly report: the counts of the MOH monthly return for one of the
/// last three months, copied as CSV (no PDF library is needed).
class MohReportsScreen extends StatelessWidget {
  const MohReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final vm = context.watch<MohViewModel>();
    final locale = Localizations.localeOf(context).toString();
    final r = vm.report;

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Text(t.mohName(vm.mohId), style: Theme.of(context).textTheme.bodySmall),
          Text(t.monthlyReport, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          ChoiceToggle<DateTime>(
            options: [for (final m in vm.months) ChoiceOption(m, DateFormat.MMM(locale).format(m))],
            selected: vm.month,
            onChanged: vm.pickMonth,
          ),
          const SizedBox(height: 12),
          if (r != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
              child: Column(
                children: [
                  _Row(t.childrenWeighed, r.childrenWeighed),
                  _Row(t.lowWeightCount, r.lowWeight),
                  _Row(t.vaccinesGiven, r.vaccinesGiven),
                  _Row(t.childrenVaccinesLate, r.childrenVaccinesLate),
                  _Row(t.pregnancyVisitsCount, r.pregnancyVisits),
                  _Row(t.babiesBorn, r.babiesBorn, last: true),
                ],
              ),
            ),
            const SizedBox(height: 12),
            StatusBanner(kind: StatusKind.warn, message: t.reportNote),
            const SizedBox(height: 16),
            PrimaryButton(
              label: t.copyReport,
              icon: Icons.copy_rounded,
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: r.toCsv(vm.mohId)));
                messenger.showSnackBar(SnackBar(content: Text(t.reportCopied)));
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.last = false});
  final String label;
  final int value;
  final bool last;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12),
    decoration: BoxDecoration(
      border: last ? null : const Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
        Text(NumberFormat.decimalPattern().format(value), style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );
}
