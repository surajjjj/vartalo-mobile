import 'package:intl/intl.dart';

import 'api.dart';

/// The app's language. Set by [AppState]; the whole app rebuilds when it changes.
String lang = 'hi';

/// Each text sits next to its translation, so a missing one cannot compile.
String t(String hi, String en) => lang == 'hi' ? hi : en;

const _errors = <String, (String, String)>{
  'network': ('सर्वर से संपर्क नहीं हो पाया। इंटरनेट जाँचकर फिर कोशिश करें।', 'Could not reach the server. Check your connection and try again.'),
  'server': ('सर्वर में दिक्कत आई। थोड़ी देर बाद फिर कोशिश करें।', 'Something went wrong on the server. Try again in a while.'),
  'session_ended': ('आपका लॉगिन खत्म हो गया। फिर से लॉग इन करें।', 'Your login has ended. Log in again.'),
  'invalid_credentials': ('ईमेल या पासवर्ड गलत है।', 'The email or password is incorrect.'),
  'invalid_mfa_code': ('यह कोड सही नहीं है। अगला कोड डालकर देखें।', 'That code is not valid. Try the next one.'),
  'too_many_attempts': ('बहुत बार कोशिश हुई। थोड़ी देर रुककर फिर करें।', 'Too many attempts. Wait a little and try again.'),
  'account_disabled': ('यह अकाउंट बंद कर दिया गया है। सपोर्ट से संपर्क करें।', 'This account has been disabled. Contact support.'),
  'wrong_password': ('मौजूदा पासवर्ड गलत है।', 'Your current password is incorrect.'),
  'forbidden': ('आपको यह करने की अनुमति नहीं है।', 'You do not have permission to do this.'),
  'not_a_member': ('इस कंपनी में आपकी पहुँच नहीं है।', 'You do not have access to this organization.'),
  'tenant_suspended': ('यह कंपनी अभी बंद की गई है। सपोर्ट से संपर्क करें।', 'This organization is suspended. Contact support.'),
  'ip_not_allowed': ('इस नेटवर्क से यह कंपनी नहीं खुल सकती। ऑफ़िस के नेटवर्क से कोशिश करें।', 'Your network is not allowed to open this organization.'),
  'exceeds_own_access': ('आप अपने से ज़्यादा अधिकार वाले को नहीं बदल सकते, न ऐसा अधिकार दे सकते हैं।', 'You cannot change or grant more access than you have.'),
  'owner_only': ('यह काम सिर्फ़ मालिक कर सकता है।', 'Only an owner can do this.'),
  'last_owner': ('कंपनी में कम से कम एक चालू मालिक होना ज़रूरी है।', 'An organization needs at least one active owner.'),
  'already_member': ('यह व्यक्ति पहले से स्टाफ में है।', 'This person is already a member.'),
  'already_exists': ('यह पहले से मौजूद है।', 'That already exists.'),
  'not_yourself': ('आप अपनी पहुँच खुद बंद नहीं कर सकते।', 'You cannot suspend yourself.'),
  'plan_limit_reached': ('आपके प्लान की सीमा पूरी हो गई है। और जोड़ने के लिए बड़ा प्लान लें।', 'You have reached the limit of your plan. Upgrade to add more.'),
  'feature_unavailable': ('यह सुविधा आपके प्लान में नहीं है।', 'Your plan does not include this feature.'),
  'demo_account': ('यह सबका साझा डेमो अकाउंट है, इसलिए यह बदला नहीं जा सकता।', 'This is a shared demo account, so this cannot be changed.'),
  'plan_ended': ('आपका प्लान खत्म हो गया है। अभी सब कुछ देख सकते हैं, पर कुछ बदल या भेज नहीं सकते।', 'Your plan has ended. You can read everything, but not change or send anything.'),
  'window_closed': ('ग्राहक के आखिरी मैसेज को 24 घंटे हो गए। अब सिर्फ़ टेम्पलेट भेज सकते हैं।', 'More than 24 hours have passed since the customer wrote. Send a template instead.'),
  'opted_out': ('इस ग्राहक ने प्रचार के मैसेज लेने से मना किया है।', 'This customer does not want marketing messages.'),
  'channel_disconnected': ('यह WhatsApp नंबर अभी जुड़ा नहीं है।', 'This WhatsApp number is not connected.'),
  'phone_required': ('इस टेम्पलेट के लिए फ़ोन नंबर चाहिए, और ग्राहक ने अपना नंबर छिपाया है।', 'This template needs a phone number, and the customer has hidden theirs.'),
  'template_not_ready': ('यह टेम्पलेट अभी नहीं भेजा जा सकता।', 'This template cannot be sent yet.'),
  'not_retryable': ('यह मैसेज दोबारा नहीं भेजा जा सकता।', 'This message cannot be sent again.'),
  'taken': ('इस ग्राहक की चैट पहले से किसी साथी के पास है।', 'A colleague already has a chat with this customer.'),
  'ai_failed': ('AI अभी जवाब नहीं दे पाया। थोड़ी देर बाद फिर कोशिश करें।', 'The AI could not answer. Try again in a while.'),
  'ai_not_connected': ('AI अभी जुड़ा नहीं है। वेब पैनल की AI सेटिंग में इसे जोड़ें।', 'No AI is connected yet. Connect one in the AI settings of the web panel.'),
  'ai_limit_reached': ('इस महीने के AI जवाब पूरे हो गए।', 'The AI answers of this month are used up.'),
  'agent_not_ready': ('यह AI एजेंट अभी तैयार नहीं है।', 'This AI agent is not ready yet.'),
  'decided': ('किसी साथी ने पहले ही फ़ैसला कर दिया।', 'A colleague has already decided.'),
  'duplicate_contact': ('इस नंबर या ईमेल वाला ग्राहक पहले से है।', 'There is already a customer with this phone number or email.'),
  'not_yours': ('आप सिर्फ़ अपने लिखे नोट बदल सकते हैं।', 'You can only change notes that you wrote.'),
  'not_open': ('यह टिकट हल हो चुका है। पहले इसे फिर खोलें।', 'This ticket is solved. Open it again first.'),
  'no_way': ('ग्राहक तक पहुँचने का यह तरीका अभी बंद है।', 'This way to the customer is closed now.'),
  'in_use': ('पहले इस विभाग की टीमें हटाएँ या दूसरे विभाग में डालें।', 'Move or delete the teams in this department first.'),
};

