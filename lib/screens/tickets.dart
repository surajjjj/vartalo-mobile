import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../crm_models.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'assist.dart';
import 'crm.dart';
import 'customer.dart';
import 'inbox.dart' show chatTime;
import 'staff.dart' show TextForm;

Tone ticketTone(String s) => switch (s) { 'open' => Tone.warn, 'solved' => Tone.good, _ => Tone.plain };

class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key});

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  final _list = GlobalKey<PagedState<Ticket>>();
  String _view = 'mine', _status = 'unsolved', _search = '';
  Json _counts = const {};

  @override
  void initState() {
    super.initState();
    _count();
  }

  Future<void> _count() async {
    try {
      final c = (await AppScope.read(context).api.get('/tenant/tickets/summary'))['data'] as Json;
      if (mounted) setState(() => _counts = c);
    } on ApiException {
      // The list below tells about the network.
    }
  }

  void _reload() {
    _list.currentState?.reload();
    _count();
  }

  void _open(Ticket x) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => TicketScreen(x.id, number: x.number))).then((_) => _reload());

  Future<void> _filter() async {
    final s = await pickOne<String>(context, title: t('कौन-से टिकट दिखाएँ', 'Which tickets to show'), selected: _status, options: [
      ('unsolved', t('जो हल नहीं हुए', 'Not solved yet')), for (final s in ticketStatuses) (s, ticketStatus(s)), ('any', t('सभी', 'All')),
    ]);
    if (s != null) setState(() => _status = s);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    String tab(String label, String key) => _status != 'unsolved' || (_counts[key] ?? 0) == 0 ? label : '$label ${_counts[key]}';
    return Scaffold(
      appBar: SearchBarTitle(
        title: Row(children: [const Mark(size: 30), const SizedBox(width: 12), Text(t('टिकट', 'Tickets'))]),
        hint: t('विषय, ग्राहक या #नंबर', 'Subject, customer or #number'),
        onSearch: (v) => setState(() => _search = v),
        actions: [IconButton(tooltip: t('छाँटें', 'Filter'), icon: Badge(isLabelVisible: _status != 'unsolved', backgroundColor: Tones.coral, smallSize: 9, child: const Icon(Icons.tune_rounded)), onPressed: _filter)],
      ),
      floatingActionButton: app.can('tickets.edit')
          ? FloatingActionButton(
              heroTag: 'ticket', tooltip: t('नया टिकट', 'New ticket'), child: const Icon(Icons.add_rounded),
              onPressed: () async {
                final x = await newTicket(context);
                if (x != null && mounted) _open(x);
              })
          : null,
      body: Column(children: [
        TabRow<String>(
          tabs: [('mine', tab(t('मेरे', 'Mine'), 'mine')), ('free', tab(t('खाली', 'Free'), 'free')), ('late', tab(t('देर हुई', 'Late'), 'late')), ('all', tab(t('सभी', 'All'), 'open'))],
          value: _view, onChanged: (v) => setState(() => _view = v)),
        Expanded(
          child: Paged<Ticket>(
            key: _list,
            path: '/tenant/tickets',
            query: {'view': _view, 'status': _status, if (_search.isNotEmpty) 'search': _search},
            make: Ticket.new,
            row: (_, x) => TicketRow(x, onTap: () => _open(x)),
            empty: _search.isNotEmpty
                ? Blank(icon: Icons.search_off_rounded, title: t('कुछ नहीं मिला', 'Nothing found'))
                : Blank(
                    icon: Icons.confirmation_number_outlined, title: t('यहाँ कोई टिकट नहीं', 'No tickets here'),
                    text: _view == 'mine' ? t('"खाली" में देखें, शायद कोई शिकायत किसी के पास नहीं है।', 'Look under Free. A request may have nobody yet.') : null),
          ),
        ),
      ]),
    );
  }
}

