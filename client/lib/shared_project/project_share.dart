import '../services/server_client.dart' show cleanServerUrl;

/// Path of the web app on the server (see app.module.ts of the server)
const webAppPath = '/app';

/// A link that gives anyone who holds it access to the tasks of a personal project (see share.service.ts of the server)
class ProjectShare {
  final int projectShareId;
  final String projectIdHash;
  final String token;
  final bool canCreate;
  final bool canEdit;
  final bool canDelete;
  final DateTime createdDate;

  /// After this point in time the link does not work anymore. Null if it never expires
  final DateTime? expires;

  const ProjectShare({
    required this.projectShareId,
    required this.projectIdHash,
    required this.token,
    required this.canCreate,
    required this.canEdit,
    required this.canDelete,
    required this.createdDate,
    this.expires,
  });

  factory ProjectShare.fromJson(Map<String, dynamic> json) {
    final expires = (json['expires'] as num?)?.toInt();
    return ProjectShare(
      projectShareId: (json['projectShareId'] as num).toInt(),
      projectIdHash: json['projectIdHash'] as String,
      token: json['token'] as String,
      canCreate: json['canCreate'] == true,
      canEdit: json['canEdit'] == true,
      canDelete: json['canDelete'] == true,
      createdDate: DateTime.fromMillisecondsSinceEpoch((json['createdDate'] as num).toInt()),
      expires: expires == null ? null : DateTime.fromMillisecondsSinceEpoch(expires),
    );
  }

  bool isExpired(DateTime now) => expires != null && !expires!.isAfter(now);

  /// The link that opens the project in the web app of the server [serverUrl] (see [shareTokenFromUri])
  String link(String serverUrl) => '${cleanServerUrl(serverUrl)}$webAppPath?$typeQueryParameter=project&$shareQueryParameter=$token';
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
}

/// The query parameter of a share link that holds its token (see [ProjectShare.link])
const shareQueryParameter = 'share';

const typeQueryParameter = 'type';

/// The token of a share link (see [ProjectShare.link]), or null if [uri] is not a share link.
/// The token is part of the query instead of the fragment, because the web app uses hash urls: Flutter replaces the
/// fragment with its own route, so a token in it would be lost on reload. A changed query also makes the browser load
/// the page again when a link is pasted into an open app, instead of passing it to the router of the app.
String? shareTokenFromUri(Uri uri) {
  final token = uri.queryParameters[shareQueryParameter];
  return token != null && RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(token) ? token : null;
}
