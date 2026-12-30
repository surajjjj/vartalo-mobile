import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../crm_models.dart';
import '../models.dart';
import '../state.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'crm.dart';
import 'customer.dart';
import 'tasks.dart';

Tone stageTone(String kind) => switch (kind) { 'won' => Tone.good, 'lost' => Tone.bad, _ => Tone.plain };

/// The sales board, one stage at a time: a phone is too narrow for columns.
class DealBoard extends StatefulWidget {
  const DealBoard({super.key, this.search = '', this.owner = ''});
  final String search, owner;

  @override
  State<DealBoard> createState() => DealBoardState();
}

typedef _Board = ({List<Pipeline> pipelines, String pipelineId, String currency, List<BoardStage> stages});

class DealBoardState extends State<DealBoard> {
  final _page = GlobalKey<LoaderState<_Board>>();
  String? _pipeline, _stage;

  void reload() => _page.currentState?.reload();

  @override
  void didUpdateWidget(DealBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.search != widget.search || oldWidget.owner != widget.owner) reload();
  }

  Future<_Board> _load(Api api) async {
    final r = await Future.wait([
      api.get('/tenant/crm/options'),
      api.get('/tenant/crm/board', {'pipeline_id': ?_pipeline, if (widget.search.isNotEmpty) 'search': widget.search, if (widget.owner.isNotEmpty) 'owner_id': widget.owner}),
    ]);
    final b = r[1]['data'] as Json;
    return (pipelines: CrmOptions(r[0]['data']).pipelines, pipelineId: b['pipeline_id'] as String, currency: b['currency'] as String, stages: listOf(b['stages'], BoardStage.new));
  }

  Future<void> _choose(_Board b) async {
    final id = await pickOne<String>(context, title: t('पाइपलाइन चुनें', 'Choose a pipeline'), selected: b.pipelineId, options: [for (final p in b.pipelines) (p.id, p.name)]);
    if (id == null || id == b.pipelineId) return;
    _pipeline = id;
    _stage = null;
    reload();
  }

  @override
  Widget build(BuildContext context) => Loader<_Board>(
        key: _page,
        load: _load,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
        builder: (context, b, _) {
          final text = Theme.of(context).textTheme;
          final now = b.stages.where((s) => s.stage.id == _stage).firstOrNull ?? b.stages.firstWhere((s) => s.count > 0, orElse: () => b.stages.first);
          final open = b.stages.where((s) => s.stage.kind == 'open').fold(0, (n, s) => n + s.valueMinor);
          return [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('चल रहे सौदे', 'Open deals'), style: text.bodySmall),
                  Text(money(open, b.currency), style: text.headlineSmall),
                ]),
              ),
              if (b.pipelines.length > 1)
                TextButton.icon(onPressed: () => _choose(b), icon: const Icon(Icons.unfold_more_rounded), label: Text(b.pipelines.firstWhere((p) => p.id == b.pipelineId).name)),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in b.stages)
                ChoiceChip(
                  label: Text('${s.stage.name} ${s.count}'), selected: s == now, showCheckmark: false,
                  labelStyle: text.labelMedium!.copyWith(color: s == now ? Tones.of(context).onPrimary : null),
                  selectedColor: Tones.of(context).primary, backgroundColor: Tones.of(context).surface, side: BorderSide(color: Tones.of(context).line),
                  onSelected: (_) => setState(() => _stage = s.stage.id)),
            ]),
            SectionTitle('${now.stage.name} · ${money(now.valueMinor, b.currency)}'),
            if (now.deals.isEmpty)
              Blank(icon: Icons.handshake_outlined, title: t('इस चरण में कोई सौदा नहीं', 'No deals in this stage'))
            else
              Panel(children: [
                for (final d in now.deals) DealRow(d, stage: false, onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => DealScreen(d.id))).then((_) => reload())),
              ]),
            if (now.count > now.deals.length)
              Padding(padding: const EdgeInsets.only(top: 10), child: Text(t('पहले ${now.deals.length} दिख रहे हैं। बाकी के लिए खोजें।', 'Showing the first ${now.deals.length}. Search for the rest.'), style: text.bodySmall)),
          ];
        },
      );
}

