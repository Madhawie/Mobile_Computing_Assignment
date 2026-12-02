import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/sync/sync_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/widgets.dart';
import '../../phm/phm_format.dart';
import '../moh_stats.dart';
import '../moh_view_model.dart';

/// C1 · Area overview: four numbers for the division and one line per PHM
/// area, with how many children to watch and how fresh its records are.
class MohOverviewScreen extends StatelessWidget {
  const MohOverviewScreen({super.key});

  /// An area with no new record for this many days gets a warning chip.
  static const quietAfterDays = 3;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final vm = context.watch<MohViewModel>();
    final auth = context.watch<AuthController>();
    final f = PhmFormat(context);
    final locale = Localizations.localeOf(context).toString();
    final o = vm.overview;
    final pct = NumberFormat.percentPattern(locale);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${t.mohName(vm.mohId)} · ${DateFormat.MMMM(locale).format(vm.today)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(tooltip: t.signOut, icon: const Icon(Icons.logout_rounded), onPressed: auth.signOut),
              ],
            ),
            Text(t.areaOverview, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            if (vm.loading)
              const Center(
                child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
              )
            else if (o == null || (o.areas.isEmpty))
              StatusBanner(kind: StatusKind.warn, message: t.noAreaRecords)
            else ...[
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.8,
                children: [
                  _Stat('${o.childrenUnder5}', t.childrenUnder5, highlight: true),
                  _Stat('${o.pregnant}', t.pregnantMothers),
                  _Stat(pct.format(o.weighingUpToDate), t.weighingUpToDate),
                  _Stat(pct.format(o.vaccinesOnTime), t.vaccinesOnTime),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text(t.phmAreas, style: Theme.of(context).textTheme.titleMedium),
              ),
              for (final a in o.areas) _AreaTile(area: a, format: f, today: vm.today),
              const SizedBox(height: 8),
              Text(t.countedOnPhone(_lastSyncText(context, f)), style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  static String _lastSyncText(BuildContext context, PhmFormat f) {
    SyncController? sync;
    try {
      sync = context.read<SyncController>();
    } on ProviderNotFoundException {
      sync = null;
    }
    final last = sync?.lastSyncAt;
    return last == null ? f.t.neverSynced : f.t.lastSyncAt('${f.date(last)} ${DateFormat.Hm().format(last)}');
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, {this.highlight = false});
  final String value;
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: highlight ? AppColors.mohLight : AppColors.surface,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: highlight ? AppColors.warn : AppColors.muted,
          ),
        ),
      ],
    ),
  );
}

class _AreaTile extends StatelessWidget {
  const _AreaTile({required this.area, required this.format, required this.today});
  final AreaSummary area;
  final PhmFormat format;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final t = format.t;
    final last = area.lastRecord?.toLocal();
    final quiet = last == null ? null : today.difference(last).inDays;
    final chip = quiet != null && quiet >= MohOverviewScreen.quietAfterDays
        ? StatusChip(kind: StatusKind.warn, label: t.quietDays(quiet))
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RecordTile(
        title: area.areaId,
        subtitle: [
          t.areaLine(area.mothers, area.children, area.toWatch),
          if (last != null) t.lastRecordOn(format.date(last)),
        ].join('\n'),
        avatarBackground: AppColors.mohLight,
        avatarForeground: AppColors.mohDark,
        trailing: chip,
      ),
    );
  }
}
