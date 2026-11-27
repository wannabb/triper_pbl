import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

/// CODEF 카드 승인내역 API
class CodefApi {
  CodefApi._();
  static const String _registerUrl =
      'https://asia-northeast3-tripledger-ebc18.cloudfunctions.net/codefRegisterCardAccount';

  static const String _disconnectUrl =
      'https://asia-northeast3-tripledger-ebc18.cloudfunctions.net/codefDisconnectCardAccount';

  static const String _statusUrl =
      'https://asia-northeast3-tripledger-ebc18.cloudfunctions.net/codefGetConnectionStatus';
  static const String _approvalUrl =
      'https://asia-northeast3-tripledger-ebc18.cloudfunctions.net/codefGetCardApprovals';

  /// 연결된 카드의 최근 승인내역 조회
  static Future<Map<String, dynamic>> getCardApprovals() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('로그인이 필요합니다.');
    }

    // Firebase ID Token 발급
    final idToken = await user.getIdToken();

    if (idToken == null) {
      throw Exception('Firebase 인증 토큰을 가져오지 못했습니다.');
    }

    // Cloud Function 호출
    final response = await http
        .post(
          Uri.parse(_approvalUrl),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
        )
        .timeout(const Duration(minutes: 5));

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw Exception('올바르지 않은 서버 응답입니다.');
    }

    if (response.statusCode != 200) {
      throw Exception(
        '카드 승인내역 조회 실패: ${response.statusCode}\n${response.body}',
      );
    }

    return decoded;
  }

  /// CODEF Cloud Function 공통 요청
  static Future<Map<String, dynamic>> _post(
    String url, {
    Map<String, dynamic>? body,
  }) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw Exception('로그인이 필요합니다.');
    }

    final idToken = await user.getIdToken();

    if (idToken == null) {
      throw Exception('Firebase 인증 토큰을 가져오지 못했습니다.');
    }

    final response = await http
        .post(
          Uri.parse(url),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: jsonEncode(body ?? {}),
        )
        .timeout(const Duration(seconds: 60));

    final decoded = jsonDecode(response.body);

    if (decoded is! Map<String, dynamic>) {
      throw Exception('올바르지 않은 서버 응답입니다.');
    }

    if (response.statusCode != 200 || decoded['success'] != true) {
      throw Exception(decoded['message'] ?? '카드사 요청에 실패했습니다.');
    }

    return decoded;
  }

  /// 카드 연결 상태 조회
  static Future<Map<String, dynamic>> getConnectionStatus() {
    return _post(_statusUrl);
  }

  /// 카드사 계정 등록
  static Future<void> registerCardAccount({
    required String organization,
    required String id,
    required String password,
  }) async {
    await _post(
      _registerUrl,
      body: {'organization': organization, 'id': id, 'password': password},
    );
  }

  /// 카드사 연동 해제
  static Future<void> disconnectCardAccount() async {
    await _post(_disconnectUrl);
  }
}
