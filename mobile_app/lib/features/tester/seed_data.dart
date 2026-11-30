import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../data/models/models.dart';
import '../../data/repositories/app_repositories.dart';
import '../phm/phm_rules.dart';

/// Synthetic families for the experiments (E1 data volume: 50 / 500 / 5000).
///
/// Same shape as the server's seed (`POST /api/experiments/seed`): per
/// mother 2 pregnancy visits, 1 child, 3 weighings and 2 vaccines, so 9
/// records per family. The same [seed] always gives the same data, so runs
/// are repeatable. Names are made up from common first names and surnames;
/// phone numbers are random in the +94 70 range. Never real people.
class SeedLoader {
  SeedLoader(this.repos, {this.seed = 42, DateTime? today}) : today = dateOnly(today ?? DateTime.now());

  final AppRepositories repos;
  final int seed;
  final DateTime today;

  static const recordsPerFamily = 9;

  static const _first = [
    'Dilani', 'Nadeesha', 'Chamari', 'Ishara', 'Kavindi', 'Sachini', 'Tharushi', 'Anoma', 'Malathi', 'Kalaivani',
    'Priya', 'Fathima', 'Rinoza', 'Shamila', 'Nirosha', 'Hasini', 'Dulani', 'Gayani', 'Sewwandi', 'Yasodha',
  ];
  static const _last = [
    'Perera', 'Silva', 'Fernando', 'Jayasinghe', 'Bandara', 'Herath', 'Rathnayake', 'Wickramasinghe', 'Dissanayake',
    'Kumari', 'Selvaraj', 'Sivakumar', 'Mohamed', 'Rizvi', 'Senanayake', 'Gunawardena',
  ];
  static const _children = ['Senuth', 'Nethmi', 'Kavin', 'Hiruni', 'Dinuk', 'Sanduni', 'Arjun', 'Aisha', 'Yohan', 'Tharu'];

  /// Adds about [records] records (whole families, the last one cut short)
  /// in [areaId]. Each record also gets an outbox row, like a PHM's entry,
  /// so the first sync uploads them. Returns how many records were made.
  ///
  /// Ids are UUIDs (the server requires them) made from the seed and the
  /// number of records already on the phone, so loading twice never clashes
  /// and the same steps give the same ids.
  Future<int> load(int records, {required String areaId}) async {
    final batch = (await repos.mothers.list()).length;
    final r = math.Random(seed + batch);
    String id(String what) => const Uuid().v5(Namespace.url.value, 'littlebloom-seed/$seed/$batch/$what');
    final mothers = <Mother>[], visits = <MaternalVisit>[], children = <Child>[];
    final growth = <GrowthMeasurement>[], vaccines = <Vaccination>[];
    final phones = <String>{};
    var made = 0;
    final families = (records / recordsPerFamily).ceil();

    for (var f = 0; f < families && made < records; f++) {
      String phone;
      do {
        phone = '+9470${r.nextInt(10000000).toString().padLeft(7, '0')}';
      } while (!phones.add(phone));
      final pregnant = r.nextDouble() < 0.3;
      final weeks = 8 + r.nextInt(30);
      final mother = Mother(
        id: id('m$f'), version: 0, updatedAt: today, deviceId: '',
        fullName: '${_first[r.nextInt(_first.length)]} ${_last[r.nextInt(_last.length)]}', phone: phone,
        age: 18 + r.nextInt(23), address: 'No. ${1 + r.nextInt(200)}, Test Road', areaId: areaId,
        isPregnant: pregnant, gestationWeeks: pregnant ? weeks : null,
        dueDate: pregnant ? today.add(Duration(days: (40 - weeks) * 7)) : null,
      );
      final take = <void Function()>[
        () => mothers.add(mother),
        for (var v = 0; v < 2; v++)
          () {
            final date = today.subtract(Duration(days: 14 + 28 * (1 - v) + r.nextInt(7)));
            visits.add(MaternalVisit(
              id: id('v$f-$v'), version: 0, updatedAt: today, deviceId: '', motherId: mother.id,
              visitDate: date, gestationWeeks: 8 + r.nextInt(30), weightKg: 45 + r.nextInt(35) + r.nextInt(10) / 10,
              bpSystolic: 100 + r.nextInt(36), bpDiastolic: 60 + r.nextInt(29),
              nextVisit: date.add(const Duration(days: 28)),
            ));
          },
      ];
      final dob = today.subtract(Duration(days: 30 + r.nextInt(1700)));
      final sex = r.nextBool() ? Sex.boy : Sex.girl;
      final child = Child(
        id: id('c$f'), version: 0, updatedAt: today, deviceId: '', motherId: mother.id,
        name: _children[r.nextInt(_children.length)], sex: sex, dateOfBirth: dob,
        birthWeightKg: 2.3 + r.nextInt(18) / 10,
      );
      take.add(() => children.add(child));
      final ageMonths = ageInMonths(dob, today);
      for (var g = 0; g < 3; g++) {
        take.add(() {
          final at = math.max(0, ageMonths - (2 - g) * 3 - 1);
          growth.add(GrowthMeasurement(
            id: id('g$f-$g'), version: 0, updatedAt: today, deviceId: '', childId: child.id,
            measuredOn: addMonths(dob, at), weightKg: _typicalWeight(at) * (0.9 + r.nextDouble() * 0.2),
          ));
        });
      }
      take.add(() => vaccines.add(Vaccination(
            id: id('x$f-0'), version: 0, updatedAt: today, deviceId: '', childId: child.id,
            vaccine: 'BCG', dose: 1, givenOn: dob)));
      take.add(() {
        final at = addMonths(dob, 2);
        vaccines.add(Vaccination(
          id: id('x$f-1'), version: 0, updatedAt: today, deviceId: '', childId: child.id,
          vaccine: 'Pentavalent', dose: 1, givenOn: at.isAfter(today) ? today : at));
      });
      for (final add in take) {
        if (made == records) break;
        add();
        made++;
      }
    }
    // Parents before children, so the outbox sends them in a valid order.
    await repos.mothers.createMany(mothers);
    await repos.visits.createMany(visits);
    await repos.children.createMany(children);
    await repos.growth.createMany(growth);
    await repos.vaccinations.createMany(vaccines);
    return made;
  }

  /// Rough WHO median weight (kg) at [months]; enough for test data.
  static double _typicalWeight(int months) => months <= 6
      ? 3.3 + 0.7 * months
      : months <= 12
          ? 7.5 + 0.3 * (months - 6)
          : 9.3 + 0.2 * (months - 12);
}
