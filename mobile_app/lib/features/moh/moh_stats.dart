import '../../data/models/models.dart';
import '../../data/repositories/app_repositories.dart';
import '../parent/vaccines/vaccine_schedule.dart';
import '../phm/growth_record/growth_zone.dart';
import '../phm/phm_rules.dart';

/// One PHM area on the MOH overview.
class AreaSummary {
  AreaSummary(this.areaId);
  final String areaId;
  int mothers = 0;
  int children = 0;

  /// Children whose latest weight is below −2 SD, or whose vaccines are late.
  int toWatch = 0;

  /// Newest `updatedAt` of any record of the area (phone clock of the PHM).
  DateTime? lastRecord;
}

class MohOverview {
  const MohOverview({
    required this.childrenUnder5,
    required this.pregnant,
    required this.weighingUpToDate,
    required this.vaccinesOnTime,
    required this.areas,
  });

  final int childrenUnder5;
  final int pregnant;

  /// Share (0–1) of children under 5 whose next weighing is not overdue.
  final double weighingUpToDate;

  /// Share (0–1) of children under 5 with no late vaccine visit.
  final double vaccinesOnTime;
  final List<AreaSummary> areas;
}

/// One calendar month, as in the MOH monthly return.
class MonthReport {
  const MonthReport({
    required this.month,
    required this.childrenWeighed,
    required this.lowWeight,
    required this.vaccinesGiven,
    required this.childrenVaccinesLate,
    required this.pregnancyVisits,
    required this.babiesBorn,
  });

  /// First day of the month.
  final DateTime month;
  final int childrenWeighed;
  final int lowWeight;
  final int vaccinesGiven;
  final int childrenVaccinesLate;
  final int pregnancyVisits;
  final int babiesBorn;

  /// One CSV line per measure (paste into a spreadsheet or an email).
  String toCsv(String mohId) {
    final m = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    return [
      'moh,month,measure,value',
      '$mohId,$m,children_weighed,$childrenWeighed',
      '$mohId,$m,low_weight,$lowWeight',
      '$mohId,$m,vaccines_given,$vaccinesGiven',
      '$mohId,$m,children_vaccines_late,$childrenVaccinesLate',
      '$mohId,$m,pregnancy_visits,$pregnancyVisits',
      '$mohId,$m,babies_born,$babiesBorn',
    ].join('\n');
  }
}

/// Every record of the MOH division that is on this phone, grouped once so
/// the overview and reports are simple counts. A supervisor's phone pulls
/// all `<mohId>-…` areas (PullService); nothing here needs the network.
///
/// The numbers are only as fresh as the last sync of each PHM's phone and of
/// this phone; the screens say so.
class MohData {
  MohData._(this.mothers, this.children, this.growth, this.vaccines, this.visits, this.reference);

  final List<Mother> mothers;
  final List<Child> children;
  final Map<String, List<GrowthMeasurement>> growth; // childId → oldest first
  final Map<String, List<Vaccination>> vaccines; // childId →
  final List<MaternalVisit> visits;

  /// WHO weight-for-age table; null = low weight is not counted.
  final GrowthReference? reference;

  late final Map<String, Mother> _motherById = {for (final m in mothers) m.id: m};

  static Future<MohData> load(AppRepositories repos, {GrowthReference? reference}) async {
    final growth = <String, List<GrowthMeasurement>>{};
    for (final g in await repos.growth.list(orderBy: 'measured_on')) {
      (growth[g.childId] ??= []).add(g);
    }
    final vaccines = <String, List<Vaccination>>{};
    for (final v in await repos.vaccinations.list()) {
      (vaccines[v.childId] ??= []).add(v);
    }
    return MohData._(
      await repos.mothers.list(orderBy: 'full_name COLLATE NOCASE'),
      await repos.children.list(),
      growth,
      vaccines,
      await repos.visits.list(),
      reference,
    );
  }

  String? areaOfChild(Child c) => _motherById[c.motherId]?.areaId;

  bool _under5(Child c, DateTime day) =>
      !c.dateOfBirth.isAfter(day) && ageInMonths(c.dateOfBirth, day) < childFollowUpMonths;

