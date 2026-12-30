import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../crm_models.dart';
import '../inbox_models.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat.dart';
import 'chat_info.dart';
import 'deals.dart';
import 'inbox.dart' show statusName;
import 'staff.dart' show TextForm;
import 'tasks.dart';
import 'tickets.dart';

/// Opens a chat from its id. Tells the person when it is not theirs.
Future<void> openChat(BuildContext context, String id) async {
  final app = AppScope.read(context);
  if (!app.hasInbox) return toast(context, t('आपको चैट देखने की अनुमति नहीं है।', 'You may not open chats.'), bad: true);
  try {
    final c = Conversation((await app.api.get('/tenant/conversations/$id'))['data']);
    if (context.mounted) await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => ChatScreen(c)));
  } on ApiException catch (e) {
    if (context.mounted) toast(context, e.status == 404 ? t('यह चैट आपके पास नहीं है।', 'This chat is not yours.') : errorText(e), bad: true);
  }
}

typedef _Page = ({Customer c, CrmOptions o, List<Deal> deals, List<Task> tasks, List<Ticket> tickets, List<Activity> history});

/// One customer: who they are, what they buy, what is to do, and what happened.
class CustomerScreen extends StatefulWidget {
  const CustomerScreen(this.id, {super.key, required this.name});
  final String id, name;

  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends State<CustomerScreen> with Submit {
  final _page = GlobalKey<LoaderState<_Page>>();
  String get _path => '/tenant/crm/contacts/${widget.id}';

  Future<_Page> _load(Api api) async {
    final app = AppScope.read(context), me = {'contact_id': widget.id};
    final c = await api.get(_path);
    final r = await Future.wait([
      api.get('/tenant/crm/options'),
      api.get('/tenant/crm/deals', me),
      api.get('/tenant/crm/tasks', me),
      api.get('/tenant/crm/activities', me),
      if (app.can('tickets.view')) api.get('/tenant/tickets', {...me, 'status': 'any'}),
    ]);
    return (
      c: Customer(c['data']),
      o: CrmOptions(r[0]['data']),
      deals: listOf(r[1]['data'], Deal.new),
      tasks: listOf(r[2]['data'], Task.new),
      history: listOf(r[3]['data'], Activity.new),
      tickets: r.length > 4 ? listOf(r[4]['data'], Ticket.new) : const <Ticket>[],
    );
  }

  void _reload() => _page.currentState?.reload();

  Future<void> _change(Json change) async {
    if (await act((api) => api.patch(_path, change), done: t('सेव हो गया', 'Saved'))) _reload();
  }

  Future<void> _edit(String label, String key, String? value, int max, {int lines = 1, TextInputType? keyboard}) async {
    final v = await showSheet<String>(context, title: label, child: TextForm(value: value ?? '', label: label, maxLength: max, lines: lines, keyboard: keyboard));
    if (v != null && v != (value ?? '')) await _change({key: v.isEmpty ? null : v});
  }

  Future<void> _custom(CustomField f, Object? now) async {
    Object? v;
    switch (f.type) {
      case 'checkbox':
        v = now != true;
      case 'select':
        final s = await pickOne<String>(context, title: f.label, selected: '${now ?? ''}', options: [if (!f.required) ('', t('कोई नहीं', 'None')), for (final o in f.options) (o, o)]);
        if (s == null) return;
        v = s.isEmpty ? null : s;
      case 'date':
        final d = await pickDay(context, now == null ? null : DateTime.parse('$now'));
        if (d == null) return;
        v = isoDay(d);
      case 'multiselect':
        final s = await showSheet<List<String>>(context, title: f.label, child: _ManyForm(options: f.options, chosen: {for (final x in (now as List? ?? const [])) '$x'}));
        if (s == null) return;
        v = s;
      default:
        final s = await showSheet<String>(
          context, title: f.label,
          child: TextForm(
            value: '${now ?? ''}', label: f.label, maxLength: 500, required: f.required,
            keyboard: switch (f.type) { 'number' => const TextInputType.numberWithOptions(decimal: true, signed: true), 'url' => TextInputType.url, _ => null }));
        if (s == null) return;
        v = s.isEmpty ? null : s;
    }
    await _change({'custom': {f.key: v}});
  }

  Future<void> _write(String kind) async {
    final made = await showSheet<bool>(context, title: switch (kind) { 'call' => t('फ़ोन कॉल लिखें', 'Log a call'), 'meeting' => t('मीटिंग लिखें', 'Log a meeting'), _ => t('नोट लिखें', 'Write a note') }, child: ActivityForm(kind: kind, subject: {'contact_id': widget.id}));
    if (made == true) _reload();
  }

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: t('ग्राहक हटाएँ?', 'Delete this customer?'),
      text: t('इनकी सारी चैट, फ़ाइलें और इतिहास भी मिट जाएँगे। यह वापस नहीं आएगा।', 'All chats, files and history of this person are erased too. This cannot be undone.'),
      action: t('हाँ, मिटा दें', 'Yes, erase'),
    );
    if (!sure || !mounted) return;
    if (await act((api) => api.delete(_path)) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final edit = app.can('crm.edit') && !busy;
    return Scaffold(
      appBar: AppBar(title: Text(widget.name), actions: [
        if (app.can('crm.delete'))
          PopupMenuButton<void>(tooltip: t('और', 'More'), itemBuilder: (_) => [PopupMenuItem(onTap: _delete, child: Text(t('ग्राहक हटाएँ', 'Delete customer')))]),
      ]),
      body: Loader<_Page>(key: _page, load: _load, builder: (context, d, _) => _content(app, d, edit)),
    );
  }