class TicketRow extends StatelessWidget {
  const TicketRow(this.x, {super.key, required this.onTap});
  final Ticket x;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, c = Tones.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('#${x.number}, ${x.contact?.name ?? t('बिना ग्राहक', 'No customer')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall)),
            const SizedBox(width: 8),
            Text(chatTime(x.lastAt), style: text.labelSmall!.copyWith(color: x.customerWrote ? c.primary : c.muted)),
          ]),
          Text(x.subject, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.titleSmall),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(ticketStatus(x.status), tone: ticketTone(x.status)),
            if (x.customerWrote && !x.solved) Pill(t('नया जवाब आया', 'New answer'), tone: Tone.good),
            if (x.due?.late ?? false) Pill(t('देर हो गई', 'Late'), tone: Tone.bad),
            if (x.priority == 'urgent' || x.priority == 'high') Pill(priorityName(x.priority), tone: x.priority == 'urgent' ? Tone.bad : Tone.warn),
            if (x.rating != null) Pill('★ ${x.rating}'),
          ]),
        ]),
      ),
    );
  }
}

typedef _Page = ({TicketDetail d, TicketOptions o});

class TicketScreen extends StatefulWidget {
  const TicketScreen(this.id, {super.key, this.number});
  final String id;

  /// Null when a notification opens it.
  final int? number;

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> with Submit {
  final _page = GlobalKey<LoaderState<_Page>>();
  String get _path => '/tenant/tickets/${widget.id}';

  void _reload() => _page.currentState?.reload();

  Future<void> _change(Json change) async {
    Json? left;
    if (!await act((api) async => left = await api.patch(_path, change), done: t('सेव हो गया', 'Saved')) || !mounted) return;
    // Whoever gives a ticket away may not see it any more.
    if (left!['data'] == null) return Navigator.pop(context);
    _reload();
  }

  Future<void> _pick(String title, String key, String? now, List<Named> from) async {
    final id = await pickNamed(context, title: title, from: from, selected: now);
    if (id != null && id != (now ?? '')) await _change({key: id.isEmpty ? null : id});
  }

  Future<void> _reply(TicketDetail d, {String text = ''}) async {
    if (await showSheet<bool>(context, title: t('जवाब या नोट', 'Answer or note'), child: _ReplyForm(path: _path, detail: d, text: text)) == true) _reload();
  }

  Future<void> _escalate() async {
    final why = await showSheet<String>(context, title: t('बड़े को भेजें', 'Escalate'), child: TextForm(value: '', label: t('वजह', 'Reason'), maxLength: 500, required: true, lines: 3, save: t('भेजें', 'Escalate')));
    if (why != null && await act((api) => api.post('$_path/escalate', {'reason': why}), done: t('बड़े को भेज दिया', 'Escalated'))) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final edit = app.can('tickets.edit');
    return Scaffold(
      appBar: AppBar(title: Text([t('टिकट', 'Ticket'), if (widget.number != null) '#${widget.number}'].join(' '))),
      body: Loader<_Page>(
        key: _page,
        load: (api) async {
          final r = await Future.wait([api.get(_path), api.get('/tenant/tickets/options')]);
          return (d: TicketDetail(r[0]['data']), o: TicketOptions(r[1]['data']));
        },
        builder: (context, p, _) => _content(app, p.d, p.o, edit),
      ),
    );
  }

  List<Widget> _content(AppState app, TicketDetail d, TicketOptions o, bool edit) {
    final x = d.ticket, text = Theme.of(context).textTheme, c = Tones.of(context);
    final free = edit && !busy;
    final none = t('कोई नहीं', 'None');
    return [
      Text(x.subject, style: text.headlineSmall),
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        Pill(ticketStatus(x.status), tone: ticketTone(x.status)),
        if (x.priority != 'normal') Pill(priorityName(x.priority), tone: x.priority == 'urgent' ? Tone.bad : x.priority == 'high' ? Tone.warn : Tone.plain),
        if (x.due != null) Pill(x.due!.reply ? t('जवाब देना है: ${moment(x.due!.at)}', 'Answer by ${moment(x.due!.at)}') : t('हल करना है: ${moment(x.due!.at)}', 'Solve by ${moment(x.due!.at)}'), tone: x.due!.late ? Tone.bad : Tone.plain),
      ]),
      if (d.description?.isNotEmpty ?? false) ...[const SizedBox(height: 14), Text(d.description!, style: text.bodyLarge)],
      for (final f in d.files) _FileLink(f),
      if (edit) ...[
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: FilledButton.icon(onPressed: busy ? null : () => _reply(d), icon: const Icon(Icons.reply_rounded), label: Text(t('जवाब दें', 'Answer')))),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.auto_awesome_rounded), label: Text(t('AI से मदद', 'Ask the AI')),
              onPressed: busy
                  ? null
                  : () async {
                      final words = await ticketAssist(context, widget.id);
                      if (words != null && mounted) await _reply(d, text: words);
                    }),
          ),
        ]),
      ],
      SectionTitle(t('इस टिकट के बारे में', 'About this ticket')),
      Panel(children: [
        Row2(
          icon: Icons.flag_outlined, title: t('हालत', 'Status'), value: ticketStatus(x.status),
          onTap: free
              ? () async {
                  final s = await pickOne<String>(context, title: t('टिकट की हालत', 'Ticket status'), selected: x.status, options: [for (final s in ticketStatuses) (s, ticketStatus(s))]);
                  if (s != null && s != x.status) await _change({'status': s});
                }
              : null),
        if (x.assignee == null && free) Row2(icon: Icons.pan_tool_alt_outlined, title: t('यह टिकट मैं लूँगा', 'Take this ticket'), onTap: () => _change({'assignee_id': app.me!.id})),
        Row2(icon: Icons.person_outline_rounded, title: t('किसके पास', 'Assigned to'), value: x.assignee?.name ?? t('कोई नहीं', 'Nobody'), onTap: free ? () => _pick(t('टिकट किसे दें', 'Assign to'), 'assignee_id', x.assignee?.id, o.people) : null),
        Row2(icon: Icons.hub_outlined, title: t('टीम', 'Team'), value: x.team ?? none, onTap: free && o.teams.isNotEmpty ? () => _pick(t('टीम चुनें', 'Choose a team'), 'team_id', x.teamId, o.teams) : null),
        Row2(
          icon: Icons.priority_high_rounded, title: t('कितना ज़रूरी', 'Priority'), value: priorityName(x.priority),
          onTap: free
              ? () async {
                  final v = await pickOne<String>(context, title: t('कितना ज़रूरी', 'Priority'), selected: x.priority, options: [for (final v in ['low', 'normal', 'high', 'urgent']) (v, priorityName(v))]);
                  if (v != null && v != x.priority) await _change({'priority': v});
                }
              : null),
        if (o.categories.isNotEmpty || x.category != null) Row2(icon: Icons.category_outlined, title: t('किस तरह का', 'Category'), value: x.category ?? none, onTap: free ? () => _pick(t('किस तरह का', 'Category'), 'category_id', x.categoryId, o.categories) : null),
        if (x.contact != null)
          Row2(
            icon: Icons.contacts_outlined, title: t('ग्राहक', 'Customer'), value: x.contact!.name,
            onTap: d.contactVisible && app.can('crm.view') ? () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerScreen(x.contact!.id, name: x.contact!.name))).then((_) => _reload()) : null)
        else if (free && app.can('crm.view'))
          Row2(
            icon: Icons.contacts_outlined, title: t('ग्राहक चुनें', 'Choose a customer'),
            onTap: () async {
              final who = await pickCustomer(context);
              if (who != null) await _change({'contact_id': who.id});
            }),
        if (d.conversationId != null && app.hasInbox) Row2(icon: Icons.chat_outlined, title: t('चैट खोलें', 'Open the chat'), onTap: () => openChat(context, d.conversationId!).then((_) => _reload())),
        if (free && !x.solved) Row2(icon: Icons.trending_up_rounded, title: t('बड़े को भेजें', 'Escalate'), subtitle: t('टीम लीडर को खबर जाएगी', 'The people in charge are told'), onTap: _escalate),
        if (x.rating != null) Row2(icon: Icons.star_outline_rounded, title: t('ग्राहक ने अंक दिए', 'Customer rating'), value: t('5 में से ${x.rating}', '${x.rating} of 5')),
      ]),
      SectionTitle(t('बातचीत', 'Conversation')),
      for (final m in d.comments)
        if (m.kind == 'event')
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${m.body}, ${when(m.at)}', textAlign: TextAlign.center, style: text.labelSmall!.copyWith(color: c.muted)))
        else
          _Comment(m),
      if (d.comments.isEmpty) Text(t('अभी कोई बातचीत नहीं।', 'Nothing yet.'), style: text.bodySmall),
    ];
  }
}