  /// Next weighing date: monthly under 2 years, every 3 months to 5 years.
  DateTime _nextWeighing(Child c) {
    final from = growth[c.id]?.lastOrNull?.measuredOn ?? c.dateOfBirth;
    return addMonths(from, weighingIntervalMonths(ageInMonths(c.dateOfBirth, from)));
  }

  double? _z(Child c, GrowthMeasurement g) => reference?.weightForAgeZ(c.sex, c.dateOfBirth, g.measuredOn, g.weightKg);

  bool _lowWeight(Child c, GrowthMeasurement g) => (_z(c, g) ?? 0) < -2;

  /// Late vaccines on [day], counting only doses given by then.
  bool _vaccinesLate(Child c, DateTime day) {
    final given = [
      for (final v in vaccines[c.id] ?? const <Vaccination>[])
        if (!v.givenOn.isAfter(day)) v,
    ];
    return !VaccineCard.build(c.dateOfBirth, given, day).onTrack;
  }

  MohOverview overview(DateTime today) {
    final kids = children.where((c) => _under5(c, today)).toList();
    final weighedOk = kids.where((c) => !dateOnly(_nextWeighing(c)).isBefore(dateOnly(today))).length;
    final vaccOk = kids.where((c) => !_vaccinesLate(c, today)).length;

    final areas = <String, AreaSummary>{};
    AreaSummary area(String id) => areas[id] ??= AreaSummary(id);
    void touch(AreaSummary a, DateTime t) {
      if (a.lastRecord == null || t.isAfter(a.lastRecord!)) a.lastRecord = t;
    }

    for (final m in mothers) {
      touch(area(m.areaId)..mothers += 1, m.updatedAt);
    }
    for (final v in visits) {
      if (_motherById[v.motherId] case final m?) touch(area(m.areaId), v.updatedAt);
    }
    for (final c in children) {
      final id = areaOfChild(c);
      if (id == null) continue;
      final a = area(id);
      touch(a, c.updatedAt);
      for (final g in growth[c.id] ?? const <GrowthMeasurement>[]) {
        touch(a, g.updatedAt);
      }
      for (final v in vaccines[c.id] ?? const <Vaccination>[]) {
        touch(a, v.updatedAt);
      }
      if (!_under5(c, today)) continue;
      a.children++;
      final latest = growth[c.id]?.lastOrNull;
      if ((latest != null && _lowWeight(c, latest)) || _vaccinesLate(c, today)) a.toWatch++;
    }

    return MohOverview(
      childrenUnder5: kids.length,
      pregnant: mothers.where((m) => m.isPregnant).length,
      weighingUpToDate: kids.isEmpty ? 0 : weighedOk / kids.length,
      vaccinesOnTime: kids.isEmpty ? 0 : vaccOk / kids.length,
      areas: areas.values.toList()..sort((a, b) => a.areaId.compareTo(b.areaId)),
    );
  }

  /// The monthly return for the month of [anyDay]. Late vaccines are counted
  /// at the end of the month (or [today], if the month is not over).
  MonthReport report(DateTime anyDay, DateTime today) {
    final start = DateTime(anyDay.year, anyDay.month);
    final end = DateTime(anyDay.year, anyDay.month + 1);
    bool inMonth(DateTime d) => !d.isBefore(start) && d.isBefore(end);
    final checkDay = end.subtract(const Duration(days: 1)).isAfter(today)
        ? today
        : end.subtract(const Duration(days: 1));

    var weighed = 0, low = 0;
    for (final c in children) {
      final inThisMonth = (growth[c.id] ?? const <GrowthMeasurement>[]).where((g) => inMonth(g.measuredOn));
      if (inThisMonth.isEmpty) continue;
      weighed++;
      if (_lowWeight(c, inThisMonth.last)) low++;
    }
    return MonthReport(
      month: start,
      childrenWeighed: weighed,
      lowWeight: low,
      vaccinesGiven: vaccines.values.expand((v) => v).where((v) => inMonth(v.givenOn)).length,
      childrenVaccinesLate: children.where((c) => _under5(c, checkDay) && _vaccinesLate(c, checkDay)).length,
      pregnancyVisits: visits.where((v) => inMonth(v.visitDate)).length,
      babiesBorn: children.where((c) => inMonth(c.dateOfBirth)).length,
    );
  }
}
