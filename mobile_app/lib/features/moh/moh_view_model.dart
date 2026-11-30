import 'package:material_ui/material_ui.dart';

import '../../core/sync/sync_controller.dart';
import '../../data/models/models.dart';
import '../../data/repositories/app_repositories.dart';
import '../phm/growth_record/growth_zone.dart';
import 'moh_stats.dart';

/// Overview, mothers and reports for a supervisor or admin (C-screens of the
/// MOH office). Everything comes from the phone's copy of the division's
/// records, so it opens with no signal; pull to refresh syncs first.
class MohViewModel extends ChangeNotifier {
  MohViewModel(this.repos, {required this.mohId, this.sync, DateTime Function()? clock, this.reference})
    : _clock = clock ?? DateTime.now {
    sync?.addListener(_onSync);
  }

  final AppRepositories repos;
  final String mohId;
  final SyncController? sync;
  final DateTime Function() _clock;

  /// For tests; the app loads the WHO table from assets.
  final Future<GrowthReference?>? reference;

  bool loading = true;
  DateTime today = DateTime.now();
  MohData? data;
  MohOverview? overview;
  String query = '';

  /// Months offered on the report screen: this one and the two before.
  List<DateTime> get months => [for (var i = 2; i >= 0; i--) DateTime(today.year, today.month - i)];
  late DateTime month = DateTime(today.year, today.month);
  MonthReport? get report => data?.report(month, today);

  int _seenRuns = -1;

  List<Mother> get mothers {
    final all = data?.mothers ?? const <Mother>[];
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all.where((m) => m.fullName.toLowerCase().contains(q) || m.phone.contains(q)).toList();
  }

  int childrenOf(String motherId) => data?.children.where((c) => c.motherId == motherId).length ?? 0;

  /// Area ids seen in the records, for the admin's "Add mother" area picker.
  List<String> get areaIds => overview?.areas.map((a) => a.areaId).toList() ?? const [];

  Future<void> load() async {
    _seenRuns = sync?.runs ?? 0;
    today = _clock();
    data = await MohData.load(repos, reference: await (reference ?? GrowthReference.load()));
    overview = data!.overview(today);
    loading = false;
    notifyListeners();
  }

  void search(String text) {
    query = text;
    notifyListeners();
  }

  void pickMonth(DateTime m) {
    month = m;
    notifyListeners();
  }

  Future<void> refresh() async {
    await sync?.sendNow();
    await load();
  }

  void _onSync() {
    if (sync != null && !sync!.syncing && sync!.runs != _seenRuns) load();
  }

  @override
  void dispose() {
    sync?.removeListener(_onSync);
    super.dispose();
  }
}
