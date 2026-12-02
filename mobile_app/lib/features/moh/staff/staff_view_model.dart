import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_models.dart';

/// Staff accounts (admin). Unlike records, accounts live only on the
/// server, so this screen needs signal; it says so instead of failing.
class StaffViewModel extends ChangeNotifier {
  StaffViewModel(this.api);

  final ApiClient api;

  bool loading = true;
  bool offline = false;
  String? errorCode;
  List<StaffMember> staff = const [];

  Future<void> load() async {
    loading = true;
    notifyListeners();
    try {
      staff = (await api.staff()).data
        ..sort((a, b) => (a.role == b.role ? a.name.compareTo(b.name) : a.role.compareTo(b.role)));
      offline = false;
      errorCode = null;
    } on NetworkFailure {
      offline = true;
    } on HttpFailure catch (f) {
      errorCode = f.code;
    }
    loading = false;
    notifyListeners();
  }

  /// Signs every phone of [member] out. Returns the number of phones, or
  /// throws [ApiFailure].
  Future<int> revoke(StaffMember member) async {
    final n = (await api.revokeStaff(member.id)).data;
    await load();
    return n;
  }
}