class _FileLink extends StatelessWidget {
  const _FileLink(this.f);
  final ChatFileRef f;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          icon: const Icon(Icons.attach_file_rounded), label: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          onPressed: f.url == null ? null : () => launchUrl(Uri.parse('${AppScope.read(context).api.server}${f.url}'), mode: LaunchMode.externalApplication).catchError((_) => false).ignore()),
      );
}

class _Comment extends StatelessWidget {
  const _Comment(this.m);
  final TicketComment m;

  @override
  Widget build(BuildContext context) {
    final c = Tones.of(context), text = Theme.of(context).textTheme;
    final mine = m.kind != 'customer', note = m.kind == 'note';
    final via = switch (m.via) { 'chat' => 'WhatsApp', 'email' => t('ईमेल', 'Email'), 'page' => t('टिकट पेज', 'Ticket page'), _ => null };
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.fromLTRB(mine ? 32 : 0, 5, mine ? 0 : 32, 5),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(color: note ? c.warnSoft : mine ? c.goodSoft : c.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text([if (note) t('नोट', 'Note'), m.author ?? t('ग्राहक', 'Customer')].join(', '), style: text.labelSmall!.copyWith(color: note ? c.warn : c.muted)),
          Text(m.body, style: text.bodyMedium),
          for (final f in m.files) _FileLink(f),
          Text([when(m.at), ?via].join(', '), style: text.labelSmall!.copyWith(color: c.muted, fontWeight: FontWeight.w400)),
          if (m.failed) Text(t('यह जवाब नहीं पहुँचा।', 'This answer was not delivered.'), style: text.labelSmall!.copyWith(color: c.bad)),
        ]),
      ),
    );
  }
}