class DealRow extends StatelessWidget {
  const DealRow(this.d, {super.key, required this.onTap, this.stage = true, this.person = true});
  final Deal d;
  final VoidCallback onTap;
  final bool stage, person;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, c = Tones.of(context);
    final late = d.status == 'open' && d.closeOn != null && d.closeOn!.isBefore(DateUtils.dateOnly(DateTime.now()));
    final sub = [if (person) ?d.contact?.name ?? d.company?.name, ?d.owner?.name].join(', ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.titleSmall),
              if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall),
              if (stage) Padding(padding: const EdgeInsets.only(top: 6), child: Pill(d.stage.name, tone: stageTone(d.stage.kind))),
            ]),
          ),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(d.value, style: text.titleSmall),
            if (d.closeOn != null) Text(date(d.closeOn!), style: text.bodySmall!.copyWith(color: late ? c.bad : null)),
          ]),
        ]),
      ),
    );
  }
}

typedef _DealPage = ({Deal d, CrmOptions o, List<Task> tasks, List<Activity> history});

class DealScreen extends StatefulWidget {
  const DealScreen(this.id, {super.key});
  final String id;

  @override
  State<DealScreen> createState() => _DealScreenState();
}

class _DealScreenState extends State<DealScreen> with Submit {
  final _page = GlobalKey<LoaderState<_DealPage>>();

  void _reload() => _page.currentState?.reload();

  Future<void> _move(Deal d, Pipeline p) async {
    final id = await pickOne<String>(context, title: t('किस चरण में डालें', 'Move to'), selected: d.stage.id, options: [for (final s in p.stages) (s.id, s.name)]);
    if (id == null || id == d.stage.id || !mounted) return;
    final stage = p.stages.firstWhere((s) => s.id == id);
    String? reason;
    if (stage.kind == 'lost') {
      reason = await showSheet<String>(context, title: t('सौदा क्यों नहीं हुआ?', 'Why was it lost?'), child: TextFormLost());
      if (reason == null || !mounted) return;
    }
    final ok = await act(
      (api) => api.post('/tenant/crm/deals/${d.id}/move', {'stage_id': id, if (reason != null && reason.isNotEmpty) 'lost_reason': reason}),
      done: stage.kind == 'won' ? t('बधाई हो, सौदा जीता!', 'Well done, deal won!') : t('सेव हो गया', 'Saved'));
    if (ok) _reload();
  }

