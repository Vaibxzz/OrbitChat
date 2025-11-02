import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStorage {
  static const _storage = FlutterSecureStorage();
  static const _verificationIdKey = 'verification_id';

  static Future<void> setVerificationId(String verificationId) async {
    await _storage.write(key: _verificationIdKey, value: verificationId);
  }

  static Future<String?> getVerificationId() async {
    return await _storage.read(key: _verificationIdKey);
  }

  static Future<void> clearVerificationId() async {
    await _storage.delete(key: _verificationIdKey);
  }
} 