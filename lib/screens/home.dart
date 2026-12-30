import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'organization.dart';
import 'security.dart';
import 'shell.dart';
import 'profile.dart';
import 'staff.dart';
import 'teams.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      body: Column(children: [
        const _Header(),
        Expanded(
          child: Loader<(Dashboard, Billing?)>(
            load: (api) async {
              final (d, b) = await (api.get('/tenant/dashboard'), app.can('billing.view') ? api.get('/tenant/billing') : Future.value(null)).wait
                  .onError<ParallelWaitError>((e, _) => throw e.errors.$1?.error ?? e.errors.$2!.error);
              return (Dashboard(d['data']), b == null ? null : Billing(b['data']));
            },
            builder: (context, data, reload) => _content(context, app, data.$1, data.$2, reload),
          ),
        ),
      ]),
    );
  }

  List<Widget> _content(BuildContext context, AppState app, Dashboard d, Billing? b, Future<void> Function() reload) {
    void open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)).then((_) => reload());
    final todo = [
      if (!app.me!.mfaEnabled)
        Row2(
          icon: Icons.shield_outlined, title: t('सुरक्षा कोड चालू करें', 'Turn on two-step verification'),
          subtitle: t('पासवर्ड चोरी होने पर भी अकाउंट सुरक्षित रहेगा', 'Keeps your account safe even if the password leaks'), onTap: () => open(const TwoStepScreen()),
        ),
      if (!d.profileComplete && app.has('organization.update'))
        Row2(
          icon: Icons.storefront_outlined, title: t('कंपनी की जानकारी भरें', 'Complete the company profile'),
          subtitle: t('पता और फ़ोन नंबर अभी नहीं भरा है', 'The address or phone number is missing'), onTap: () => open(const OrganizationScreen()),
        ),
      if (d.members == 1 && d.pendingInvitations == 0 && app.can('members.invite'))
        Row2(
          icon: Icons.person_add_alt_outlined, title: t('पहला स्टाफ जोड़ें', 'Invite your first colleague'),
          subtitle: t('ईमेल से न्योता जाएगा', 'They get an invitation by email'),
          onTap: () async {
            if (await inviteStaff(context)) reload();
          },
        ),
    ];
    return [
      for (final a in app.tenant!.announcements)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice(a.body, title: a.title, tone: a.warning ? Tone.warn : Tone.plain)),
      if (todo.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 0, 8),
          child: Semantics(header: true, child: Text(t('ये काम बाकी हैं', 'Still to do'), style: Theme.of(context).textTheme.titleMedium)),
        ),
        Panel(children: todo),
      ],
      SectionTitle(t('आपकी कंपनी', 'Your organization')),
      Panel(children: [
        Row2(
          icon: Icons.people_outline_rounded, title: t('स्टाफ', 'Staff'), value: '${d.members}',
          onTap: app.can('members.view') ? () => open(const StaffScreen()) : null,
        ),
        if (d.pendingInvitations > 0)
          Row2(
            icon: Icons.mail_outline_rounded, title: t('न्योते जिनका जवाब बाकी है', 'Invitations waiting'), value: '${d.pendingInvitations}',
            onTap: app.has('members.invite') ? () => open(const InvitationsScreen()) : null,
          ),
        Row2(icon: Icons.hub_outlined, title: t('टीमें', 'Teams'), value: '${d.teams}', onTap: app.can('teams.view') ? () => open(const TeamsScreen()) : null),
      ]),
      if (b != null) ...[
        SectionTitle(t('प्लान', 'Plan')),
        _PlanPanel(b),
      ],
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final many = app.me!.organizations.length > 1;
    final hour = DateTime.now().hour;
    final hello = hour < 12 ? t('सुप्रभात', 'Good morning') : hour < 17 ? t('नमस्ते', 'Good afternoon') : t('शुभ संध्या', 'Good evening');
    return Material(
      color: Tones.of(context).rail,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: many ? () => switchOrganization(context) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Row(children: [
              const Mark(size: 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$hello, ${app.me!.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyMedium!.copyWith(color: Tones.onRailMuted, height: 1.3)),
                  Text(app.tenant!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.headlineSmall!.copyWith(color: Tones.onRail)),
                ]),
              ),
              if (many) Icon(Icons.unfold_more_rounded, color: Tones.lime, semanticLabel: t('कंपनी बदलें', 'Switch organization')),
              IconButton(
                tooltip: t('मेरा अकाउंट', 'My account'), iconSize: 30, color: Tones.onRail, icon: const Icon(Icons.account_circle_outlined),
                onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ProfileScreen()))),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PlanPanel extends StatelessWidget {
  const _PlanPanel(this.b);
  final Billing b;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final (status, tone) = switch (AppScope.of(context).planEnded ? 'ended' : b.status) {
      'active' => (t('चालू', 'Active'), Tone.good),
      'trialing' => (t('फ़्री ट्रायल', 'Free trial'), Tone.warn),
      'past_due' => (t('पेमेंट बाकी', 'Payment due'), Tone.bad),
      _ => (t('बंद', 'Ended'), Tone.bad),
    };
    return Panel(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(b.plan, style: text.titleLarge),
              Text(
                b.endsAt == null
                    ? t('${money(b.monthlyMinor, b.currency)} महीना', '${money(b.monthlyMinor, b.currency)} a month')
                    : t('${date(b.endsAt!)} तक', 'Until ${date(b.endsAt!)}'),
                style: text.bodySmall,
              ),
            ]),
          ),
          Pill(status, tone: tone),
        ]),
      ),
      _Meter(t('स्टाफ और न्योते', 'Staff and invitations'), b.members),
      _Meter(t('वर्कस्पेस', 'Workspaces'), b.workspaces),
    ]);
  }
}

class _Meter extends StatelessWidget {
  const _Meter(this.label, this.usage);
  final String label;
  final Usage usage;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    final text = Theme.of(context).textTheme;
    final limit = usage.limit;
    final full = limit != null && usage.used >= limit;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(label, style: text.bodyMedium)),
            Text(
              limit == null ? t('${usage.used} (कोई सीमा नहीं)', '${usage.used} (no limit)') : t('$limit में से ${usage.used}', '${usage.used} of $limit'),
              style: text.titleSmall!.copyWith(color: full ? c.bad : null),
            ),
          ]),
          if (limit != null && limit > 0) ...[
            const SizedBox(height: 8),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: (usage.used / limit).clamp(0, 1), minHeight: 8, borderRadius: BorderRadius.circular(4), color: full ? c.bad : c.primary, backgroundColor: c.sunken),
            ),
          ],
        ]),
      ),
    );
  }
}