String errorText(ApiException e) {
  final known = _errors[e.code];
  if (known != null) return t(known.$1, known.$2);
  if (e.status == 429) return t(_errors['too_many_attempts']!.$1, _errors['too_many_attempts']!.$2);
  return e.message;
}

/// Validation messages arrive in English, so in Hindi the app says what the field needs.
String fieldText(String field, String message) {
  if (lang != 'hi') return message;
  if (message.contains('required')) return 'यह भरना ज़रूरी है।';
  if (message.contains('data leak')) return 'यह पासवर्ड लीक हो चुका है। दूसरा चुनें।';
  if (message.contains('must be different')) return 'नया पासवर्ड पुराने से अलग रखें।';
  return switch (field) {
    'email' => 'सही ईमेल पता लिखें।',
    'password' => 'कम से कम 10 अक्षर रखें, जिनमें अंग्रेज़ी अक्षर और अंक दोनों हों।',
    'phone' => 'सही फ़ोन नंबर लिखें, जैसे +91 98765 43210।',
    'website' => 'पूरा पता लिखें, जैसे https://example.com।',
    'gstin' => '15 अक्षर का सही GSTIN लिखें।',
    'code' => '6 अंकों का कोड लिखें।',
    _ => message,
  };
}

const _roles = <String, String>{
  'owner': 'मालिक',
  'admin': 'एडमिन',
  'manager': 'मैनेजर',
  'team_leader': 'टीम लीडर',
  'sales_agent': 'सेल्स एजेंट',
  'support_agent': 'सपोर्ट एजेंट',
  'marketing_manager': 'मार्केटिंग मैनेजर',
  'analyst': 'एनालिस्ट',
  'developer': 'डेवलपर',
  'read_only': 'सिर्फ़ देखने वाला',
};

String roleName(String key, String name) => lang == 'hi' ? _roles[key] ?? name : name;

/// Invitations carry only the English name of a built-in role.
String invitedRole(String name) => switch (name) {
      'Organization Owner' => roleName('owner', name),
      'Organization Admin' => roleName('admin', name),
      'Read-only User' => roleName('read_only', name),
      _ => roleName(name.toLowerCase().replaceAll(' ', '_'), name),
    };

String date(DateTime d) => DateFormat('d MMM y', lang).format(d.toLocal());

String when(DateTime d) {
  final gap = DateTime.now().difference(d);
  if (gap.inMinutes < 2) return t('अभी', 'Just now');
  if (gap.inMinutes < 60) return t('${gap.inMinutes} मिनट पहले', '${gap.inMinutes} min ago');
  if (gap.inHours < 24) return t('${gap.inHours} घंटे पहले', '${gap.inHours} h ago');
  if (gap.inDays < 7) return t('${gap.inDays} दिन पहले', '${gap.inDays} d ago');
  return date(d);
}

/// A day and time that may lie ahead: "Today, 5:30 PM".
String moment(DateTime at) {
  final d = at.toLocal(), now = DateTime.now();
  final days = DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  final day = switch (days) { 0 => t('आज', 'Today'), 1 => t('आने वाला कल', 'Tomorrow'), -1 => t('बीता कल', 'Yesterday'), _ => DateFormat(d.year == now.year ? 'd MMM' : 'd MMM y', lang).format(d) };
  return '$day, ${DateFormat('h:mm a', 'en').format(d)}';
}

String money(int minor, String currency) =>
    NumberFormat.simpleCurrency(locale: 'en_IN', name: currency, decimalDigits: minor % 100 == 0 ? 0 : 2).format(minor / 100);
