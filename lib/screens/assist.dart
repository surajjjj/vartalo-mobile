import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../inbox_models.dart';
import '../state.dart';
import '../strings.dart';
import '../widgets.dart';

/// What to put into the text box, and whether it is a note for colleagues.
typedef Words = ({String text, bool note});

/// The AI helper for the person who answers a chat. It only proposes: nothing is sent or saved here.
Future<Words?> chatAssist(BuildContext context, Conversation c, {String draft = '', Future<void> Function()? startAgent}) =>
    showSheet<Words>(context, title: t('AI से मदद', 'Ask the AI'), child: _ChatAssist(c, draft: draft, startAgent: startAgent));

/// The same for a ticket. Answers with a proposed reply, or null.
Future<String?> ticketAssist(BuildContext context, String id) => showSheet<String>(context, title: t('AI से मदद', 'Ask the AI'), child: _TicketAssist(id));

/// One question to the AI, its wait, and its error.
mixin _Asking<W extends StatefulWidget> on State<W> {
  Json? answer;
  String? task;
  ApiException? error;
  bool waiting = false;

  Future<void> ask(String path, String task, [Json more = const {}]) async {
    setState(() {
      this.task = task;
      answer = null;
      error = null;
      waiting = true;
    });
    try {
      final r = (await AppScope.read(context).api.ask(path, {'task': task, ...more}))['data'] as Json;
      if (mounted) setState(() => answer = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  Widget get wait => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Column(children: [
          CircularProgressIndicator(semanticsLabel: t('AI सोच रहा है', 'The AI is thinking')),
          const SizedBox(height: 14),
          Text(t('AI सोच रहा है…', 'The AI is thinking…'), style: Theme.of(context).textTheme.bodySmall),
        ]),
      );

  Widget get warning => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(t('AI गलती कर सकता है। भेजने से पहले पढ़ लें।', 'The AI can be wrong. Read it before you send it.'), style: Theme.of(context).textTheme.bodySmall),
      );

  Widget back() => TextButton.icon(
        onPressed: () => setState(() {
          answer = null;
          error = null;
        }),
        icon: const Icon(Icons.arrow_back_rounded), label: Text(t('दूसरा चुनें', 'Something else')));
}

class _ChatAssist extends StatefulWidget {
  const _ChatAssist(this.c, {required this.draft, this.startAgent});
  final Conversation c;
  final String draft;
  final Future<void> Function()? startAgent;

  @override
  State<_ChatAssist> createState() => _ChatAssistState();
}

class _ChatAssistState extends State<_ChatAssist> with _Asking {
  void _ask(String task, [Json more = const {}]) => ask('/tenant/ai/chats/${widget.c.id}/assist', task, more);
  void _use(String text, {bool note = false}) => Navigator.pop(context, (text: text, note: note));

  static const _tones = ['friendly', 'professional', 'apologetic', 'confident'];
  static String _tone(String s) => switch (s) { 'friendly' => t('दोस्ताना', 'Friendly'), 'professional' => t('प्रोफ़ेशनल', 'Professional'), 'apologetic' => t('माफ़ी वाला', 'Apologetic'), _ => t('भरोसे वाला', 'Confident') };

  Future<void> _pickTone() async {
    final s = await pickOne<String>(context, title: t('किस अंदाज़ में', 'Which tone'), options: [for (final s in _tones) (s, _tone(s))]);
    if (s != null && mounted) _ask('tone', {'text': widget.draft, 'tone': s});
  }

  Future<void> _pickLanguage() async {
    final s = await pickOne<String>(context, title: t('किस भाषा में', 'Which language'), options: const [
      ('Hindi', 'हिन्दी'), ('English', 'English'), ('Marathi', 'मराठी'), ('Gujarati', 'ગુજરાતી'), ('Punjabi', 'ਪੰਜਾਬੀ'), ('Bengali', 'বাংলা'), ('Tamil', 'தமிழ்'), ('Telugu', 'తెలుగు'), ('Kannada', 'ಕನ್ನಡ'), ('Malayalam', 'മലയാളം'), ('Urdu', 'اردو'), ('Arabic', 'العربية'),
    ]);
    if (s != null && mounted) _ask('translate', {'text': widget.draft, 'language': s});
  }

  @override
  Widget build(BuildContext context) {
    if (waiting) return wait;
    if (error != null) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Notice(errorText(error!), tone: Tone.bad), back()]);
    if (answer != null) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [..._answer(answer!), warning, back()]);
    final text = {'text': widget.draft};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(children: [
        Row2(icon: Icons.quickreply_outlined, title: t('जवाब सुझाएँ', 'Suggest answers'), subtitle: t('चैट पढ़कर तीन जवाब', 'Three answers from the chat'), onTap: () => _ask('suggest')),
        Row2(icon: Icons.summarize_outlined, title: t('चैट का सार', 'Sum up the chat'), onTap: () => _ask('summarize')),
        Row2(icon: Icons.insights_rounded, title: t('ग्राहक क्या चाहता है', 'What the customer wants'), subtitle: t('मूड, ज़रूरत और अगला कदम', 'Mood, need and next step'), onTap: () => _ask('insights')),
        Row2(icon: Icons.schedule_send_outlined, title: t('फ़ॉलो-अप मैसेज लिखें', 'Write a follow-up'), onTap: () => _ask('follow_up')),
        Row2(icon: Icons.sticky_note_2_outlined, title: t('CRM के लिए नोट', 'Note for the CRM'), onTap: () => _ask('crm_note')),
        if (widget.startAgent != null)
          Row2(
            icon: Icons.smart_toy_outlined, title: t('यह चैट AI को दें', 'Give this chat to the AI'), subtitle: t('AI खुद ग्राहक को जवाब देगा', 'The AI answers the customer itself'),
            onTap: () {
              Navigator.pop(context);
              widget.startAgent!();
            }),
      ]),
      SectionTitle(t('आपका लिखा मैसेज', 'Your text')),
      if (widget.draft.isEmpty)
        Text(t('पहले मैसेज के डिब्बे में कुछ लिखें। फिर AI उसे ठीक, छोटा या दूसरी भाषा में कर देगा।', 'Type something in the message box first. The AI can then correct, shorten or translate it.'), style: Theme.of(context).textTheme.bodySmall)
      else
        Panel(children: [
          Row2(icon: Icons.edit_note_rounded, title: t('बेहतर लिखें', 'Write it better'), onTap: () => _ask('rewrite', text)),
          Row2(icon: Icons.spellcheck_rounded, title: t('गलतियाँ ठीक करें', 'Correct mistakes'), onTap: () => _ask('grammar', text)),
          Row2(icon: Icons.short_text_rounded, title: t('छोटा करें', 'Make it shorter'), onTap: () => _ask('shorten', text)),
          Row2(icon: Icons.mood_rounded, title: t('अंदाज़ बदलें', 'Change the tone'), onTap: _pickTone),
          Row2(icon: Icons.translate_rounded, title: t('अनुवाद करें', 'Translate'), onTap: _pickLanguage),
        ]),
    ]);
  }

  List<Widget> _answer(Json a) {
    final text = Theme.of(context).textTheme;
    if (task == 'suggest') {
      return [
        Text(t('जो पसंद हो उसे दबाएँ। भेजने से पहले बदल सकते हैं।', 'Tap the one you like. You can change it before sending.'), style: text.bodySmall),
        const SizedBox(height: 10),
        for (final r in (a['replies'] as List).cast<String>()) Padding(padding: const EdgeInsets.only(bottom: 10), child: Panel(children: [InkWell(onTap: () => _use(r), child: Padding(padding: const EdgeInsets.all(14), child: Text(r, style: text.bodyLarge)))])),
      ];
    }
    if (task == 'insights') {
      final (mood, tone) = switch (a['sentiment']) { 'positive' => (t('खुश', 'Happy'), Tone.good), 'negative' => (t('नाखुश', 'Unhappy'), Tone.warn), 'angry' => (t('गुस्से में', 'Angry'), Tone.bad), _ => (t('सामान्य', 'Neutral'), Tone.plain) };
      final open = (a['open_questions'] as List).cast<String>(), details = a['details'] as List;
      return [
        if (a['escalate'] == true) Padding(padding: const EdgeInsets.only(bottom: 12), child: Notice('${a['escalate_reason']}', title: t('टीम लीडर को दिखाएँ', 'Show this to a team leader'))),
        Panel(children: [
          Row2(title: t('मूड', 'Mood'), trailing: Pill(mood, tone: tone)),
          Row2(title: t('क्या चाहता है', 'What they want'), subtitle: '${a['intent']}'),
          Row2(title: t('अगला कदम', 'Next step'), subtitle: '${a['next_action']}'),
          if (open.isNotEmpty) Row2(title: t('सवाल जिनका जवाब बाकी है', 'Questions still open'), subtitle: open.join('\n')),
          for (final d in details) Row2(title: '${d['label']}', value: '${d['value']}'),
        ]),
      ];
    }
    final words = '${a['text']}', colleague = task == 'summarize' || task == 'crm_note';
    return [
      Panel(children: [Padding(padding: const EdgeInsets.all(14), child: SelectableText(words, style: text.bodyLarge))]),
      const SizedBox(height: 12),
      if (task == 'crm_note' && AppScope.read(context).can('crm.edit')) _SaveNote(contactId: widget.c.contactId, text: words),
      FilledButton(onPressed: () => _use(words, note: colleague), child: Text(colleague ? t('अंदरूनी नोट में डालें', 'Put into a private note') : t('मैसेज में डालें', 'Put into the message'))),
    ];
  }
}