  List<Widget> _content(AppState app, _Page d, bool edit) {
    final c = d.c, text = Theme.of(context).textTheme;
    final none = t('नहीं लिखा', 'Not set');
    Widget line(IconData icon, String label, String key, String? value, int max, {TextInputType? keyboard}) =>
        Row2(icon: icon, title: label, value: value ?? none, onTap: edit ? () => _edit(label, key, value, max, keyboard: keyboard) : null);
    void go(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page)).then((_) => _reload());

    return [
      Center(child: Avatar(c.label, size: 80)),
      const SizedBox(height: 10),
      Text(c.label, textAlign: TextAlign.center, style: text.headlineSmall),
      if (c.company != null || c.jobTitle != null) Text([?c.jobTitle, ?c.company?.name].join(', '), textAlign: TextAlign.center, style: text.bodySmall),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (c.chats.isNotEmpty && app.hasInbox) _Quick(Icons.chat_rounded, t('चैट', 'Chat'), () => openChat(context, c.chats.first.id).then((_) => _reload())),
        if (c.phone != null) _Quick(Icons.call_rounded, t('फ़ोन', 'Call'), () => launchUrl(Uri(scheme: 'tel', path: '+${c.phone}')).catchError((_) => false).ignore()),
        if (c.email != null) _Quick(Icons.mail_rounded, t('ईमेल', 'Email'), () => launchUrl(Uri(scheme: 'mailto', path: c.email)).catchError((_) => false).ignore()),
        if (edit) _Quick(Icons.edit_note_rounded, t('नोट', 'Note'), () => _write('note')),
      ]),
      SectionTitle(t('बिक्री', 'Sales')),
      Panel(children: [
        Row2(
          icon: Icons.flag_outlined, title: t('लीड की हालत', 'Lead status'), value: leadName(c.leadStatus),
          onTap: edit
              ? () async {
                  final s = await pickOne<String>(context, title: t('लीड की हालत', 'Lead status'), selected: c.leadStatus ?? '', options: [for (final s in leadStatuses) (s, leadName(s)), ('', leadName(null))]);
                  if (s != null && s != (c.leadStatus ?? '')) await _change({'lead_status': s.isEmpty ? null : s});
                }
              : null),
        if (c.leadStatus != null) Row2(icon: Icons.speed_rounded, title: t('लीड स्कोर', 'Lead score'), value: '${c.score}'),
        Row2(
          icon: Icons.person_outline_rounded, title: t('ज़िम्मेदार', 'Owner'), value: c.owner?.name ?? t('कोई नहीं', 'Nobody'),
          onTap: edit
              ? () async {
                  final id = await pickNamed(context, title: t('किसकी ज़िम्मेदारी', 'Who looks after them'), from: d.o.people, selected: c.owner?.id);
                  if (id != null && id != (c.owner?.id ?? '')) await _change({'owner_id': id.isEmpty ? null : id});
                }
              : null),
        if (d.o.tags.isNotEmpty || c.tags.isNotEmpty)
          Row2(
            icon: Icons.sell_outlined, title: t('टैग', 'Tags'), value: c.tags.isEmpty ? t('कोई नहीं', 'None') : c.tags.map((x) => x.name).join(', '),
            onTap: edit
                ? () async {
                    final ids = await showSheet<List<String>>(context, title: t('टैग', 'Tags'), child: TagForm(all: d.o.tags, chosen: {for (final x in c.tags) x.id}));
                    if (ids != null) await _change({'tag_ids': ids});
                  }
                : null),
      ]),
      SectionTitle(t('सौदे', 'Deals'), action: edit ? _add(() async => (await editDeal(context, contact: Named({'id': c.id, 'name': c.label}))) == null ? null : _reload()) : null),
      d.deals.isEmpty ? _None(t('अभी कोई सौदा नहीं।', 'No deals yet.')) : Panel(children: [for (final x in d.deals) DealRow(x, person: false, onTap: () => go(DealScreen(x.id)))]),
      SectionTitle(t('काम', 'Tasks'), action: edit ? _add(() async => (await editTask(context, contact: Named({'id': c.id, 'name': c.label}))) ? _reload() : null) : null),
      d.tasks.isEmpty ? _None(t('कोई काम बाकी नहीं।', 'Nothing to do.')) : Panel(children: [for (final x in d.tasks) TaskRow(x, onChanged: _reload, person: false)]),
      if (app.can('tickets.view')) ...[
        SectionTitle(t('टिकट', 'Tickets'), action: app.can('tickets.edit') ? _add(() async => (await newTicket(context, contact: Named({'id': c.id, 'name': c.label}))) == null ? null : _reload()) : null),
        d.tickets.isEmpty ? _None(t('कोई टिकट नहीं।', 'No tickets.')) : Panel(children: [for (final x in d.tickets) TicketRow(x, onTap: () => go(TicketScreen(x.id, number: x.number)))]),
      ],
      SectionTitle(t('जानकारी', 'Details')),
      Panel(children: [
        line(Icons.badge_outlined, t('नाम', 'Name'), 'name', c.name, 100),
        line(Icons.phone_outlined, t('फ़ोन नंबर', 'Phone number'), 'phone', c.phone == null ? null : '+${c.phone}', 40, keyboard: TextInputType.phone),
        line(Icons.mail_outline_rounded, t('ईमेल', 'Email'), 'email', c.email, 255, keyboard: TextInputType.emailAddress),
        line(Icons.work_outline_rounded, t('पद', 'Job title'), 'job_title', c.jobTitle, 100),
        line(Icons.location_city_rounded, t('शहर', 'City'), 'city', c.city, 100),
        line(Icons.campaign_outlined, t('कहाँ से आए', 'Source'), 'source', c.source, 100),
        for (final f in d.o.contactFields) Row2(icon: Icons.label_outline_rounded, title: f.label, value: f.show(c.custom[f.key]), onTap: edit ? () => _custom(f, c.custom[f.key]) : null),
        Row2(icon: Icons.notes_rounded, title: t('नोट', 'Notes'), subtitle: c.notes ?? none, onTap: edit ? () => _edit(t('नोट', 'Notes'), 'notes', c.notes, 5000, lines: 5) : null),
        if (c.optedOut) Row2(icon: Icons.block_rounded, title: t('प्रचार के मैसेज से मना किया है', 'Said no to marketing messages')),
      ]),
      if (c.chats.length > 1 && app.hasInbox) ...[
        SectionTitle(t('चैट', 'Chats')),
        Panel(children: [for (final x in c.chats) Row2(icon: Icons.chat_outlined, title: x.channel, subtitle: x.at == null ? null : when(x.at!), value: statusName(x.status), onTap: () => openChat(context, x.id))]),
      ],
      SectionTitle(
        t('इतिहास', 'History'),
        action: edit
            ? PopupMenuButton<String>(
                tooltip: t('इतिहास में जोड़ें', 'Add to the history'), icon: Icon(Icons.add_circle_outline_rounded, color: Tones.of(context).primary), onSelected: _write,
                itemBuilder: (_) => [for (final (k, l) in [('note', t('नोट', 'Note')), ('call', t('फ़ोन कॉल', 'Call')), ('meeting', t('मीटिंग', 'Meeting'))]) PopupMenuItem(value: k, child: Text(l))])
            : null,
      ),
      HistoryPanel(d.history),
    ];
  }

  Widget _add(VoidCallback tap) => TextButton.icon(onPressed: tap, icon: const Icon(Icons.add_rounded), label: Text(t('जोड़ें', 'Add')));
}

