import 'api.dart';

DateTime? _date(Object? v) => v == null ? null : DateTime.parse(v as String);
List<T> listOf<T>(Object? v, T Function(Json) make) => [for (final j in v as List) make(j as Json)];

class OrgRef {
  OrgRef(Json j) : id = j['id'], name = j['name'], active = j['status'] == 'active';
  final String id, name;
  final bool active;
}

class Me {
  Me(Json j)
      : id = j['id'],
        name = j['name'],
        email = j['email'],
        emailVerified = j['email_verified'],
        mfaEnabled = j['mfa_enabled'],
        organizations = listOf(j['organizations'], OrgRef.new);
  final String id, name, email;
  final bool emailVerified, mfaEnabled;
  final List<OrgRef> organizations;
}

class Announcement {
  Announcement(Json j) : title = j['title'], body = j['body'], warning = j['level'] == 'warning';
  final String title, body;
  final bool warning;
}

class TenantContext {
  TenantContext(Json j)
      : id = j['id'],
        name = j['name'],
        permissions = {...(j['permissions'] as List).cast<String>()},
        plan = j['plan'],
        available = j['available'] ?? false,
        planOpen = j['plan_open'] ?? true,
        numbers = j['numbers'] ?? 0,
        realtime = j['realtime'],
        announcements = listOf(j['announcements'], Announcement.new);
  final String id, name, plan;
  final Set<String> permissions;
  final bool available;

  /// False after a trial or plan ends: the organization is then read-only.
  final bool planOpen;
  final int numbers;

  /// Null on a server from before the inbox.
  final Json? realtime;
  final List<Announcement> announcements;
}

class Dashboard {
  Dashboard(Json j)
      : members = j['members'],
        pendingInvitations = j['pending_invitations'],
        teams = j['teams'],
        workspaces = j['workspaces'],
        profileComplete = j['profile_complete'];
  final int members, pendingInvitations, teams, workspaces;
  final bool profileComplete;
}

class Usage {
  Usage(Json j) : used = j['used'], limit = j['limit'];
  final int used;
  final int? limit;
}

class Billing {
  Billing(Json j)
      : plan = j['plan']['name'],
        monthlyMinor = j['plan']['monthly_price_minor'],
        currency = j['plan']['currency'],
        status = j['status'],
        endsAt = _date(j['ends_at']),
        members = Usage(j['usage']['members']),
        workspaces = Usage(j['usage']['workspaces']);
  final String plan, currency, status;
  final int monthlyMinor;
  final DateTime? endsAt;
  final Usage members, workspaces;
}

class Role {
  Role(Json j) : id = j['id'], key = j['key'], name = j['name'];
  final String id, key, name;
}

class Member {
  Member(Json j)
      : id = j['id'],
        userId = j['user_id'],
        name = j['name'],
        email = j['email'],
        active = j['status'] == 'active',
        jobTitle = j['job_title'],
        mfaEnabled = j['mfa_enabled'],
        lastLogin = _date(j['last_login_at']),
        roles = listOf(j['roles'], Role.new);
  final String id, userId, name, email;
  final String? jobTitle;
  final bool active, mfaEnabled;
  final DateTime? lastLogin;
  final List<Role> roles;
}

class MemberPage {
  MemberPage(Json j) : items = listOf(j['data'], Member.new), page = j['meta']['page'], pages = j['meta']['pages'], total = j['meta']['total'];
  final List<Member> items;
  final int page, pages, total;
}

class Invitation {
  Invitation(Json j)
      : id = j['id'], email = j['email'], roleId = j['role_id'], role = j['role'], expiresAt = _date(j['expires_at'])!, expired = j['expired'];
  final String id, email, roleId, role;
  final DateTime expiresAt;
  final bool expired;
}

class Named {
  Named(Json j) : id = j['id'], name = j['name'], teams = j['teams_count'] ?? 0;
  final String id, name;
  final int teams;
}

class Team {
  Team(Json j)
      : id = j['id'],
        name = j['name'],
        workspaceId = j['workspace_id'],
        workspace = j['workspace'],
        departmentId = j['department_id'],
        department = j['department'],
        members = listOf(j['members'], Named.new);
  final String id, name, workspaceId, workspace;
  final String? departmentId, department;
  final List<Named> members;
}

class DeviceSession {
  DeviceSession(Json j)
      : id = j['id'], app = j['type'] == 'app', name = j['name'] ?? '', lastActive = _date(j['last_active_at'])!, current = j['current'];
  final String id, name;
  final bool app, current;
  final DateTime lastActive;
}

class LoginEvent {
  LoginEvent(Json j) : outcome = j['outcome'], ip = j['ip_address'], at = _date(j['created_at'])!;
  final String outcome;
  final String? ip;
  final DateTime at;
}
