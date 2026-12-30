import 'api.dart';
import 'inbox_models.dart' show Tag;
import 'models.dart';
import 'strings.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
Named? _named(Object? v) => v == null ? null : Named(v as Json);

/// PHP writes an empty map as `{}` here, but a list is accepted too.
Json _map(Object? v) => v is Json ? v : const {};

/// One page of a list. [T] is made from each entry of "data".
class PageOf<T> {
  PageOf(Json j, T Function(Json) make) : items = listOf(j['data'], make), page = j['meta']['page'], pages = j['meta']['pages'], total = j['meta']['total'];
  final List<T> items;
  final int page, pages, total;
}

/// A customer. A lead is a customer with a [leadStatus].
class Customer {
  Customer(Json j)
      : id = j['id'],
        label = j['label'],
        name = j['name'],
        phone = j['phone'],
        email = j['email'],
        jobTitle = j['job_title'],
        city = j['city'],
        source = j['source'],
        notes = j['notes'],
        leadStatus = j['lead_status'],
        score = j['lead_score'] ?? 0,
        optedOut = j['opted_out'],
        company = _named(j['company']),
        owner = _named(j['owner']),
        tags = listOf(j['tags'], Tag.new),
        custom = _map(j['custom']),
        chats = [for (final c in (j['chats'] as List? ?? const [])) (id: c['id'] as String, channel: c['channel'] as String, status: c['status'] as String, at: _date(c['last_message_at']))],
        lastActivity = _date(j['last_activity_at']);
  final String id, label;
  final String? name, phone, email, jobTitle, city, source, notes, leadStatus;
  final int score;
  final bool optedOut;
  final Named? company, owner;
  final List<Tag> tags;
  final Json custom;
  final List<({String id, String channel, String status, DateTime? at})> chats;
  final DateTime? lastActivity;
}

class Stage {
  Stage(Json j) : id = j['id'], _name = j['name'], kind = j['kind'];
  final String id, _name, kind;
  String get name => stageName(_name);
}

/// The first pipeline comes with English names. Names that people chose stay as they are.
String stageName(String name) => switch (name) {
      'New enquiry' => t('नई पूछताछ', name),
      'Contacted' => t('बात हुई', name),
      'Quotation sent' => t('कोटेशन भेजा', name),
      'Negotiation' => t('मोलभाव', name),
      'Won' => t('जीता', name),
      'Lost' => t('हाथ से गया', name),
      _ => name,
    };

class Pipeline {
  Pipeline(Json j) : id = j['id'], name = j['name'], stages = listOf(j['stages'], Stage.new);
  final String id, name;
  final List<Stage> stages;
}

class CustomField {
  CustomField(Json j) : key = j['key'], label = j['label'], type = j['type'], options = [for (final o in (j['options'] as List? ?? const [])) '$o'], required = j['required'] ?? false;
  final String key, label, type;
  final List<String> options;
  final bool required;

  String show(Object? v) => switch (v) {
        null => t('नहीं लिखा', 'Not set'),
        true => t('हाँ', 'Yes'),
        false => t('नहीं', 'No'),
        final List l => l.join(', '),
        final String s when type == 'date' => date(DateTime.parse(s)),
        _ => '$v',
      };
}

class CrmOptions {
  CrmOptions(Json j)
      : people = listOf(j['people'], Named.new),
        tags = listOf(j['tags'], Tag.new),
        pipelines = listOf(j['pipelines'], Pipeline.new),
        contactFields = listOf(j['fields']['contact'], CustomField.new),
        dealFields = listOf(j['fields']['deal'], CustomField.new);
  final List<Named> people;
  final List<Tag> tags;
  final List<Pipeline> pipelines;
  final List<CustomField> contactFields, dealFields;
}

