import 'dart:convert';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static String baseUrl = const String.fromEnvironment(
    'API_BASE_URL', 
    defaultValue: 'https://secure-chat-backend-265321679431.us-central1.run.app',
  );
  static String? _sessionToken; // Session <jwt>

  static Map<String, String> _sessionHeaders() => {
        if (_sessionToken != null) 'Authorization': 'Session $_sessionToken',
        'Content-Type': 'application/json',
      };

  static Future<void> createSessionFromFirebase() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Not signed in');
    try {
      final idToken = await user.getIdToken();
      final resp = await http.post(
        Uri.parse('$baseUrl/auth/session'),
        headers: { 
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: jsonEncode({
          'idToken': idToken,
          'phoneNumber': user.phoneNumber,
        }),
      ).timeout(const Duration(seconds: 10));
      
      if (resp.statusCode != 200) {
        throw Exception('Failed to create session: ${resp.statusCode}');
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      _sessionToken = data['token'] as String;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('session_jwt', _sessionToken!);
    } on SocketException {
      throw Exception('Network error: Cannot connect to server. Please check your internet connection.');
    } on http.ClientException catch (e) {
      if (e.message.contains('Connection reset')) {
        throw Exception('Connection failed. The server may be temporarily unavailable. Please try again.');
      }
      throw Exception('Network error: ${e.message}');
    } catch (e) {
      throw Exception('Failed to create session: ${e.toString()}');
    }
  }

  static Future<void> restoreSessionIfPossible() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('session_jwt');
    if (cached != null && cached.isNotEmpty) {
      _sessionToken = cached;
      return;
    }
    if (FirebaseAuth.instance.currentUser != null) {
      await createSessionFromFirebase();
    }
  }

  static Future<bool> isUserRegistered(String phoneNumber) async {
    // If we have a profile, consider registered
    final resp = await http.get(Uri.parse('$baseUrl/users/me'), headers: _sessionHeaders());
    if (resp.statusCode != 200) return false;
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return data['user'] != null;
  }

  static Future<bool> registerUser(String username, String phoneNumber, File profileImage) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/users'),
      headers: _sessionHeaders(),
      body: jsonEncode({ 'username': username, 'phone': phoneNumber }),
    );
    return resp.statusCode == 200;
  }

  static Future<bool> uploadPublicKey(String phoneNumber, String publicPem) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/keys/public'),
      headers: _sessionHeaders(),
      body: jsonEncode({ 'phoneNumber': phoneNumber, 'publicKeyPem': publicPem }),
    );
    return resp.statusCode == 200;
  }

  static Future<String?> getPublicKey(String phoneNumber) async {
    final resp = await http.get(
      Uri.parse('$baseUrl/keys/public/$phoneNumber'),
      headers: _sessionHeaders(),
    );
    if (resp.statusCode != 200) return null;
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return data['publicKeyPem'] as String?;
  }

  static Future<bool> sendMessage({
    required String from,
    required String to,
    required String encryptedMessageBase64,
    required String encryptedAesKeyBase64,
    required String ivBase64,
  }) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/messages'),
      headers: _sessionHeaders(),
      body: jsonEncode({
        'from': from,
        'to': to,
        'message': encryptedMessageBase64,
        'aes_key': encryptedAesKeyBase64,
        'iv': ivBase64,
      }),
    );
    if (resp.statusCode == 201 || resp.statusCode == 200) return true;
    if (resp.statusCode == 404) {
      throw Exception('Recipient not found');
    }
    if (resp.statusCode == 409) {
      throw Exception('Recipient has no public key yet');
    }
    throw Exception('Send failed (${resp.statusCode})');
  }

  static Future<List<Map<String, String>>> receiveMessages(String phoneNumber) async {
    final resp = await http.get(
      Uri.parse('$baseUrl/messages/$phoneNumber'),
      headers: _sessionHeaders(),
    );
    if (resp.statusCode != 200) return [];
    final List data = jsonDecode(resp.body) as List? ?? [];
    return data.map<Map<String, String>>((m) => {
          'from': (m['from'] ?? '') as String,
          'message': (m['message'] ?? '') as String,
          'aes_key': (m['aes_key'] ?? '') as String,
          'iv': (m['iv'] ?? '') as String,
        }).toList();
  }

  static Future<List<Map<String, String>>> lookupContacts(List<String> phoneNumbers) async {
    final resp = await http.post(
      Uri.parse('$baseUrl/contacts/lookup'),
      headers: _sessionHeaders(),
      body: jsonEncode({ 'numbers': phoneNumbers }),
    );
    if (resp.statusCode != 200) return [];
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final List regs = data['registered'] as List? ?? [];
    return regs.map<Map<String, String>>((e) => {
      'phone': (e['phone'] ?? '') as String,
      'username': (e['username'] ?? '') as String,
    }).toList();
  }
}