class _ReplyForm extends StatefulWidget {
  const _ReplyForm({required this.path, required this.detail, this.text = ''});
  final String path, text;
  final TicketDetail detail;

  @override
  State<_ReplyForm> createState() => _ReplyFormState();
}

class _ReplyFormState extends State<_ReplyForm> with Submit {
  late final _body = TextEditingController(text: widget.text);

  /// `chat`, `email`, `page` or `note`. The best open way comes first.
  late String _via = widget.detail.ticket.contact == null ? 'note' : widget.detail.chatClosed == null ? 'chat' : widget.detail.emailClosed == null ? 'email' : 'page';
  bool _solve = false;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ok = await submit(shown: {'body'}, (api) => api.post('${widget.path}/comments', {'kind': _via == 'note' ? 'note' : 'reply', if (_via != 'note') 'via': _via, 'body': _body.text.trim(), if (_solve) 'status': 'solved'}));
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.detail;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final (id, icon, label, open) in [
          ('chat', Icons.chat_outlined, 'WhatsApp', d.ticket.contact != null && d.chatClosed == null),
          ('email', Icons.mail_outline_rounded, t('ईमेल', 'Email'), d.ticket.contact != null && d.emailClosed == null),
          ('page', Icons.link_rounded, t('टिकट पेज', 'Ticket page'), d.ticket.contact != null),
          ('note', Icons.lock_outline_rounded, t('अंदरूनी नोट', 'Private note'), true),
        ])
          if (open) ChoiceChip(avatar: Icon(icon, size: 18), label: Text(label), selected: _via == id, showCheckmark: false, onSelected: (_) => setState(() => _via = id)),
      ]),
      const SizedBox(height: 8),
      Text(
        switch (_via) {
          'note' => t('सिर्फ़ स्टाफ को दिखेगा।', 'Only staff will see this.'),
          'page' => t('ग्राहक इसे सिर्फ़ अपने टिकट के लिंक पर देखेगा। उसे कोई मैसेज नहीं जाएगा।', 'The customer sees this only on the ticket link. No message goes out.'),
          _ => t('यह जवाब ग्राहक को जाएगा।', 'This goes to the customer.'),
        },
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      Field(label: _via == 'note' ? t('नोट', 'Note') : t('जवाब', 'Answer'), controller: _body, error: fieldError('body'), lines: 6, maxLength: 4000, autofocus: true, capitals: TextCapitalization.sentences),
      if (!d.ticket.solved) SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t('साथ में टिकट हल करें', 'Also mark as solved')), value: _solve, onChanged: (v) => setState(() => _solve = v)),
      const SizedBox(height: 8),
      SubmitButton(_via == 'note' ? t('नोट सेव करें', 'Save note') : t('भेजें', 'Send'), busy: busy, onPressed: _save, error: formError),
    ]);
  }
}