class Deal {
  Deal(Json j)
      : id = j['id'],
        title = j['title'],
        pipelineId = j['pipeline_id'],
        stage = Stage(j['stage']),
        status = j['status'],
        valueMinor = j['value_minor'],
        currency = j['currency'],
        closeOn = _date(j['expected_close_on']),
        lostReason = j['lost_reason'],
        contact = _named(j['contact']),
        company = _named(j['company']),
        owner = _named(j['owner']),
        custom = _map(j['custom']);
  final String id, title, pipelineId, status, currency;
  final Stage stage;
  final int valueMinor;
  final DateTime? closeOn;
  final String? lostReason;
  final Named? contact, company, owner;
  final Json custom;

  String get value => money(valueMinor, currency);
}

class BoardStage {
  BoardStage(Json j) : stage = Stage(j), count = j['count'], valueMinor = j['value_minor'], deals = listOf(j['deals'], Deal.new);
  final Stage stage;
  final int count, valueMinor;
  final List<Deal> deals;
}

class Task {
  Task(Json j)
      : id = j['id'],
        title = j['title'],
        type = j['type'],
        priority = j['priority'],
        notes = j['notes'],
        location = j['location'],
        dueAt = _date(j['due_at']),
        remindAt = _date(j['remind_at']),
        done = j['completed_at'] != null,
        overdue = j['overdue'],
        assignee = _named(j['assignee']),
        contact = _named(j['contact']),
        deal = _named(j['deal']);
  final String id, title, type, priority;
  final String? notes, location;
  final DateTime? dueAt, remindAt;
  final bool done, overdue;
  final Named? assignee, contact, deal;
}

class Activity {
  Activity(Json j) : id = j['id'], kind = j['kind'], body = j['body'] ?? '', author = j['user_name'], data = _map(j['data']), deal = _named(j['deal']), at = _date(j['occurred_at'])!;
  final String id, kind, body;
  final String? author;
  final Json data;
  final Named? deal;
  final DateTime at;

  /// History arrives as English sentences. The common ones carry what is needed to say them in Hindi.
  String get text {
    if (lang != 'hi' || kind != 'event') return body;
    return switch (data['type']) {
      'lead_status' => 'लीड की हालत: ${leadName(data['from'])} से ${leadName(data['to'])}',
      'stage' => switch (data['kind']) {
          'won' => 'सौदा जीता${_deal()}',
          'lost' => 'सौदा हाथ से गया${_deal()}',
          _ => 'सौदा "${stageName('${data['from']}')}" से "${stageName('${data['to']}')}" में गया${_deal()}',
        },
      'task_done' => 'काम पूरा: ${body.replaceFirst('Done: ', '')}',
      'owner' => body == 'Owner removed' ? 'ज़िम्मेदार हटाया' : 'अब ${body.replaceFirst('Given to ', '')} की ज़िम्मेदारी',
      'created' when data['title'] != null => 'नया सौदा: ${data['title']}',
      'created' when body == 'Contact added' => 'ग्राहक जोड़ा गया',
      'ticket' => body.replaceFirst('Ticket', 'टिकट'),
      _ => body,
    };
  }

  String _deal() => deal == null ? '' : ': ${deal!.name}';
}

String leadName(Object? s) => switch (s) {
      'new' => t('नई', 'New'),
      'contacted' => t('बात हुई', 'Contacted'),
      'qualified' => t('पक्की', 'Qualified'),
      'converted' => t('ग्राहक बना', 'Customer'),
      'lost' => t('रुचि नहीं', 'Not interested'),
      _ => t('लीड नहीं', 'Not a lead'),
    };
const leadStatuses = ['new', 'contacted', 'qualified', 'converted', 'lost'];

String taskType(String s) => switch (s) {
      'call' => t('फ़ोन', 'Call'),
      'follow_up' => t('फ़ॉलो-अप', 'Follow-up'),
      'meeting' => t('मीटिंग', 'Meeting'),
      'email' => t('ईमेल', 'Email'),
      _ => t('काम', 'Task'),
    };
const taskTypes = ['task', 'call', 'follow_up', 'meeting', 'email'];

String priorityName(String p) => switch (p) { 'low' => t('कम', 'Low'), 'high' => t('ज़्यादा', 'High'), 'urgent' => t('बहुत ज़रूरी', 'Urgent'), _ => t('सामान्य', 'Normal') };

