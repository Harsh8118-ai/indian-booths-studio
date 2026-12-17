import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for platform-backed secure storage of hashed operator credentials.
///
/// Plaintext PINs must never be passed to or persisted in this store.
abstract interface class SecureCredentialStore {
  Future<String?> readEncodedPinHash();
  Future<void> writeEncodedPinHash(String encodedHash);
  Future<void> clearPinHash();
}

/// Platform keystore implementation (Android EncryptedSharedPreferences,
/// iOS Keychain, Windows DPAPI).
class FlutterSecureCredentialStore implements SecureCredentialStore {
  FlutterSecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  static const String _operatorPinKey = 'ibs_operator_pin_v2_hash';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readEncodedPinHash() {
    return _storage.read(key: _operatorPinKey);
  }

  @override
  Future<void> writeEncodedPinHash(String encodedHash) {
    return _storage.write(key: _operatorPinKey, value: encodedHash);
  }

  @override
  Future<void> clearPinHash() {
    return _storage.delete(key: _operatorPinKey);
  }
}

/// In-memory credential store reserved for automated tests.
class InMemoryCredentialStore implements SecureCredentialStore {
  String? _encodedHash;

  @override
  Future<String?> readEncodedPinHash() async => _encodedHash;

  @override
  Future<void> writeEncodedPinHash(String encodedHash) async {
    _encodedHash = encodedHash;
  }

  @override
  Future<void> clearPinHash() async {
    _encodedHash = null;
  }
}
