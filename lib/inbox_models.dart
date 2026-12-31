import 'api.dart';
import 'models.dart';
import 'strings.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);

class Tag {
  Tag(Json j) : id = j['id'], name = j['name'], color = j['color'];
  final String id, name, color;
}

class Channel {
  Channel(Json j)
      : id = j['id'],
        name = j['name'],
        address = j['address'],
        connected = j['status'] == 'connected',
        type = j['type'] ?? 'whatsapp',
        label = j['can']?['label'] ?? 'WhatsApp',
        sendsText = (j['can']?['sends'] as List?)?.contains('text') ?? true,
        files = (j['can']?['accept'] as List?)?.isNotEmpty ?? true,
        reacts = j['can']?['reacts'] ?? true,
        quotes = j['can']?['quotes'] ?? true,
        first = j['can'] == null ? 'template' : j['can']['first'],
        textMax = j['can']?['text_max'] ?? 4096;
  final String id, name, type, label;
  final String? address;

  /// What the first message to somebody has to be, or null when only the customer can begin.
  final String? first;
  final bool connected, sendsText, files, reacts, quotes;
  final int textMax;

  bool get whatsapp => type == 'whatsapp';
  bool get comments => type.endsWith('_comments');
}

class Conversation {
  Conversation(Json j)
      : id = j['id'],
        status = j['status'],
        priority = j['priority'],
        unread = j['unread'],
        contactId = j['contact']['id'],
        name = j['contact']['name'],
        phone = j['contact']['phone'],
        username = j['contact']['username'],
        optedOut = j['contact']['opted_out'],
        channel = Channel(j['channel']),
        assignee = j['assignee'] == null ? null : Named(j['assignee']),
        team = j['team'] == null ? null : Named(j['team']),
        tags = listOf(j['tags'], Tag.new),
        preview = j['last_message']?['preview'],
        previewType = j['last_message']?['type'],
        outgoing = j['last_message']?['direction'] == 'out',
        lastStatus = j['last_message']?['status'],
        lastAt = _date(j['last_message']?['at']) ?? _date(j['created_at'])!,
        windowEnds = _date(j['window_expires_at']),
        _open = j['window_open'] ?? false,
        dueAt = _date(j['reply_due_at']);
  final String id, status, priority, contactId, name;
  final String? phone, username, preview, previewType, lastStatus;
  final int unread;
  final bool optedOut, outgoing;
  final Channel channel;
  final Named? assignee, team;
  final List<Tag> tags;
  final DateTime lastAt;
  final DateTime? windowEnds, dueAt;

  final bool _open;

  /// WhatsApp: from the end time, not the server's flag, so that it stays right while the chat is open.
  /// Every other channel has its own rule, or none, and the server knows it.
  bool get windowOpen => channel.whatsapp ? windowEnds?.isAfter(DateTime.now()) ?? false : _open;

  /// Whether a person can write freely now.
  bool get canWrite => channel.connected && channel.sendsText && windowOpen;
  bool get late => dueAt?.isBefore(DateTime.now()) ?? false;

  String get previewText {
    // The server words a message without text in English. The app says it in its own language.
    const plain = {'Photo', 'Video', 'Audio', 'Document', 'Sticker', 'Location', 'Contact card', 'Order', 'Template', 'Message'};
    final p = preview ?? '';
    return p.isEmpty || plain.contains(p) ? typeName(previewType ?? '') : p;
  }
}

String typeName(String type) => switch (type) {
      'image' => t('फ़ोटो', 'Photo'),
      'video' => t('वीडियो', 'Video'),
      'audio' => t('ऑडियो', 'Audio'),
      'document' => t('फ़ाइल', 'Document'),
      'sticker' => t('स्टिकर', 'Sticker'),
      'location' => t('जगह', 'Location'),
      'contacts' => t('संपर्क', 'Contact card'),
      'order' => t('ऑर्डर', 'Order'),
      'template' => t('टेम्पलेट', 'Template'),
      _ => t('मैसेज', 'Message'),
    };

class ChatFile {
  ChatFile(Json j) : id = j['id'], name = j['name'] ?? '', mime = j['mime'] ?? '', size = j['size'] ?? 0, status = j['status'], url = j['url'];
  final String id, name, mime, status;
  final int size;
  final String? url;
}

class Message {
  Message(Json j)
      : id = j['id'],
        clientId = j['client_id'],
        kind = j['kind'],
        out = j['direction'] == 'out',
        type = j['type'],
        text = j['text'],
        data = j['data'] as Json,
        status = j['status'],
        error = j['error']?['message'],
        author = j['author']?['name'],
        replyText = j['reply_to']?['text'],
        replyOut = j['reply_to']?['direction'] == 'out',
        file = j['attachment'] == null ? null : ChatFile(j['attachment']),
        reactions = [?j['reactions']['in'] as String?, ?j['reactions']['out'] as String?],
        at = _date(j['created_at'])!,
        body = null;

  /// A message on its way to the server.
  Message.sending(Json this.body, {required this.author, this.replyText, this.replyOut = false})
      : id = body['client_id'],
        clientId = body['client_id'],
        kind = body['type'] == 'note' ? 'note' : 'message',
        out = true,
        type = body['type'],
        text = body['text'],
        data = const {},
        status = 'sending',
        error = null,
        file = null,
        reactions = const [],
        at = DateTime.now();

  final String id, kind, type;
  final String? clientId, text, status, error, author, replyText;
  final bool out, replyOut;
  final Json data;
  final ChatFile? file;
  final List<String> reactions;
  final DateTime at;

  /// What to send again when the network failed. The same client id cannot send twice.
  final Json? body;

  bool get note => kind == 'note';
  bool get event => kind == 'event';
}

class SavedReply {
  SavedReply(Json j) : shortcut = j['shortcut'], text = j['text'];

  /// `{name}` in a saved reply stands for the customer's name.
  String textFor(String customer) => text.replaceAll('{name}', customer);
  final String shortcut, text;
}

class InboxOptions {
  InboxOptions(Json j)
      : people = listOf(j['people'], Named.new),
        teams = listOf(j['teams'], Named.new),
        tags = listOf(j['tags'], Tag.new),
        channels = listOf(j['channels'], Channel.new),
        replies = listOf(j['saved_replies'], SavedReply.new);
  final List<Named> people, teams;
  final List<Tag> tags;
  final List<Channel> channels;
  final List<SavedReply> replies;
}

class Template {
  Template(Json j)
      : id = j['id'],
        name = j['name'],
        language = j['language'],
        header = _text(j['components'], 'HEADER'),
        body = _text(j['components'], 'BODY'),
        footer = _text(j['components'], 'FOOTER'),
        headerVars = (j['variables']['header'] as List).cast<String>(),
        bodyVars = (j['variables']['body'] as List).cast<String>(),
        // PHP writes an empty or gapless map as a list.
        buttonVars = switch (j['variables']['buttons']) {
          final List l => {for (final (i, v) in l.indexed) '$i': '$v'},
          final Map m => {for (final e in m.entries) '${e.key}': '${e.value}'},
          _ => const {},
        },
        media = j['variables']['media'];
  final String id, name, language, header, body, footer;
  final List<String> headerVars, bodyVars;
  final Map<String, String> buttonVars;
  final String? media;

  static String _text(Object? components, String type) =>
      [for (final c in components as List) if ('${c['type']}'.toUpperCase() == type) '${c['text'] ?? ''}'].firstOrNull ?? '';

  String get title => name.replaceAll('_', ' ');
}
