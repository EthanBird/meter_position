import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:locator_platform_interfaces/locator_platform_interfaces.dart';

/// 仅供开发环境联调的 M3 软件密钥适配器。
///
/// 密钥材料以 `flutter_secure_storage` 软件数据存放，签名使用 HMAC-SHA-256。
/// 该存储方式不证明密钥由硬件生成、硬件保护或不可导出；此实现因此明确报告
/// 为“软件且可导出”，绝不冒充硬件 Keystore。正式国密/硬件签名实现可在不改
/// 业务层的情况下替换。
/// 默认构造函数和未定义的解封装套件都坚持失败关闭。只有显式调用
/// [SecureStorageKeyAdapter.development] 才能启用联调 HMAC，且其结果不能
/// 作为正式 ReturnPackage 的机构签名。
final class SecureStorageKeyAdapter implements SecureKeyPort {
  SecureStorageKeyAdapter({FlutterSecureStorage? storage})
    : _storage = storage ?? FlutterSecureStorage(),
      _developmentEnabled = false;

  SecureStorageKeyAdapter.development({FlutterSecureStorage? storage})
    : _storage = storage ?? FlutterSecureStorage(),
      _developmentEnabled = true;

  static const String _prefix = 'locator.field.key.';
  final FlutterSecureStorage _storage;
  final bool _developmentEnabled;

  Future<SecureKeyDescriptor> ensureDevelopmentSigningKey(String keyId) async {
    _requireDevelopmentMode();
    _requireKeyId(keyId);
    final String storageKey = '$_prefix$keyId';
    String? encoded = await _storage.read(key: storageKey);
    if (encoded == null) {
      final Random random = Random.secure();
      final Uint8List bytes = Uint8List.fromList(
        List<int>.generate(32, (int _) => random.nextInt(256)),
      );
      encoded = base64UrlEncode(bytes);
      await _storage.write(key: storageKey, value: encoded);
    }
    final Uint8List validated = _decodeStoredKey(encoded);
    validated.fillRange(0, validated.length, 0);
    return SecureKeyDescriptor(
      keyId: keyId,
      algorithm: 'DEVELOPMENT-HMAC-SHA-256',
      hardwareBacked: false,
      exportable: true,
    );
  }

  @override
  Future<SecureKeyDescriptor> describeKey(String keyId) async {
    _requireDevelopmentMode();
    _requireKeyId(keyId);
    final String? encoded = await _storage.read(key: '$_prefix$keyId');
    if (encoded == null) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.secureKey,
        code: PlatformFailureCode.keyUnavailable,
        message: '设备签名密钥尚未配置',
        diagnosticCode: 'KEY_NOT_PROVISIONED',
      );
    }
    final Uint8List validated = _decodeStoredKey(encoded);
    validated.fillRange(0, validated.length, 0);
    return SecureKeyDescriptor(
      keyId: keyId,
      algorithm: 'DEVELOPMENT-HMAC-SHA-256',
      hardwareBacked: false,
      exportable: true,
    );
  }

  @override
  Future<PlatformSignature> sign(SigningRequest request) async {
    _requireDevelopmentMode();
    await describeKey(request.keyId);
    final String? encoded = await _storage.read(
      key: '$_prefix${request.keyId}',
    );
    final Uint8List key = _decodeStoredKey(encoded!);
    final Uint8List preimage = request.domainSeparatedPreimage();
    try {
      final Digest digest = Hmac(sha256, key).convert(preimage);
      return PlatformSignature(
        keyId: request.keyId,
        algorithm: 'DEVELOPMENT-HMAC-SHA-256',
        purpose: request.purpose,
        domain: request.domain,
        bytes: Uint8List.fromList(digest.bytes),
      );
    } finally {
      key.fillRange(0, key.length, 0);
    }
  }

  @override
  Future<OpaqueDecryptStreamHandle> openDecryptStream(WrappedKey wrappedKey) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureKey,
      code: PlatformFailureCode.unavailable,
      message: '当前版本未启用原生不透明解密流',
      diagnosticCode: 'OPAQUE_DECRYPT_STREAM_FAIL_CLOSED',
    );
  }

  @override
  Future<Uint8List> unwrapKey(WrappedKey wrappedKey) {
    throw const PlatformCapabilityException(
      capability: PlatformCapability.secureKey,
      code: PlatformFailureCode.unavailable,
      message: '当前版本未启用密钥解封装套件',
      diagnosticCode: 'KEY_UNWRAP_FAIL_CLOSED',
    );
  }

  static void _requireKeyId(String keyId) {
    if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:@/-]{0,127}$').hasMatch(keyId)) {
      throw ArgumentError.value(
        keyId,
        'keyId',
        'must be 1-128 canonical safe ASCII characters',
      );
    }
  }

  static Uint8List _decodeStoredKey(String encoded) {
    try {
      final Uint8List key = base64Url.decode(encoded);
      if (key.length != 32) {
        throw const FormatException('unexpected development key length');
      }
      return key;
    } on Object catch (error) {
      throw PlatformCapabilityException(
        capability: PlatformCapability.secureKey,
        code: PlatformFailureCode.invalidResult,
        message: '开发签名密钥存储值损坏',
        diagnosticCode: 'DEVELOPMENT_KEY_INVALID:${error.runtimeType}',
      );
    }
  }

  void _requireDevelopmentMode() {
    if (!_developmentEnabled) {
      throw const PlatformCapabilityException(
        capability: PlatformCapability.secureKey,
        code: PlatformFailureCode.unavailable,
        message: '生产签名适配器尚未配置，拒绝使用软件 HMAC 代替',
        diagnosticCode: 'PRODUCTION_SIGNER_FAIL_CLOSED',
      );
    }
  }
}
