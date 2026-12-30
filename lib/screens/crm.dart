import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../crm_models.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'customer.dart';
import 'deals.dart';
import 'inbox.dart' show tagTone;

Tone leadTone(String? s) => switch (s) { 'converted' => Tone.good, 'qualified' || 'new' => Tone.warn, 'lost' => Tone.bad, _ => Tone.plain };

/// Customers and leads on one side, deals on the other.
class CrmScreen extends StatefulWidget {
  const CrmScreen({super.key});

  @override
  State<CrmScreen> createState() => _CrmScreenState();
}

class _CrmScreenState extends State<CrmScreen> {
  final _list = GlobalKey<PagedState<Customer>>();
  final _board = GlobalKey<DealBoardState>();
  String _tab = 'all', _search = '', _lead = '', _owner = '';

  void _open(Customer c) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerScreen(c.id, name: c.label))).then((_) => _list.currentState?.reload());

  Future<void> _filter() async {
    if (_tab == 'leads') {
      final s = await pickOne<String>(context, title: t('कौन-सी लीड दिखाएँ', 'Which leads to show'), selected: _lead, options: [('', t('सभी लीड', 'All leads')), for (final s in leadStatuses) (s, leadName(s))]);
      if (s != null) setState(() => _lead = s);
      return;
    }
    final s = await pickOne<String>(context, title: t('किसके दिखाएँ', 'Whose to show'), selected: _owner, options: [('', t('सभी', 'Everyone')), ('me', t('मेरे', 'Mine')), ('none', t('जिनका कोई ज़िम्मेदार नहीं', 'Without an owner'))]);
    if (s != null) setState(() => _owner = s);
  }

  Future<void> _add() async {
    if (_tab == 'deals') {
      final deal = await editDeal(context);
      if (deal != null) _board.currentState?.reload();
      return;
    }
    final c = await showSheet<Customer>(context, title: _tab == 'leads' ? t('नई लीड', 'New lead') : t('नया ग्राहक', 'New customer'), child: CustomerForm(lead: _tab == 'leads'));
    if (c != null && mounted) _open(c);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final filtered = _tab == 'leads' ? _lead.isNotEmpty : _owner.isNotEmpty;
    return Scaffold(
      appBar: SearchBarTitle(
        title: Row(children: [const Mark(size: 30), const SizedBox(width: 12), Text(t('ग्राहक', 'Customers'))]),
        hint: _tab == 'deals' ? t('सौदा या ग्राहक खोजें', 'Search deal or customer') : t('नाम, नंबर या ईमेल खोजें', 'Search name, number or email'),
        onSearch: (v) => setState(() => _search = v),
        actions: [
          IconButton(tooltip: t('छाँटें', 'Filter'), icon: Badge(isLabelVisible: filtered, backgroundColor: Tones.coral, smallSize: 9, child: const Icon(Icons.tune_rounded)), onPressed: _filter),
        ],
      ),
      floatingActionButton: app.can('crm.edit')
          ? FloatingActionButton(
              heroTag: 'crm', onPressed: _add,
              tooltip: switch (_tab) { 'deals' => t('नया सौदा', 'New deal'), 'leads' => t('नई लीड', 'New lead'), _ => t('नया ग्राहक', 'New customer') },
              child: Icon(_tab == 'deals' ? Icons.add_rounded : Icons.person_add_alt_1_rounded))
          : null,
      body: Column(children: [
        TabRow<String>(
          tabs: [('all', t('सभी', 'All')), ('leads', t('लीड', 'Leads')), ('deals', t('सौदे', 'Deals'))],
          value: _tab, onChanged: (v) => setState(() => _tab = v)),
        Expanded(
          child: _tab == 'deals'
              ? DealBoard(key: _board, search: _search, owner: _owner)
              : Paged<Customer>(
                  key: _list,
                  path: '/tenant/crm/contacts',
                  query: {
                    if (_search.isNotEmpty) 'search': _search,
                    if (_tab == 'leads') 'lead_status': _lead.isEmpty ? 'any' : _lead else if (_owner.isNotEmpty) 'owner_id': _owner,
                    'sort': 'last_activity_at',
                  },
                  make: Customer.new,
                  indent: 76,
                  row: (_, c) => _CustomerRow(c, onTap: () => _open(c)),
                  empty: _search.isNotEmpty || filtered
                      ? Blank(icon: Icons.search_off_rounded, title: t('कुछ नहीं मिला', 'Nothing found'))
                      : _tab == 'leads'
                          ? Blank(icon: Icons.person_search_rounded, title: t('अभी कोई लीड नहीं', 'No leads yet'), text: t('जो खरीदने में रुचि दिखाए, उसे लीड बनाएँ।', 'Mark people who may buy as leads.'))
                          : Blank(icon: Icons.contacts_outlined, title: t('अभी कोई ग्राहक नहीं', 'No customers yet'), text: t('WhatsApp पर लिखने वाले ग्राहक यहाँ अपने आप आ जाते हैं।', 'People who write on WhatsApp appear here by themselves.')),
                ),
        ),
      ]),
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow(this.c, {required this.onTap});
  final Customer c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sub = [if (c.phone != null) '+${c.phone}' else ?c.email, ?c.company?.name, ?c.city].join(', ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Avatar(c.label),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall),
              if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
              if (c.leadStatus != null || c.tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, runSpacing: 6, children: [
                    if (c.leadStatus != null) Pill(leadName(c.leadStatus), tone: leadTone(c.leadStatus)),
                    for (final tag in c.tags.take(3)) Pill(tag.name, tone: tagTone(tag.color)),
                  ]),
                ),
            ]),
          ),
          if (c.leadStatus != null && c.score > 0)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Semantics(label: t('लीड स्कोर ${c.score}', 'Lead score ${c.score}'), excludeSemantics: true, child: Text('${c.score}', style: text.titleSmall!.copyWith(color: Tones.of(context).muted))),
            ),
        ]),
      ),
    );
  }
}

