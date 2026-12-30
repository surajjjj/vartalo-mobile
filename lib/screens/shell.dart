import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';
import 'inbox.dart';
import 'profile.dart';
import 'staff.dart';
import 'teams.dart';

Future<void> switchOrganization(BuildContext context) async {
  final app = AppScope.read(context);
  final id = await pickOne<String>(
    context,
    title: t('कंपनी चुनें', 'Choose an organization'),
    selected: app.api.tenantId,
    options: [for (final o in app.me!.organizations) (o.id, o.name)],
  );
  if (id != null && (id != app.tenant?.id)) await app.open(organizationId: id);
}

/// The frame of the app: one tab for each part the person may see.
class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tabs = [
      if (app.hasInbox) ('inbox', Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, t('चैट', 'Chats'), const InboxScreen()),
      ('home', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, t('होम', 'Home'), const HomeScreen()),
      if (app.can('members.view')) ('staff', Icons.people_outline_rounded, Icons.people_rounded, t('स्टाफ', 'Staff'), const StaffScreen()),
      if (app.can('teams.view')) ('teams', Icons.hub_outlined, Icons.hub_rounded, t('टीमें', 'Teams'), const TeamsScreen()),
      ('profile', Icons.account_circle_outlined, Icons.account_circle_rounded, t('मेरा', 'Me'), const ProfileScreen()),
    ];
    final found = tabs.indexWhere((x) => x.$1 == app.tab);
    final index = found < 0 ? 0 : found;
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : app.openTab(null),
      child: Scaffold(
        body: Column(children: [
          Expanded(child: _LazyTabs(index: index, children: [for (final x in tabs) x.$5])),
          if (app.planEnded) const PlanEndedBar(),
        ]),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Tones.of(context).line))),
          child: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (i) => app.openTab(tabs[i].$1),
            destinations: [
              for (final x in tabs) NavigationDestination(icon: Icon(x.$2), selectedIcon: Icon(x.$3), label: x.$4),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps opened tabs alive, and does not load a tab before its first visit.
class _LazyTabs extends StatefulWidget {
  const _LazyTabs({required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<_LazyTabs> createState() => _LazyTabsState();
}

class _LazyTabsState extends State<_LazyTabs> {
  final _seen = <int>{};

  @override
  Widget build(BuildContext context) {
    _seen.add(widget.index);
    return IndexedStack(index: widget.index, children: [
      for (final (i, child) in widget.children.indexed) _seen.contains(i) ? child : const SizedBox.shrink(),
    ]);
  }
}