  Future<void> _delete(Deal d) async {
    if (!await confirm(context, title: t('सौदा हटाएँ?', 'Delete this deal?'), text: d.title, action: t('हटाएँ', 'Delete')) || !mounted) return;
    if (await act((api) => api.delete('/tenant/crm/deals/${d.id}')) && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), text = Theme.of(context).textTheme;
    final edit = app.can('crm.edit') && !busy;
    return Scaffold(
      appBar: AppBar(title: Text(t('सौदा', 'Deal'))),
      body: Loader<_DealPage>(
        key: _page,
        load: (api) async {
          final me = {'deal_id': widget.id};
          final r = await Future.wait([api.get('/tenant/crm/deals/${widget.id}'), api.get('/tenant/crm/options'), api.get('/tenant/crm/tasks', me), api.get('/tenant/crm/activities', me)]);
          return (d: Deal(r[0]['data']), o: CrmOptions(r[1]['data']), tasks: listOf(r[2]['data'], Task.new), history: listOf(r[3]['data'], Activity.new));
        },
        builder: (context, p, _) {
          final d = p.d, pipeline = p.o.pipelines.firstWhere((x) => x.id == d.pipelineId);
          final all = pipeline.stages.where((s) => s.kind == 'open').toList();
          final at = all.indexWhere((s) => s.id == d.stage.id);
          return [
            Text(d.title, style: text.headlineSmall),
            const SizedBox(height: 4),
            Text(d.value, style: text.titleLarge!.copyWith(color: Tones.of(context).primary)),
            const SizedBox(height: 14),
            if (d.status == 'open')
              ExcludeSemantics(
                child: Row(children: [
                  for (final (i, _) in all.indexed)
                    Expanded(child: Container(height: 8, margin: EdgeInsets.only(right: i == all.length - 1 ? 0 : 4), decoration: BoxDecoration(color: i <= at ? Tones.of(context).primary : Tones.of(context).sunken, borderRadius: BorderRadius.circular(4)))),
                ]),
              ),
            const SizedBox(height: 8),
            Panel(children: [
              Row2(icon: Icons.linear_scale_rounded, title: t('चरण', 'Stage'), value: d.stage.name, onTap: edit ? () => _move(d, pipeline) : null),
              if (d.lostReason != null) Row2(icon: Icons.info_outline_rounded, title: t('क्यों नहीं हुआ', 'Why it was lost'), subtitle: d.lostReason),
              if (d.contact != null) Row2(icon: Icons.person_outline_rounded, title: t('ग्राहक', 'Customer'), value: d.contact!.name, onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => CustomerScreen(d.contact!.id, name: d.contact!.name))).then((_) => _reload())),
              if (d.company != null) Row2(icon: Icons.storefront_outlined, title: t('कंपनी', 'Company'), value: d.company!.name),
              Row2(icon: Icons.badge_outlined, title: t('ज़िम्मेदार', 'Owner'), value: d.owner?.name ?? t('कोई नहीं', 'Nobody')),
              Row2(icon: Icons.event_outlined, title: t('कब तक होगा', 'Expected close'), value: d.closeOn == null ? t('तय नहीं', 'Not set') : date(d.closeOn!)),
              for (final f in p.o.dealFields) Row2(icon: Icons.label_outline_rounded, title: f.label, value: f.show(d.custom[f.key])),
            ]),
            if (edit) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit_outlined), label: Text(t('सौदा बदलें', 'Edit deal')),
                onPressed: () async {
                  if (await editDeal(context, deal: d) != null) _reload();
                }),
            ],
            SectionTitle(
              t('काम', 'Tasks'),
              action: edit
                  ? TextButton.icon(
                      icon: const Icon(Icons.add_rounded), label: Text(t('जोड़ें', 'Add')),
                      onPressed: () async {
                        if (await editTask(context, deal: Named({'id': d.id, 'name': d.title}))) _reload();
                      })
                  : null),
            if (p.tasks.isEmpty) Text(t('कोई काम बाकी नहीं।', 'Nothing to do.'), style: text.bodySmall) else Panel(children: [for (final x in p.tasks) TaskRow(x, onChanged: _reload)]),
            SectionTitle(
              t('इतिहास', 'History'),
              action: edit
                  ? TextButton.icon(
                      icon: const Icon(Icons.add_rounded), label: Text(t('नोट', 'Note')),
                      onPressed: () async {
                        if (await showSheet<bool>(context, title: t('नोट लिखें', 'Write a note'), child: ActivityForm(kind: 'note', subject: {'deal_id': d.id})) == true) _reload();
                      })
                  : null),
            HistoryPanel(p.history),
            if (app.can('crm.delete')) ...[
              const SizedBox(height: 24),
              Panel(children: [Row2(icon: Icons.delete_outline_rounded, title: t('सौदा हटाएँ', 'Delete deal'), danger: true, onTap: busy ? null : () => _delete(d))]),
            ],
          ];
        },
      ),
    );
  }
}

/// Asks why a deal was lost. The answer may stay empty.
class TextFormLost extends StatefulWidget {
  const TextFormLost({super.key});

  @override
  State<TextFormLost> createState() => _TextFormLostState();
}

class _TextFormLostState extends State<TextFormLost> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    void save() => Navigator.pop(context, _text.text.trim());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(label: t('वजह (ज़रूरी नहीं)', 'Reason (optional)'), controller: _text, maxLength: 200, autofocus: true, capitals: TextCapitalization.sentences, action: TextInputAction.done, onSubmitted: save),
      FilledButton(onPressed: save, child: Text(t('सेव करें', 'Save'))),
    ]);
  }
}

/// Adds a deal, or changes one. Null when closed without saving.
Future<Deal?> editDeal(BuildContext context, {Deal? deal, Named? contact}) async {
  final CrmOptions options;
  try {
    options = CrmOptions((await AppScope.read(context).api.get('/tenant/crm/options'))['data']);
  } on ApiException catch (e) {
    if (context.mounted) toast(context, errorText(e), bad: true);
    return null;
  }
  if (!context.mounted) return null;
  return showSheet<Deal>(context, title: deal == null ? t('नया सौदा', 'New deal') : t('सौदा बदलें', 'Edit deal'), child: _DealForm(options: options, deal: deal, contact: contact));
}

class _DealForm extends StatefulWidget {
  const _DealForm({required this.options, this.deal, this.contact});
  final CrmOptions options;
  final Deal? deal;
  final Named? contact;

