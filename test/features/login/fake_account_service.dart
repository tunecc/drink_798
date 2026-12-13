import 'package:drink_water_app/core/models/account.dart';
import 'package:drink_water_app/core/services/account_service.dart';

/// Login widget tests use this instead of probing the network.
class FakeAccountService extends AccountService {
  FakeAccountService({
    AccountImportOutcome? outcome,
    this.riskAccepted = true,
  }) : outcome =
           outcome ??
           const AccountImportOutcome(
             savedCount: 0,
             errors: ['Token 无效或已过期'],
             notices: [],
           );

  AccountImportOutcome outcome;
  bool riskAccepted;
  int importCalls = 0;
  int adoptCalls = 0;
  String? lastRaw;
  String? lastAdoptPhone;
  TokenPlatform? lastAdoptPlatform;

  @override
  Future<AccountImportOutcome> importInput(String raw) async {
    importCalls++;
    lastRaw = raw;
    return outcome;
  }

  @override
  Future<bool> adoptActiveSession({
    String phone = '',
    TokenPlatform platform = TokenPlatform.unknown,
  }) async {
    adoptCalls++;
    lastAdoptPhone = phone;
    lastAdoptPlatform = platform;
    return adoptResult;
  }

  bool adoptResult = true;

  @override
  Future<bool> isRiskNoticeAccepted() async => riskAccepted;

  @override
  Future<void> acceptRiskNotice() async {
    riskAccepted = true;
  }
}

AccountImportOutcome acceptedOutcome({List<String> errors = const []}) {
  return AccountImportOutcome(
    savedCount: 1,
    errors: errors,
    notices: const [],
  );
}