/// Puts the AI's note on the customer's history. The person sees it first and decides.
class _SaveNote extends StatefulWidget {
  const _SaveNote({required this.contactId, required this.text});
  final String contactId, text;

  @override
  State<_SaveNote> createState() => _SaveNoteState();
}

class _SaveNoteState extends State<_SaveNote> with Submit {
  bool _done = false;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (formError != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Notice(formError!, tone: Tone.bad)),
          OutlinedButton.icon(
            icon: Icon(_done ? Icons.check_rounded : Icons.contacts_outlined), label: Text(_done ? t('CRM में सेव हो गया', 'Saved to the CRM') : t('CRM में सेव करें', 'Save to the CRM')),
            onPressed: busy || _done
                ? null
                : () async {
                    if (await submit((api) => api.post('/tenant/crm/activities', {'contact_id': widget.contactId, 'kind': 'note', 'body': widget.text})) && mounted) setState(() => _done = true);
                  }),
        ]),
      );
}

class _TicketAssist extends StatefulWidget {
  const _TicketAssist(this.id);
  final String id;

  @override
  State<_TicketAssist> createState() => _TicketAssistState();
}

class _TicketAssistState extends State<_TicketAssist> with _Asking {
  void _ask(String task) => ask('/tenant/tickets/${widget.id}/assist', task);