  @override
  State<_DealForm> createState() => _DealFormState();
}

class _DealFormState extends State<_DealForm> with Submit {
  late final _title = TextEditingController(text: widget.deal?.title);
  late final _value = TextEditingController(text: widget.deal == null || widget.deal!.valueMinor == 0 ? '' : (widget.deal!.valueMinor % 100 == 0 ? '${widget.deal!.valueMinor ~/ 100}' : (widget.deal!.valueMinor / 100).toStringAsFixed(2)));
  late Named? _contact = widget.contact ?? widget.deal?.contact;
  late String? _owner = widget.deal == null ? AppScope.read(context).me!.id : widget.deal!.owner?.id;
  late DateTime? _close = widget.deal?.closeOn;
  late Pipeline _pipeline = widget.options.pipelines.first;
  String? _valueError;

  @override
  void dispose() {
    _title.dispose();
    _value.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final typed = _value.text.replaceAll(RegExp(r'[,\s₹]'), '');
    final minor = typed.isEmpty ? 0 : minorOf(typed);
    setState(() => _valueError = minor == null ? t('सिर्फ़ रकम लिखें, जैसे 25000।', 'Enter an amount, such as 25000.') : null);
    if (minor == null) return;
    final body = {
      'title': _title.text.trim(), 'value_minor': minor, 'contact_id': _contact?.id, 'owner_id': _owner, 'expected_close_on': _close == null ? null : isoDay(_close!),
      if (widget.deal == null) 'stage_id': _pipeline.stages.first.id,
    };
    Json? made;
    final ok = await submit(shown: {'title', 'value_minor'}, (api) async => made = (widget.deal == null ? await api.post('/tenant/crm/deals', body) : await api.patch('/tenant/crm/deals/${widget.deal!.id}', body))['data']);
    if (ok && mounted) Navigator.pop(context, Deal(made!));
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.options;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Field(label: t('किस चीज़ का सौदा', 'What is it about'), controller: _title, error: fieldError('title'), maxLength: 150, hint: t('जैसे: 12 ऑफ़िस कुर्सियाँ', 'Such as: 12 office chairs'), autofocus: widget.deal == null, capitals: TextCapitalization.sentences),
      Field(label: t('रकम', 'Value'), controller: _value, error: _valueError ?? fieldError('value_minor'), hint: '25000', keyboard: const TextInputType.numberWithOptions(decimal: true), action: TextInputAction.done),
      PickField(
        label: t('ग्राहक', 'Customer'), value: _contact?.name, icon: Icons.search_rounded, onClear: () => setState(() => _contact = null),
        onTap: () async {
          final c = await pickCustomer(context);
          if (c != null) setState(() => _contact = c);
        }),
      if (widget.deal == null && o.pipelines.length > 1)
        PickField(
          label: t('पाइपलाइन', 'Pipeline'), value: _pipeline.name,
          onTap: () async {
            final p = await pickOne<Pipeline>(context, title: t('पाइपलाइन', 'Pipeline'), selected: _pipeline, options: [for (final p in o.pipelines) (p, p.name)]);
            if (p != null) setState(() => _pipeline = p);
          }),
      PickField(
        label: t('ज़िम्मेदार', 'Owner'), value: o.people.where((x) => x.id == _owner).firstOrNull?.name,
        onTap: () async {
          final id = await pickNamed(context, title: t('किसकी ज़िम्मेदारी', 'Owner'), from: o.people, selected: _owner);
          if (id != null) setState(() => _owner = id.isEmpty ? null : id);
        }),
      PickField(
        label: t('कब तक होगा', 'Expected close'), value: _close == null ? null : date(_close!), icon: Icons.event_rounded, onClear: () => setState(() => _close = null),
        onTap: () async {
          final d = await pickDay(context, _close);
          if (d != null) setState(() => _close = d);
        }),
      SubmitButton(t('सेव करें', 'Save'), busy: busy, onPressed: _save, error: formError),
    ]);
  }
}

/// Paise from a typed amount, without the rounding errors of floating point. Null when it is not an amount.
int? minorOf(String typed) {
  final m = RegExp(r'^(\d{1,12})(?:\.(\d{1,2}))?$').firstMatch(typed);
  return m == null ? null : int.parse(m[1]!) * 100 + int.parse((m[2] ?? '').padRight(2, '0'));
}
