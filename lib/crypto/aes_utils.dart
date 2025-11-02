import 'dart:convert';
import 'dart:typed_data';
import 'dart:math'; 
import 'package:pointycastle/export.dart' as pc;


class AESHelper {
  static const _blockSize = 16;

  static Uint8List generateRandomKey(int length) {
    final secureRandom = pc.SecureRandom("Fortuna")..seed(pc.KeyParameter(_randomBytes(32)));
    return secureRandom.nextBytes(length);
  }

  static Uint8List _randomBytes(int length) {
    final rnd = Random.secure();
    return Uint8List.fromList(List.generate(length, (_) => rnd.nextInt(256)));
  }

  static Uint8List encrypt(String plainText, Uint8List key, Uint8List iv) {
    final paddedText = _pad(Uint8List.fromList(utf8.encode(plainText)));
    final cipher = pc.CBCBlockCipher(pc.AESEngine())
      ..init(true, pc.ParametersWithIV(pc.KeyParameter(key), iv));
    return cipher.process(paddedText);
  }

  static String decrypt(Uint8List encryptedData, Uint8List key, Uint8List iv) {
    final cipher = pc.CBCBlockCipher(pc.AESEngine())
      ..init(false, pc.ParametersWithIV(pc.KeyParameter(key), iv));
    final paddedText = cipher.process(encryptedData);
    return utf8.decode(_unpad(paddedText));
  }

  static Uint8List _pad(Uint8List data) {
    final padLength = _blockSize - (data.length % _blockSize);
    return Uint8List.fromList(data + List.filled(padLength, padLength));
  }

  static Uint8List _unpad(Uint8List data) {
    final padLength = data.last;
    return data.sublist(0, data.length - padLength);
  }
}