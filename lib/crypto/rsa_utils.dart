import 'dart:convert';
import 'dart:typed_data';
import 'dart:math';
// ignore: depend_on_referenced_packages
import 'package:pointycastle/export.dart';
import 'package:asn1lib/asn1lib.dart';

class RSAHelper {
  static AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey> generateKeyPair({int bitLength = 2048}) {
    final keyParams = RSAKeyGeneratorParameters(BigInt.parse('65537'), bitLength, 64);
    final secureRandom = _getSecureRandom();

    final rngParams = ParametersWithRandom(keyParams, secureRandom);
    final keyGenerator = RSAKeyGenerator();
    keyGenerator.init(rngParams);

    final pair = keyGenerator.generateKeyPair();
    final publicKey = pair.publicKey as RSAPublicKey;
    final privateKey = pair.privateKey as RSAPrivateKey;
    return AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>(publicKey, privateKey);
  }

  static SecureRandom _getSecureRandom() {
    final secureRandom = FortunaRandom();
    final seedSource = Random.secure();
    final seeds = <int>[];
    for (int i = 0; i < 32; i++) {
      seeds.add(seedSource.nextInt(256));
    }
    secureRandom.seed(KeyParameter(Uint8List.fromList(seeds)));
    return secureRandom;
  }

  static String encodePublicKeyToPemPKCS1(RSAPublicKey publicKey) {
    final topLevel = ASN1Sequence();

    topLevel.add(ASN1Integer(publicKey.modulus!));
    topLevel.add(ASN1Integer(publicKey.exponent!));

    final dataBase64 = base64.encode(topLevel.encodedBytes);
    return '-----BEGIN RSA PUBLIC KEY-----\n${_chunk(dataBase64)}\n-----END RSA PUBLIC KEY-----';
  }

  static String encodePrivateKeyToPemPKCS1(RSAPrivateKey privateKey) {
    final topLevel = ASN1Sequence();

    topLevel.add(ASN1Integer(BigInt.from(0)));
    topLevel.add(ASN1Integer(privateKey.n!));
    topLevel.add(ASN1Integer(privateKey.exponent!));
    topLevel.add(ASN1Integer(privateKey.p!));
    topLevel.add(ASN1Integer(privateKey.q!));
    topLevel.add(ASN1Integer(privateKey.privateExponent!));
    topLevel.add(ASN1Integer(privateKey.d!));
    topLevel.add(ASN1Integer(privateKey.q!.modInverse(privateKey.p!)));

    final dataBase64 = base64.encode(topLevel.encodedBytes);
    return '-----BEGIN RSA PRIVATE KEY-----\n${_chunk(dataBase64)}\n-----END RSA PRIVATE KEY-----';
  }

  static String _chunk(String str) {
    const chunkSize = 64;
    final chunks = <String>[];
    for (var i = 0; i < str.length; i += chunkSize) {
      chunks.add(str.substring(i, i + chunkSize > str.length ? str.length : i + chunkSize));
    }
    return chunks.join('\n');
  }

  // Encrypt data with public key
  static Uint8List rsaEncrypt(RSAPublicKey publicKey, Uint8List dataToEncrypt) {
    final encryptor = OAEPEncoding(RSAEngine());
    encryptor.init(true, PublicKeyParameter<RSAPublicKey>(publicKey)); // true=encrypt

    return _processInBlocks(encryptor, dataToEncrypt);
  }

  // Decrypt data with private key
  static Uint8List rsaDecrypt(RSAPrivateKey privateKey, Uint8List cipherText) {
    final decryptor = OAEPEncoding(RSAEngine());
    decryptor.init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey)); // false=decrypt

    return _processInBlocks(decryptor, cipherText);
  }

  static Uint8List _processInBlocks(AsymmetricBlockCipher engine, Uint8List input) {
    final numBlocks = (input.length / engine.inputBlockSize).ceil();
    final output = <int>[];

    for (var i = 0; i < numBlocks; i++) {
      final start = i * engine.inputBlockSize;
      final end = start + engine.inputBlockSize;
      final chunk = input.sublist(start, end > input.length ? input.length : end);
      final processed = engine.process(chunk);
      output.addAll(processed);
    }

    return Uint8List.fromList(output);
  }

  // New methods for PEM parsing

  static AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey> parseKeyPairFromPem(String publicPem, String privatePem) {
    final publicKey = parsePublicKeyFromPem(publicPem);
    final privateKey = parsePrivateKeyFromPem(privatePem);
    return AsymmetricKeyPair<RSAPublicKey, RSAPrivateKey>(publicKey, privateKey);
  }

  static RSAPublicKey parsePublicKeyFromPem(String publicPem) {
    final parser = ASN1Parser(_decodePEM(publicPem));
    final sequence = parser.nextObject() as ASN1Sequence;
    final modulus = (sequence.elements[0] as ASN1Integer).valueAsBigInteger;
    final exponent = (sequence.elements[1] as ASN1Integer).valueAsBigInteger;
    return RSAPublicKey(modulus, exponent);
  }

  static RSAPrivateKey parsePrivateKeyFromPem(String privatePem) {
    final parser = ASN1Parser(_decodePEM(privatePem));
    final sequence = parser.nextObject() as ASN1Sequence;
    // Skip version (sequence.elements[0])
    final modulus = (sequence.elements[1] as ASN1Integer).valueAsBigInteger;
    final privateExponent = (sequence.elements[2] as ASN1Integer).valueAsBigInteger;
    final p = (sequence.elements[3] as ASN1Integer).valueAsBigInteger;
    final q = (sequence.elements[4] as ASN1Integer).valueAsBigInteger;
    return RSAPrivateKey(modulus, privateExponent, p, q);
  }

  static Uint8List _decodePEM(String pem) {
    final lines = pem.split('\n');
    final base64Str = lines.where((line) => !line.startsWith('-----')).join('');
    return base64.decode(base64Str);
  }
}
