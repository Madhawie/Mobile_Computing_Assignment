import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/routes.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/widgets.dart';
import '../moh_view_model.dart';

/// C2 · Mothers of the whole division: search, open a record; admins can
/// add a mother (supervisors only correct records, the server's rule).
class MohMothersScreen extends StatelessWidget {
  const MohMothersScreen({super.key, required this.canAdd});
  final bool canAdd;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final vm = context.watch<MohViewModel>();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: [
          Text(t.mohName(vm.mohId), style: Theme.of(context).textTheme.bodySmall),
          Text(t.tabMothers, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          TextField(
            onChanged: vm.search,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: t.searchHint),
          ),
          const SizedBox(height: 10),
          if (canAdd) ...[
            PrimaryButton(
              label: t.addMother,
              icon: Icons.add_rounded,
              onPressed: () async {
                await context.push(Routes.phmAddMother);
                await vm.load();
              },
            ),
            const SizedBox(height: 10),
          ] else ...[
            Text(t.viewOnly, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 10),
          ],
          if (!vm.loading && vm.mothers.isEmpty) Text(t.noResults),
          for (final m in vm.mothers)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: RecordTile(
                title: m.fullName,
                subtitle: [
                  m.areaId,
                  t.childrenCount(vm.childrenOf(m.id)),
                  if (m.isPregnant && m.gestationWeeks != null) t.pregnantWeeks(m.gestationWeeks!),
                ].join(' · '),
                onTap: () async {
                  await context.push(Routes.mohMother(m.id));
                  await vm.load();
                },
              ),
            ),
        ],
      ),
    );
  }
}