String isoDay(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

class _None extends StatelessWidget {
  const _None(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(text, style: Theme.of(context).textTheme.bodySmall));
}

class _Quick extends StatelessWidget {
  const _Quick(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(children: [
          Container(width: 50, height: 50, decoration: BoxDecoration(color: c.sunken, shape: BoxShape.circle), child: Icon(icon, color: c.primary)),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.labelMedium),
        ]),
      ),
    );
  }
}

class HistoryPanel extends StatelessWidget {
  const HistoryPanel(this.items, {super.key});
  final List<Activity> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return _None(t('अभी कुछ नहीं हुआ।', 'Nothing yet.'));
    String? extra(Activity a) {
      final outcome = switch (a.data['outcome']) { 'answered' => t('बात हुई', 'Answered'), 'no_answer' => t('फ़ोन नहीं उठाया', 'No answer'), 'busy' => t('बिज़ी था', 'Busy'), 'wrong_number' => t('गलत नंबर', 'Wrong number'), _ => null };
      final minutes = a.data['minutes'];
      final all = [?outcome, if (minutes != null) t('$minutes मिनट', '$minutes min')];
      return all.isEmpty ? null : all.join(', ');
    }

    return Panel(children: [
      for (final a in items)
        Row2(
          icon: switch (a.kind) { 'note' => Icons.sticky_note_2_outlined, 'call' => Icons.call_outlined, 'meeting' => Icons.groups_outlined, _ => Icons.history_rounded },
          title: a.text,
          subtitle: [?extra(a), ?a.author, when(a.at)].join(', '),
        ),
    ]);
  }
}

