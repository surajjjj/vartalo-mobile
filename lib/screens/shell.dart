import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../push.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'crm.dart';
import 'customer.dart' show openChat;
import 'home.dart';
import 'inbox.dart';
import 'profile.dart';
import 'tasks.dart';
import 'tickets.dart';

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
      if (app.can('crm.view')) ...[
        ('crm', Icons.contacts_outlined, Icons.contacts_rounded, t('ग्राहक', 'Customers'), const CrmScreen()),
        ('tasks', Icons.task_alt_outlined, Icons.task_alt_rounded, t('काम', 'Tasks'), const TasksScreen()),
      ],
      if (app.can('tickets.view')) ('tickets', Icons.confirmation_number_outlined, Icons.confirmation_number_rounded, t('टिकट', 'Tickets'), const TicketsScreen()),
      ('home', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, t('होम', 'Home'), const HomeScreen()),
    ];
    // Home leads to the account as well. A bar needs two tabs, and five are the most that fit.
    if (tabs.length < 5) tabs.add(('profile', Icons.account_circle_outlined, Icons.account_circle_rounded, t('मेरा', 'Me'), const ProfileScreen()));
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

/// Opens what a tapped notification is about.
class PushOpener extends StatefulWidget {
  const PushOpener({super.key, required this.child});
  final Widget child;

  @override
  State<PushOpener> createState() => _PushOpenerState();
}

class _PushOpenerState extends State<PushOpener> {
  late final Push? _push = AppScope.read(context).push;
  StreamSubscription<(String, PushTarget)>? _arrived;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _push?.tapped.addListener(_open);
      _arrived = _push?.arrived.listen(_show);
      _open();
    });
  }

  @override
  void dispose() {
    _push?.tapped.removeListener(_open);
    _arrived?.cancel();
    super.dispose();
  }

  void _open() {
    final x = _push?.tapped.value;
    if (x == null || !mounted) return;
    final app = AppScope.read(context);
    if (x.tenant != app.tenant?.id) {
      // The new organization builds this widget again, and that one opens the target.
      if (app.me!.organizations.any((o) => o.id == x.tenant && o.active)) {
        app.open(organizationId: x.tenant);
      } else {
        _push!.tapped.value = null;
      }
      return;
    }
    _push!.tapped.value = null;
    Navigator.popUntil(context, (r) => r.isFirst);
    switch (x.about) {
      case 'chat':
        app.openTab('inbox');
        openChat(context, x.id);
      case 'ticket':
        app.openTab('tickets');
        Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TicketScreen(x.id)));
      case 'task':
        app.openTab('tasks');
    }
  }

  /// Chats show new messages by themselves while the app is open.
  void _show((String, PushTarget) note) {
    final (title, x) = note;
    if (!mounted || x.about == 'chat' && x.tenant == AppScope.read(context).tenant?.id) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      persist: false,
      content: Text(title),
      action: SnackBarAction(label: t('खोलें', 'Open'), onPressed: () => _push?.tapped.value = x),
    ));
  }

  @override
  Widget build(BuildContext context) => widget.child;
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