  @override
  Widget build(BuildContext context) {
    if (waiting) return wait;
    if (error != null) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Notice(errorText(error!), tone: Tone.bad), back()]);
    final a = answer, text = Theme.of(context).textTheme;
    if (a == null) {
      return Panel(children: [
        Row2(icon: Icons.lightbulb_outline_rounded, title: t('हल सुझाएँ', 'Propose a solution'), subtitle: t('क्या करना है, और ग्राहक के लिए जवाब', 'What to do, and an answer for the customer'), onTap: () => _ask('solution')),
        Row2(icon: Icons.summarize_outlined, title: t('टिकट का सार', 'Sum up the ticket'), onTap: () => _ask('summary')),
      ]);
    }
    if (task == 'summary') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Panel(children: [Padding(padding: const EdgeInsets.all(14), child: SelectableText('${a['text']}', style: text.bodyLarge))]), warning, back()]);
    }
    final steps = (a['steps'] as List).cast<String>(), reply = '${a['reply']}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (steps.isNotEmpty) ...[
        Text(t('क्या करना है', 'What to do'), style: text.titleMedium),
        const SizedBox(height: 8),
        Panel(children: [for (final (i, s) in steps.indexed) Padding(padding: const EdgeInsets.all(14), child: Text('${i + 1}. $s', style: text.bodyMedium))]),
        const SizedBox(height: 16),
      ],
      Text(t('ग्राहक के लिए जवाब', 'Answer for the customer'), style: text.titleMedium),
      const SizedBox(height: 8),
      Panel(children: [Padding(padding: const EdgeInsets.all(14), child: SelectableText(reply, style: text.bodyLarge))]),
      const SizedBox(height: 12),
      FilledButton(onPressed: () => Navigator.pop(context, reply), child: Text(t('यह जवाब इस्तेमाल करें', 'Use this answer'))),
      warning,
      back(),
    ]);
  }
}
