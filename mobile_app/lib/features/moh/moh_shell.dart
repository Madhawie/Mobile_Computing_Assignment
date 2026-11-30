import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../l10n/l10n.dart';
import '../../shared/widgets/widgets.dart';

/// Frame of the MOH office screens: Overview · Mothers · Reports, and Staff
/// for admins only (the server allows /api/staff to admins only).
class MohShell extends StatelessWidget {
  const MohShell({super.key, required this.location, required this.isAdmin, required this.child});

  final String location;
  final bool isAdmin;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final tabs = [Routes.mohHome, Routes.mohMothers, Routes.mohReports, if (isAdmin) Routes.mohStaff];
    final index = tabs.lastIndexWhere((p) => location == p || (p != Routes.mohHome && location.startsWith(p)));
    return Scaffold(
      body: child,
      bottomNavigationBar: AppBottomNav(
        currentIndex: index < 0 ? 0 : index,
        onTap: (i) => context.go(tabs[i]),
        items: [
          NavItem(Icons.insights_rounded, t.tabOverview),
          NavItem(Icons.favorite_border_rounded, t.tabMothers),
          NavItem(Icons.description_outlined, t.tabReports),
          if (isAdmin) NavItem(Icons.groups_rounded, t.tabStaff),
        ],
      ),
    );
  }
}
