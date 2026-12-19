import '../services/server_client.dart' show cleanServerUrl;

/// Path of the web app on the server (see app.module.ts of the server)
const webAppPath = '/app';

/// What a share link gives access to (see Share.ts of the server)
enum ShareType {
  /// All tasks of a personal project. Tasks can be added to it (with [SharePermissions.canCreate])
  project,

  /// Only a single personal task (in whichever project it currently is)
  task;

  /// The type of [name], or null if this version of the app does not know it
  static ShareType? tryParse(Object? name) {
    for (final type in values) {
      if (type.name == name) return type;
    }
    return null;
  }
}

/// A link that gives anyone who holds it access to the tasks of a personal entry (see share.service.ts of the server)
class Share {
  final int shareId;
  final ShareType shareType;

  /// syncIdHash of the shared entry (a project or a task, see [shareType])
  final String entryIdHash;
  final String token;
  final bool canCreate;
  final bool canEdit;
  final bool canDelete;
  final DateTime createdDate;

  /// After this point in time the link does not work anymore. Null if it never expires
  final DateTime? expires;

  const Share({
    required this.shareId,
    required this.shareType,
    required this.entryIdHash,
    required this.token,
    required this.canCreate,
    required this.canEdit,
    required this.canDelete,
    required this.createdDate,
    this.expires,
  });

  factory Share.fromJson(Map<String, dynamic> json) {
    final expires = (json['expires'] as num?)?.toInt();
    return Share(
      shareId: (json['shareId'] as num).toInt(),
      shareType: ShareType.tryParse(json['shareType']) ?? (throw FormatException('Unknown share type ${json['shareType']}')),
      entryIdHash: json['entryIdHash'] as String,
      token: json['token'] as String,
      canCreate: json['canCreate'] == true,
      canEdit: json['canEdit'] == true,
      canDelete: json['canDelete'] == true,
      createdDate: DateTime.fromMillisecondsSinceEpoch((json['createdDate'] as num).toInt()),
      expires: expires == null ? null : DateTime.fromMillisecondsSinceEpoch(expires),
    );
  }

  SharePermissions get permissions => SharePermissions(canCreate: canCreate, canEdit: canEdit, canDelete: canDelete);

  bool isExpired(DateTime now) => expires != null && !expires!.isAfter(now);

  /// The link that opens the shared entry in the web app of the server [serverUrl] (see [shareTokenFromUri]).
  /// The link does not contain the type: the server tells it when the link is opened (see SharedLinkService.load)
  String link(String serverUrl) => '${cleanServerUrl(serverUrl)}$webAppPath?$shareQueryParameter=$token';
}

/// Permissions of a share link
class SharePermissions {
  final bool canCreate;
  final bool canEdit;
  final bool canDelete;

  const SharePermissions({this.canCreate = false, this.canEdit = false, this.canDelete = false});

  factory SharePermissions.fromJson(Map<String, dynamic> json) => SharePermissions(
        canCreate: json['canCreate'] == true,
        canEdit: json['canEdit'] == true,
        canDelete: json['canDelete'] == true,
      );

  SharePermissions copyWith({bool? canCreate, bool? canEdit, bool? canDelete}) => SharePermissions(
        canCreate: canCreate ?? this.canCreate,
        canEdit: canEdit ?? this.canEdit,
        canDelete: canDelete ?? this.canDelete,
      );
}

/// The query parameter of a share link that holds its token (see [Share.link])
const shareQueryParameter = 'share';

/// The token of a share link (see [Share.link]), or null if [uri] is not a share link.
/// The token is part of the query instead of the fragment, because the web app uses hash urls: Flutter replaces the
/// fragment with its own route, so a token in it would be lost on reload. A changed query also makes the browser load
/// the page again when a link is pasted into an open app, instead of passing it to the router of the app.
String? shareTokenFromUri(Uri uri) {
  final token = uri.queryParameters[shareQueryParameter];
  return token != null && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token) ? token : null;
}