/// Everything needed to add a person: a name, a number, an email.
class CustomerForm extends StatefulWidget {
  const CustomerForm({super.key, this.lead = false});
  final bool lead;

  @override
  State<CustomerForm> createState() => _CustomerFormState();
}

class _CustomerFormState extends State<CustomerForm> with Submit {
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController(), _city = TextEditingController();
  late bool _lead = widget.lead;

  @override
  void dispose() {
    for (final x in [_name, _phone, _email, _city]) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    Json? made;
    final ok = await submit(shown: {'name', 'phone', 'email', 'city'}, (api) async {
      made = (await api.post('/tenant/crm/contacts', {
        for (final (key, field) in [('name', _name), ('phone', _phone), ('email', _email), ('city', _city)])
          if (field.text.trim().isNotEmpty) key: field.text.trim(),
        if (_lead) 'lead_status': 'new',
        'owner_id': AppScope.read(context).me!.id,
      }))['data'];
    });
    if (ok && mounted) Navigator.pop(context, Customer(made!));
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Field(label: t('नाम', 'Name'), controller: _name, error: fieldError('name'), maxLength: 100, capitals: TextCapitalization.words, autofocus: true),
        Field(label: t('फ़ोन नंबर', 'Phone number'), controller: _phone, error: fieldError('phone'), hint: '+91 98765 43210', keyboard: TextInputType.phone, maxLength: 40),
        Field(label: t('ईमेल', 'Email'), controller: _email, error: fieldError('email'), keyboard: TextInputType.emailAddress, maxLength: 255),
        Field(label: t('शहर', 'City'), controller: _city, error: fieldError('city'), capitals: TextCapitalization.words, maxLength: 100, action: TextInputAction.done),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t('यह एक लीड है', 'This is a lead')), subtitle: Text(t('अभी खरीदा नहीं, पर रुचि है', 'Interested, but has not bought yet')), value: _lead, onChanged: (v) => setState(() => _lead = v)),
        const SizedBox(height: 12),
        SubmitButton(t('सेव करें', 'Save'), busy: busy, onPressed: _save, error: formError),
      ]);
}

/// Finds a customer to link to something. Null when closed.
Future<Named?> pickCustomer(BuildContext context) => Navigator.push(context, MaterialPageRoute<Named>(fullscreenDialog: true, builder: (_) => const _CustomerPicker()));

class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker();

  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  String _search = '';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SearchBarTitle(title: Text(t('ग्राहक चुनें', 'Choose a customer')), hint: t('नाम, नंबर या ईमेल खोजें', 'Search name, number or email'), onSearch: (v) => setState(() => _search = v)),
        body: Paged<Customer>(
          path: '/tenant/crm/contacts',
          query: {if (_search.isNotEmpty) 'search': _search, 'sort': 'last_activity_at'},
          make: Customer.new,
          indent: 76,
          row: (_, c) => _CustomerRow(c, onTap: () => Navigator.pop(context, Named({'id': c.id, 'name': c.label}))),
          empty: Blank(icon: Icons.search_off_rounded, title: t('कुछ नहीं मिला', 'Nothing found')),
        ),
      );
}