/// A note, a call or a meeting. Pops true once saved.
class ActivityForm extends StatefulWidget {
  const ActivityForm({super.key, required this.kind, required this.subject});
  final String kind;
  final Json subject;

  @override
  State<ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<ActivityForm> with Submit {
  final _body = TextEditingController();
  String _outcome = 'answered';

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ok = await submit(shown: {'body'}, (api) => api.post('/tenant/crm/activities', {...widget.subject, 'kind': widget.kind, 'body': _body.text.trim(), if (widget.kind == 'call') 'outcome': _outcome}));
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.kind == 'call')
          PickField(
            label: t('क्या हुआ', 'What happened'),
            value: {'answered': t('बात हुई', 'Answered'), 'no_answer': t('फ़ोन नहीं उठाया', 'No answer'), 'busy': t('बिज़ी था', 'Busy'), 'wrong_number': t('गलत नंबर', 'Wrong number')}[_outcome],
            onTap: () async {
              final s = await pickOne<String>(context, title: t('क्या हुआ', 'What happened'), selected: _outcome, options: [('answered', t('बात हुई', 'Answered')), ('no_answer', t('फ़ोन नहीं उठाया', 'No answer')), ('busy', t('बिज़ी था', 'Busy')), ('wrong_number', t('गलत नंबर', 'Wrong number'))]);
              if (s != null) setState(() => _outcome = s);
            }),
        Field(label: t('क्या बात हुई', 'What was said'), controller: _body, error: fieldError('body'), lines: 4, maxLength: 5000, autofocus: true, capitals: TextCapitalization.sentences),
        SubmitButton(t('सेव करें', 'Save'), busy: busy, onPressed: _save, error: formError),
      ]);
}

class _ManyForm extends StatefulWidget {
  const _ManyForm({required this.options, required this.chosen});
  final List<String> options;
  final Set<String> chosen;

  @override
  State<_ManyForm> createState() => _ManyFormState();
}

class _ManyFormState extends State<_ManyForm> {
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(children: [
          for (final o in widget.options) CheckboxListTile(value: widget.chosen.contains(o), title: Text(o), onChanged: (on) => setState(() => on! ? widget.chosen.add(o) : widget.chosen.remove(o))),
        ]),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => Navigator.pop(context, [...widget.chosen]), child: Text(t('सेव करें', 'Save'))),
      ]);
}