/// Makes a ticket. Null when closed without one.
Future<Ticket?> newTicket(BuildContext context, {Named? contact, String? conversationId}) async {
  final TicketOptions options;
  try {
    options = TicketOptions((await AppScope.read(context).api.get('/tenant/tickets/options'))['data']);
  } on ApiException catch (e) {
    if (context.mounted) toast(context, errorText(e), bad: true);
    return null;
  }
  if (!context.mounted) return null;
  return showSheet<Ticket>(context, title: t('नया टिकट', 'New ticket'), child: _TicketForm(options: options, contact: contact, conversationId: conversationId));
}

class _TicketForm extends StatefulWidget {
  const _TicketForm({required this.options, this.contact, this.conversationId});
  final TicketOptions options;
  final Named? contact;
  final String? conversationId;

  @override
  State<_TicketForm> createState() => _TicketFormState();
}

class _TicketFormState extends State<_TicketForm> with Submit {
  final _subject = TextEditingController(), _text = TextEditingController();
  late Named? _contact = widget.contact;
  String _priority = 'normal';
  String? _category, _person;

  bool _tell = false;

  @override
  void dispose() {
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    Json? made;
    final ok = await submit(shown: {'subject', 'description'}, (api) async {
      made = (await api.post('/tenant/tickets', {
        'subject': _subject.text.trim(), if (_text.text.trim().isNotEmpty) 'description': _text.text.trim(),
        'category_id': ?_category, 'assignee_id': ?_person, 'tell_customer': _tell && (_contact != null || widget.conversationId != null),
        // Without a choice the category may set its own priority.
        if (_priority != 'normal') 'priority': _priority,
        if (widget.conversationId != null) 'conversation_id': widget.conversationId else 'contact_id': ?_contact?.id,
      }))['data'];
    });
    if (ok && mounted) Navigator.pop(context, Ticket(made!));
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.options, app = AppScope.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(label: t('क्या दिक्कत है', 'What is the problem'), controller: _subject, error: fieldError('subject'), maxLength: 200, autofocus: true, capitals: TextCapitalization.sentences),
      Field(label: t('पूरी बात', 'Details'), controller: _text, error: fieldError('description'), lines: 4, maxLength: 20000, capitals: TextCapitalization.sentences),
      if (widget.conversationId == null && app.can('crm.view'))
        PickField(
          label: t('ग्राहक', 'Customer'), value: _contact?.name, icon: Icons.search_rounded, onClear: () => setState(() => _contact = null),
          onTap: () async {
            final c = await pickCustomer(context);
            if (c != null) setState(() => _contact = c);
          }),
      if (o.categories.isNotEmpty)
        PickField(
          label: t('किस तरह का', 'Category'), value: o.categories.where((x) => x.id == _category).firstOrNull?.name,
          onTap: () async {
            final id = await pickNamed(context, title: t('किस तरह का', 'Category'), from: o.categories, selected: _category, none: t('कोई नहीं', 'None'));
            if (id != null) setState(() => _category = id.isEmpty ? null : id);
          }),
      PickField(
        label: t('कितना ज़रूरी', 'Priority'), value: priorityName(_priority),
        onTap: () async {
          final v = await pickOne<String>(context, title: t('कितना ज़रूरी', 'Priority'), selected: _priority, options: [for (final v in ['low', 'normal', 'high', 'urgent']) (v, priorityName(v))]);
          if (v != null) setState(() => _priority = v);
        }),
      PickField(
        label: t('किसे दें', 'Assign to'), value: o.people.where((x) => x.id == _person).firstOrNull?.name ?? t('अपने आप', 'Automatic'),
        onTap: () async {
          final id = await pickNamed(context, title: t('किसे दें', 'Assign to'), from: o.people, selected: _person, none: t('अपने आप', 'Automatic'));
          if (id != null) setState(() => _person = id.isEmpty ? null : id);
        }),
      if (_contact != null || widget.conversationId != null)
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t('ग्राहक को बताएँ', 'Tell the customer')), subtitle: Text(t('टिकट नंबर और लिंक भेजा जाएगा', 'Sends the ticket number and a link')), value: _tell, onChanged: (v) => setState(() => _tell = v)),
      const SizedBox(height: 8),
      SubmitButton(t('टिकट बनाएँ', 'Make the ticket'), busy: busy, onPressed: _save, error: formError),
    ]);
  }
}
