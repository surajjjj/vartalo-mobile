import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';

class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  final _search = TextEditingController(), _scroll = ScrollController();
  Timer? _typing;
  List<Member>? _items;
  ApiException? _error;
  int _page = 0, _pages = 1, _total = 0, _run = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _more();
    });
    _reload();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() => _fetch(1);

  void _more() {
    if (!_loading && _error == null && _page < _pages) _fetch(_page + 1);
  }

  Future<void> _fetch(int page) async {
    final run = ++_run;
    _loading = true;
    try {
      final term = _search.text.trim();
      final r = MemberPage(await AppScope.read(context).api.get('/tenant/members', {'page': '$page', if (term.isNotEmpty) 'search': term}));
      if (!mounted || run != _run) return;
      setState(() {
        _items = page == 1 ? r.items : [..._items!, ...r.items];
        _page = r.page;
        _pages = r.pages;
        _total = r.total;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || run != _run) return;
      setState(() => _error = e);
      if (_items != null) toast(context, errorText(e), bad: true);
    } finally {
      if (run == _run) _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final items = _items;
    final invite = app.can('members.invite');
    return Scaffold(
      appBar: AppBar(
        title: Text(t('स्टाफ', 'Staff')),
        actions: [
          if (app.has('members.invite'))
            IconButton(
              tooltip: t('भेजे गए न्योते', 'Invitations'),
              icon: const Icon(Icons.mail_outline_rounded),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const InvitationsScreen())),
            ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: invite
          ? FloatingActionButton.extended(
              icon: const Icon(Icons.person_add_alt_1_rounded), label: Text(t('स्टाफ जोड़ें', 'Add staff')), onPressed: () => inviteStaff(context))
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: t('नाम या ईमेल से खोजें', 'Search by name or email'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: t('खोज हटाएँ', 'Clear search'),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _search.clear();
                        _reload();
                        setState(() {});
                      },
                    ),
            ),
            onChanged: (_) {
              setState(() {});
              _typing?.cancel();
              _typing = Timer(const Duration(milliseconds: 350), _reload);
            },
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: items == null
                ? ListView(children: [
                    _error == null
                        ? const Loading()
                        : ErrorBlank(_error!, onRetry: () {
                            setState(() => _error = null);
                            _reload();
                          }),
                  ])
                : items.isEmpty
                    ? ListView(children: [Blank(icon: Icons.person_search_outlined, title: t('कोई नहीं मिला', 'Nobody found'), text: t('दूसरा नाम या ईमेल डालकर देखें।', 'Try another name or email.'))])
                    : ListView.separated(
                        controller: _scroll,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: items.length + 1,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, i) => i == items.length
                            ? _page < _pages
                                ? Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Center(child: TextButton(onPressed: () => _fetch(_page + 1), child: Text(t('और दिखाएँ', 'Show more')))),
                                  )
                                : Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Text(t('कुल $_total लोग', '$_total people'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
                                  )
                            : _MemberRow(items[i], onTap: () async {
                                final changed = await Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => MemberScreen(items[i])));
                                if (changed ?? false) _reload();
                              }),
                      ),
          ),
        ),
      ]),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow(this.m, {required this.onTap});
  final Member m;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final role = m.roles.map((r) => roleName(r.key, r.name)).join(', ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          Avatar(m.name),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall),
              Text([role, if (m.jobTitle?.isNotEmpty ?? false) m.jobTitle!].join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
            ]),
          ),
          if (!m.active) Pill(t('पहुँच बंद', 'Suspended'), tone: Tone.bad),
          if (m.userId == AppScope.of(context).me!.id) Pill(t('आप', 'You')),
        ]),
      ),
    );
  }
}

/// One person: role, job title, access. Pops true when something changed.
class MemberScreen extends StatefulWidget {
  const MemberScreen(this.member, {super.key});
  final Member member;

  @override
  State<MemberScreen> createState() => _MemberScreenState();
}

class _MemberScreenState extends State<MemberScreen> with Submit {
  late Member _m = widget.member;
  bool _changed = false;

  Future<void> _update(Json change, String done) => act(done: done, (api) async {
        final r = await api.patch('/tenant/members/${_m.id}', change);
        _changed = true;
        if (mounted) setState(() => _m = Member(r['data']));
      });

  Future<void> _role() async {
    List<Role>? roles;
    if (!await act((api) async => roles = listOf((await api.get('/tenant/roles'))['data'], Role.new)) || !mounted) return;
    final current = _m.roles.firstOrNull?.id;
    final id = await pickOne<String>(context, title: t('रोल चुनें', 'Choose a role'), selected: current, options: [for (final r in roles!) (r.id, roleName(r.key, r.name))]);
    if (id != null && id != current) await _update({'role_id': id}, t('रोल बदल दिया', 'Role changed'));
  }

  Future<void> _title() async {
    final value = await showSheet<String>(context, title: t('पद', 'Job title'), child: TextForm(value: _m.jobTitle ?? '', label: t('जैसे: सेल्स हेड', 'For example: Sales head'), maxLength: 100));
    if (value != null) await _update({'job_title': value.isEmpty ? null : value}, t('सेव हो गया', 'Saved'));
  }

