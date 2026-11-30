import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/routes.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/auth/phone_number.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/widgets.dart';
import 'staff_view_model.dart';

/// C4 · Staff accounts (admin only): who can sign in, add an account, and
/// sign a lost phone out.
class StaffScreen extends StatelessWidget {
  const StaffScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final vm = context.watch<StaffViewModel>();
    final mohId = context.watch<AuthController>().session?.user.mohId ?? '';

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: vm.load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            Text('${t.mohName(mohId)} · ${t.staffRoleAdmin}', style: Theme.of(context).textTheme.bodySmall),
            Text(t.staffAccounts, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            PrimaryButton(
              label: t.addStaffAccount,
              icon: Icons.add_rounded,
              onPressed: () async {
                final created = await context.push<bool>(Routes.mohAddStaff);
                if (created == true) await vm.load();
              },
            ),
            const SizedBox(height: 12),
            if (vm.loading)
              const Center(
                child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
              )
            else if (vm.offline)
              StatusBanner(kind: StatusKind.warn, message: t.staffNeedsSignal)
            else if (vm.errorCode != null)
              StatusBanner(kind: StatusKind.danger, message: vm.errorCode!)
            else
              for (final s in vm.staff) _StaffTile(member: s),
          ],
        ),
      ),
    );
  }
}

String roleText(AppLocalizations t, String role) => switch (role) {
  'phm' => t.staffRolePhm,
  'admin' => t.staffRoleAdmin,
  _ => t.staffRoleSupervisor,
};

class _StaffTile extends StatelessWidget {
  const _StaffTile({required this.member});
  final StaffMember member;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final isPhm = member.role == 'phm';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RecordTile(
        title: member.name,
        subtitle:
            '${roleText(t, member.role)} · ${member.areaId ?? t.wholeMohArea}\n${PhoneNumber.pretty(member.phone)}',
        avatarBackground: isPhm ? AppColors.phmLight : AppColors.mohLight,
        avatarForeground: isPhm ? AppColors.phmDark : AppColors.mohDark,
        trailing: StatusChip(
          kind: member.isActive ? StatusKind.good : StatusKind.danger,
          label: member.isActive ? t.staffActive : t.staffBlocked,
        ),
        onTap: () => _confirmRevoke(context, member),
      ),
    );
  }

  /// Lost phone: sign this person out everywhere (asks first).
  static Future<void> _confirmRevoke(BuildContext context, StaffMember member) async {
    final t = AppLocalizations.of(context);
    final vm = context.read<StaffViewModel>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(t.signOutPhones),
        content: Text(t.signOutPhonesConfirm(member.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(t.signOutPhones),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final n = await vm.revoke(member);
      messenger.showSnackBar(SnackBar(content: Text(t.phonesSignedOut(n))));
    } on NetworkFailure {
      messenger.showSnackBar(SnackBar(content: Text(t.staffNeedsSignal)));
    } on HttpFailure catch (f) {
      messenger.showSnackBar(SnackBar(content: Text(f.code)));
    }
  }
}