String ticketStatus(String s) => switch (s) {
      'open' => t('खुला', 'Open'),
      'pending' => t('ग्राहक के जवाब का इंतज़ार', 'Waiting for the customer'),
      'on_hold' => t('रोका हुआ', 'On hold'),
      'solved' => t('हल हुआ', 'Solved'),
      _ => t('बंद', 'Closed'),
    };
const ticketStatuses = ['open', 'pending', 'on_hold', 'solved', 'closed'];

class Ticket {
  Ticket(Json j)
      : id = j['id'],
        number = j['number'],
        subject = j['subject'],
        status = j['status'],
        priority = j['priority'],
        due = j['due'] == null ? null : (reply: j['due']['what'] == 'reply', at: _date(j['due']['at'])!, late: j['due']['late'] as bool),
        customerWrote = j['customer_wrote'],
        contact = _named(j['contact']),
        assignee = _named(j['assignee']),
        category = j['category'],
        team = j['team'],
        categoryId = j['category_id'],
        teamId = j['team_id'],
        rating = j['rating'],
        lastAt = _date(j['last_at']) ?? _date(j['created_at'])!;
  final String id, subject, status, priority;
  final int number;
  final ({bool reply, DateTime at, bool late})? due;
  final bool customerWrote;
  final Named? contact, assignee;
  final String? category, team, categoryId, teamId;
  final int? rating;
  final DateTime lastAt;

  bool get solved => status == 'solved' || status == 'closed';
}

class TicketDetail {
  TicketDetail(Json j)
      : ticket = Ticket(j),
        description = j['description'],
        phone = j['contact']?['phone'],
        contactVisible = j['contact']?['visible'] ?? false,
        conversationId = j['conversation_id'],
        files = listOf(j['files'], ChatFileRef.new),
        comments = listOf(j['comments'], TicketComment.new),
        chatClosed = j['ways']['chat'],
        emailClosed = j['ways']['email'];
  final Ticket ticket;
  final String? description, phone, conversationId;
  final bool contactVisible;
  final List<ChatFileRef> files;
  final List<TicketComment> comments;

  /// Why a way to the customer is closed, or null when it is open.
  final String? chatClosed, emailClosed;
}

class ChatFileRef {
  ChatFileRef(Json j) : name = j['name'] ?? '', url = j['url'];
  final String name;
  final String? url;
}

class TicketComment {
  TicketComment(Json j)
      : kind = j['kind'],
        body = j['body'] ?? '',
        author = j['user_name'],
        via = j['via'],
        failed = j['delivery']?['status'] == 'failed',
        files = listOf(j['files'], ChatFileRef.new),
        at = _date(j['created_at'])!;

  /// `reply`, `customer`, `note` or `event`.
  final String kind;
  final String body;
  final String? author, via;
  final bool failed;
  final List<ChatFileRef> files;
  final DateTime at;
}

class TicketOptions {
  TicketOptions(Json j) : categories = listOf(j['categories'], Named.new), teams = listOf(j['teams'], Named.new), people = listOf(j['people'], Named.new);
  final List<Named> categories, teams, people;
}

/// What the AI does in one chat.
class ChatAi {
  ChatAi(Json j)
      : active = j['state'] == 'active',
        agent = _named(j['agent']),
        approvals = [
          for (final a in j['approvals'] as List)
            if (a['status'] == 'waiting') Approval(a as Json),
        ],
        agents = listOf(j['agents'], Named.new);
  final bool active;
  final Named? agent;
  final List<Approval> approvals;
  final List<Named> agents;
}

class Approval {
  Approval(Json j)
      : id = j['id'],
        action = '${j['action']['name']}'.replaceAll('_', ' '),
        agent = j['agent'],
        arguments = {for (final e in _map(j['arguments']).entries) e.key.replaceAll('_', ' '): '${e.value}'};
  final String id, action, agent;
  final Map<String, String> arguments;
}