  Future<void> _access(bool on) async {
    if (!on &&
        !await confirm(context,
            title: t('${_m.name} की पहुँच बंद करें?', 'Suspend ${_m.name}?'),
            text: t('वे कंपनी नहीं खोल पाएँगे। आप बाद में फिर चालू कर सकते हैं।', 'They will not be able to open the organization. You can turn access on again later.'),
            action: t('बंद करें', 'Suspend'))) {
      return;
    }
    await _update({'status': on ? 'active' : 'suspended'}, on ? t('पहुँच चालू कर दी', 'Access is on') : t('पहुँच बंद कर दी', 'Access is off'));
  }

  Future<void> _remove() async {
    if (!await confirm(context,
        title: t('${_m.name} को हटाएँ?', 'Remove ${_m.name}?'),
        text: t('वे स्टाफ और टीमों से हट जाएँगे। वापस लाने के लिए नया न्योता भेजना होगा।', 'They leave the staff and their teams. To bring them back you need a new invitation.'),
        action: t('हटाएँ', 'Remove'))) {
      return;
    }
    if (await act((api) => api.delete('/tenant/members/${_m.id}')) && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final text = Theme.of(context).textTheme;
    final manage = app.can('members.manage');
    final self = _m.userId == app.me!.id;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => didPop ? null : Navigator.pop(context, _changed),
      child: Scaffold(
        appBar: AppBar(title: Text(t('स्टाफ की जानकारी', 'Staff details'))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 32), children: [
          Center(child: Avatar(_m.name, size: 84)),
          const SizedBox(height: 12),
          Text(_m.name, style: text.headlineSmall, textAlign: TextAlign.center),
          Text(_m.email, style: text.bodySmall, textAlign: TextAlign.center),
          const SizedBox(height: 22),
          Panel(children: [
            Row2(
              icon: Icons.badge_outlined, title: t('रोल', 'Role'), value: _m.roles.map((r) => roleName(r.key, r.name)).join(', '),
              onTap: manage && !busy ? _role : null,
            ),
            Row2(
              icon: Icons.work_outline_rounded, title: t('पद', 'Job title'), value: (_m.jobTitle?.isEmpty ?? true) ? t('नहीं लिखा', 'Not set') : _m.jobTitle,
              onTap: manage && !busy ? _title : null,
            ),
            if (manage && !self)
              Row2(
                icon: Icons.key_outlined, title: t('कंपनी तक पहुँच', 'Access to the organization'),
                trailing: Switch(value: _m.active, onChanged: busy ? null : _access),
              )
            else
              Row2(
                icon: Icons.key_outlined, title: t('कंपनी तक पहुँच', 'Access to the organization'),
                trailing: Pill(_m.active ? t('चालू', 'On') : t('बंद', 'Off'), tone: _m.active ? Tone.good : Tone.bad),
              ),
          ]),
          const SizedBox(height: 16),
          Panel(children: [
            Row2(icon: Icons.schedule_rounded, title: t('आखिरी लॉगिन', 'Last login'), value: _m.lastLogin == null ? t('अभी तक नहीं', 'Not yet') : when(_m.lastLogin!)),
            Row2(icon: Icons.shield_outlined, title: t('सुरक्षा कोड', 'Two-step verification'), value: _m.mfaEnabled ? t('चालू', 'On') : t('बंद', 'Off')),
          ]),
          if (app.has('members.manage') && !self) ...[
            const SizedBox(height: 16),
            Panel(children: [
              Row2(icon: Icons.person_remove_outlined, title: t('स्टाफ से हटाएँ', 'Remove from staff'), danger: true, onTap: busy ? null : _remove),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// One text field in a sheet. Pops with the new text.
class TextForm extends StatefulWidget {
  const TextForm({super.key, required this.value, required this.label, this.maxLength, this.required = false, this.lines = 1, this.keyboard, this.save});
  final String value, label;
  final int? maxLength;
  final bool required;
  final int lines;
  final TextInputType? keyboard;

  /// The words on the button, if not "Save".
  final String? save;

  @override
  State<TextForm> createState() => _TextFormState();
}

class _TextFormState extends State<TextForm> {
  late final _text = TextEditingController(text: widget.value);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final value = _text.text.trim();
    if (widget.required && value.isEmpty) {
      setState(() => _error = t('यह भरना ज़रूरी है।', 'This is required.'));
    } else {
      Navigator.pop(context, value);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(label: widget.label, controller: _text, error: _error, maxLength: widget.maxLength, autofocus: true, lines: widget.lines, keyboard: widget.keyboard, capitals: widget.lines > 1 ? TextCapitalization.sentences : TextCapitalization.words, action: TextInputAction.done, onSubmitted: _save),
        FilledButton(onPressed: _save, child: Text(widget.save ?? t('सेव करें', 'Save'))),
      ]);
}

/// Opens the invitation form. True when an invitation was sent.
Future<bool> inviteStaff(BuildContext context) async {
  final email = await showSheet<String>(context, title: t('स्टाफ जोड़ें', 'Add staff'), child: const _InviteForm());
  if (email != null && context.mounted) toast(context, t('$email को न्योता भेज दिया', 'Invitation sent to $email'));
  return email != null;
}

class _InviteForm extends StatefulWidget {
  const _InviteForm();

  @override
  State<_InviteForm> createState() => _InviteFormState();
}

class _InviteFormState extends State<_InviteForm> with Submit {
  final _email = TextEditingController();
  List<Role>? _roles;
  Role? _role;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final roles = listOf((await AppScope.read(context).api.get('/tenant/roles'))['data'], Role.new);
      if (!mounted) return;
      setState(() {
        _roles = roles;
        _role = roles.where((r) => r.key == 'support_agent').firstOrNull ?? roles.last;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _send() async {
    final email = _email.text.trim().toLowerCase();
    if (await submit((api) => api.post('/tenant/invitations', {'email': email, 'role_id': _role!.id}), shown: {'email'}) && mounted) {
      Navigator.pop(context, email);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Notice(errorText(_error!), tone: Tone.bad);
    if (_roles == null) return const Loading();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(label: t('ईमेल', 'Email'), controller: _email, error: fieldError('email'), keyboard: TextInputType.emailAddress, autofocus: true, action: TextInputAction.done),
      Choice<Role>(label: t('रोल', 'Role'), value: _role, options: [for (final r in _roles!) (r, roleName(r.key, r.name))], onChanged: (r) => setState(() => _role = r)),
      SubmitButton(t('न्योता भेजें', 'Send invitation'), busy: busy, onPressed: _send, error: formError),
    ]);
  }
}

/// A menu that looks like a [Field].
class Choice<T> extends StatelessWidget {
  const Choice({super.key, required this.label, required this.value, required this.options, required this.onChanged});
  final String label;
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          DropdownButtonFormField<T>(
            initialValue: value,
            isExpanded: true,
            menuMaxHeight: 420,
            borderRadius: BorderRadius.circular(12),
            style: Theme.of(context).textTheme.bodyLarge,
            items: [for (final (v, text) in options) DropdownMenuItem(value: v, child: Text(text, overflow: TextOverflow.ellipsis))],
            onChanged: onChanged,
          ),
        ]),
      );
}

class InvitationsScreen extends StatefulWidget {
  const InvitationsScreen({super.key});

  @override
  State<InvitationsScreen> createState() => _InvitationsScreenState();
}

class _InvitationsScreenState extends State<InvitationsScreen> with Submit {
  final _list = GlobalKey<LoaderState<List<Invitation>>>();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('भेजे गए न्योते', 'Invitations'))),
        floatingActionButton: AppScope.of(context).can('members.invite')
            ? FloatingActionButton.extended(
                icon: const Icon(Icons.person_add_alt_1_rounded),
                label: Text(t('स्टाफ जोड़ें', 'Add staff')),
                onPressed: () async {
                  if (await inviteStaff(context)) _list.currentState?.reload();
                },
              )
            : null,
        body: Loader<List<Invitation>>(
          key: _list,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          load: (api) async => listOf((await api.get('/tenant/invitations'))['data'], Invitation.new),
          builder: (context, items, reload) => [
            if (items.isEmpty)
              Blank(icon: Icons.mark_email_read_outlined, title: t('कोई न्योता बाकी नहीं', 'No invitations waiting'), text: t('जिन्हें बुलाया था, सब जुड़ चुके हैं।', 'Everyone you invited has joined.'))
            else
              Panel(children: [for (final i in items) _row(i, reload)]),
          ],
        ),
      );

  Widget _row(Invitation i, Future<void> Function() reload) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(i.email, style: Theme.of(context).textTheme.titleSmall)),
            if (i.expired) Padding(padding: const EdgeInsets.only(right: 8), child: Pill(t('समय निकल गया', 'Expired'), tone: Tone.bad)),
          ]),
          Text(i.expired ? invitedRole(i.role) : t('${invitedRole(i.role)}, ${date(i.expiresAt)} तक', '${i.role}, until ${date(i.expiresAt)}'), style: Theme.of(context).textTheme.bodySmall),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Tones.of(context).bad),
              onPressed: busy
                  ? null
                  : () async {
                      final yes = await confirm(context,
                          title: t('न्योता रद्द करें?', 'Cancel this invitation?'),
                          text: t('${i.email} को भेजा लिंक काम नहीं करेगा।', 'The link sent to ${i.email} will stop working.'),
                          action: t('रद्द करें', 'Cancel invitation'));
                      if (yes && await act((api) => api.delete('/tenant/invitations/${i.id}'), done: t('न्योता रद्द किया', 'Invitation cancelled'))) reload();
                    },
              child: Text(t('रद्द करें', 'Cancel it')),
            ),
            TextButton(
              onPressed: busy || !AppScope.of(context).can('members.invite')
                  ? null
                  : () async {
                      if (await act((api) => api.post('/tenant/invitations/${i.id}/resend'), done: t('नया लिंक भेज दिया', 'A new link has been sent'))) reload();
                    },
              child: Text(t('दोबारा भेजें', 'Send again')),
            ),
          ]),
        ]),
      );
}
