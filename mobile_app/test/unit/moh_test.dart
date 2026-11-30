import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:little_bloom/app/router.dart';
import 'package:little_bloom/app/routes.dart';
import 'package:little_bloom/core/auth/auth_controller.dart';
import 'package:little_bloom/core/constants/app_language.dart';
import 'package:little_bloom/core/network/api_client.dart';
import 'package:little_bloom/core/storage/app_database.dart';
import 'package:little_bloom/data/models/models.dart';
import 'package:little_bloom/data/repositories/app_repositories.dart';
import 'package:little_bloom/features/moh/moh_stats.dart';
import 'package:little_bloom/features/phm/growth_record/growth_zone.dart';
import 'package:little_bloom/features/phm/phm_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/fake_auth_api.dart';
import '../helpers/mother_data.dart';

void main() {
  final today = DateTime(2026, 11, 25);
  final who = GrowthReference.fromJson(
      jsonDecode(File('assets/growth/wfa_lms.json').readAsStringSync()) as Map<String, dynamic>);

  group('MOH counts', () {
    late AppDatabase store;
    late AppRepositories repos;

    /// Two areas, each: a pregnant mother, a girl on track (weighed this
    /// month), a boy of 3 with late vaccines and no weight. In glg-west also
    /// a baby of 6 months in the red zone with no vaccines.
    setUp(() async {
      sqfliteFfiInit();
      store = await AppDatabase.open(factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      repos = AppRepositories(store);
      await addTestFamily(repos, today, motherId: 'east-1', areaId: 'glg-east');
      final west = await addTestFamily(repos, today, motherId: 'west-1', areaId: 'glg-west');
      final dob = addMonths(today, -6);
      final small = await repos.children.create(Child(
        id: '', version: 0, updatedAt: today, deviceId: '', motherId: west.mother.id, name: 'Test Small',
        sex: Sex.girl, dateOfBirth: dob, birthWeightKg: 2.2,
      ));
      await repos.growth.create(GrowthMeasurement(
        id: '', version: 0, updatedAt: today, deviceId: '', childId: small.id, measuredOn: today, weightKg: 5.0,
      ));
    });
    tearDown(() => store.close());

    test('overview: totals, shares and one line per area', () async {
      final o = (await MohData.load(repos, reference: who)).overview(today);
      expect((o.childrenUnder5, o.pregnant), (5, 2));
      expect(o.weighingUpToDate, closeTo(3 / 5, 1e-9)); // the boys were never weighed
      expect(o.vaccinesOnTime, closeTo(2 / 5, 1e-9)); // the girls only
      expect(o.areas.map((a) => (a.areaId, a.mothers, a.children, a.toWatch)),
          [('glg-east', 1, 2, 1), ('glg-west', 1, 3, 2)]);
      expect(o.areas.first.lastRecord, isNotNull);
    });

    test('November report: weighed, low weight, visits, late vaccines', () async {
      final r = (await MohData.load(repos, reference: who)).report(today, today);
      expect(
          (r.childrenWeighed, r.lowWeight, r.vaccinesGiven, r.childrenVaccinesLate, r.pregnancyVisits, r.babiesBorn),
          (3, 1, 0, 3, 2, 0));
      expect(r.toCsv('glg').split('\n'), contains('glg,2026-11,low_weight,1'));
    });

    test('October report counts what was true at the end of October', () async {
      final r = (await MohData.load(repos, reference: who)).report(DateTime(2026, 10, 3), today);
      expect((r.month, r.childrenWeighed, r.pregnancyVisits, r.childrenVaccinesLate), (DateTime(2026, 10), 0, 0, 3));
    });

    test('without the WHO table nothing is counted as low weight', () async {
      final r = (await MohData.load(repos)).report(today, today);
      expect(r.lowWeight, 0);
    });

    test('areas offered to an admin are the ones in the records', () async {
      expect(await repos.mothers.areaIds(), ['glg-east', 'glg-west']);
    });
  });

  group('who may open what', () {
    Future<AuthController> signedIn(String phone) async {
      final auth = makeAuth();
      await auth.setLanguage(AppLanguage.english);
      auth.choosePath(fakeUsers[phone]!.$1 == 'mother' ? SignInPath.mother : SignInPath.staff);
      await auth.requestCode(phone);
      await auth.verifyCode(fakeCode);
      if (auth.needsPin) await auth.setPin('2468');
      return auth;
    }

    test('supervisor and admin open PHM record pages, not the PHM tabs', () async {
      for (final phone in ['+94700000004', '+94700000001']) {
        final auth = await signedIn(phone);
        expect(authRedirect(auth, Routes.phmMother('m1')), isNull, reason: phone);
        expect(authRedirect(auth, Routes.phmAddMother), isNull);
        expect(authRedirect(auth, Routes.phmHome), Routes.mohHome);
        expect(authRedirect(auth, Routes.phmRegister), Routes.mohHome);
        expect(authRedirect(auth, Routes.mohReports), isNull);
      }
    });

    test('a PHM still cannot open the MOH office; a mother no staff page', () async {
      final phm = await signedIn('+94700000002');
      expect(authRedirect(phm, Routes.mohHome), Routes.phmHome);
      expect(authRedirect(phm, Routes.mohMother('m1')), Routes.phmHome);
      final mother = await signedIn('+94771234567');
      expect(authRedirect(mother, Routes.phmMother('m1')), Routes.motherHome);
    });
  });

  group('staff API', () {
    late List<http.Request> seen;
    ApiClient client(Object Function(http.Request) answer, {int status = 200}) {
      seen = [];
      return ApiClient(
        baseUrl: 'http://test',
        tokenProvider: () => 'admin-token',
        client: MockClient((req) async {
          seen.add(req);
          return http.Response(jsonEncode(answer(req)), status, headers: {'content-type': 'application/json'});
        }),
      );
    }

    final member = {
      'id': '6f1d0000-0000-4000-8000-000000000001', 'name': 'Test PHM New', 'phone': '+94710000099',
      'role': 'phm', 'areaId': 'glg-north', 'isActive': true, 'createdAt': '2026-11-30T08:00:00Z',
    };

    test('create sends name, phone, role and area with the admin token', () async {
      final api = client((_) => member, status: 201);
      final s = (await api.createStaff(name: 'Test PHM New', phone: '+94710000099', role: 'phm', areaId: 'glg-north')).data;
      expect(seen.single.url.path, '/api/staff');
      expect(seen.single.headers['Authorization'], 'Bearer admin-token');
      expect(jsonDecode(seen.single.body), {'name': 'Test PHM New', 'phone': '+94710000099', 'role': 'phm', 'areaId': 'glg-north'});
      expect((s.role, s.areaId, s.createdAt.isUtc), ('phm', 'glg-north', true));
    });

    test('list and revoke', () async {
      final api = client((req) => req.url.path.endsWith('/revoke') ? {'id': member['id'], 'revokedDevices': 2} : [member]);
      expect((await api.staff()).data.single.name, 'Test PHM New');
      expect((await api.revokeStaff(member['id'] as String)).data, 2);
      expect(seen.last.url.path, '/api/staff/${member['id']}/revoke');
    });
  });
}
