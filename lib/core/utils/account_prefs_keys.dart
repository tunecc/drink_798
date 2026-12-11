/// Builds preference keys scoped to one local account.
///
/// With no current account the legacy global names are returned, which keeps
/// logged-out and pre-migration behavior defined.
class AccountPrefsKeys {
  const AccountPrefsKeys(this.accountId);

  final String? accountId;

  String key(String name) {
    final id = accountId;
    if (id == null || id.isEmpty) return name;
    return 'account:$id:$name';
  }

  String note(String deviceId) => key('device_note_$deviceId');

  String get notePrefix => key('device_note_');
}
