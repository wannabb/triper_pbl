import 'auth_api.dart';
import 'trip_api.dart';
import 'codef_api.dart';
import 'api_exception.dart';

/// 여러 API를 조합하는 계정 작업
class AccountApi {
  AccountApi._();

  /// 회원 탈퇴: 카드사 연동 확인 → 본인 재확인 → 여행/지출 삭제 → 계정 삭제
  static Future<void> deleteAccount({String? password}) async {
    // 1. CODEF 카드사 연동 상태 확인
    final connection = await CodefApi.getConnectionStatus();

    if (connection['connected'] == true) {
      throw const ApiException('회원탈퇴를 진행하려면 먼저 카드사 연동을 해제해주세요.');
    }

    if (connection['registering'] == true) {
      throw const ApiException('카드사 등록이 진행 중입니다. 등록 상태를 확인한 후 다시 시도해주세요.');
    }

    // 2. 본인 재확인
    await AuthApi.reauthenticate(password: password);

    // 3. 여행 및 지출 데이터 삭제
    await TripApi.deleteAll();

    // 4. Firebase 계정 삭제
    await AuthApi.user!.delete();
  }
}
