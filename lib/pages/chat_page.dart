import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../crypto/rsa_utils.dart';
import '../crypto/aes_utils.dart';
import '../server/api_service.dart';
import '../widgets/orbit_chat_logo.dart';
import 'package:pointycastle/export.dart' as pc;

class ChatPage extends StatefulWidget {
  final String recipientPhoneNumber; // Phone number of the person you're chatting with
  const ChatPage({super.key, required this.recipientPhoneNumber});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with TickerProviderStateMixin {
  List<String> _messages = [];
  final TextEditingController _msgController = TextEditingController();
  String? _currentUserPhone; // Current logged-in user's phone number
  late pc.AsymmetricKeyPair<pc.RSAPublicKey, pc.RSAPrivateKey> myKeyPair;
  Timer? _pollingTimer;
  final Map<int, AnimationController> _messageAnimations = {};

  @override
  void initState() {
    super.initState();
    // Get current user's phone number from Firebase Auth
    final user = FirebaseAuth.instance.currentUser;
    _currentUserPhone = user?.phoneNumber;
    _initializeKeysAndMessages();
  }

  Future<void> _initializeKeysAndMessages() async {
    if (_currentUserPhone == null) {
      // User not logged in - shouldn't happen, but handle gracefully
      return;
    }

    final prefs = await SharedPreferences.getInstance();

    final privatePem = prefs.getString('private_key');
    final publicPem = prefs.getString('public_key');

    if (privatePem != null && publicPem != null) {
      myKeyPair = RSAHelper.parseKeyPairFromPem(publicPem, privatePem);
    } else {
      final pair = RSAHelper.generateKeyPair();
      myKeyPair = pc.AsymmetricKeyPair<pc.RSAPublicKey, pc.RSAPrivateKey>(pair.publicKey, pair.privateKey);
      final privatePemNew = RSAHelper.encodePrivateKeyToPemPKCS1(myKeyPair.privateKey);
      final publicPemNew = RSAHelper.encodePublicKeyToPemPKCS1(myKeyPair.publicKey);
      await prefs.setString('private_key', privatePemNew);
      await prefs.setString('public_key', publicPemNew);
    }

    await _uploadMyPublicKey();

    // Store messages per conversation (chat thread)
    final chatKey = _getChatKey(_currentUserPhone!, widget.recipientPhoneNumber);
    final savedMessages = prefs.getString('messages_$chatKey');
    if (savedMessages != null) {
      setState(() {
        _messages = List<String>.from(jsonDecode(savedMessages));
      });
    }

    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _receiveMessages();
    });
  }

  // Generate consistent chat key from two phone numbers (sorted)
  String _getChatKey(String phone1, String phone2) {
    final phones = [phone1, phone2]..sort();
    return '${phones[0]}_${phones[1]}';
  }

  Future<void> _uploadMyPublicKey() async {
    if (_currentUserPhone == null) return;
    final publicPem = RSAHelper.encodePublicKeyToPemPKCS1(myKeyPair.publicKey);
    await ApiService.uploadPublicKey(_currentUserPhone!, publicPem);
  }

  Future<void> _saveMessages() async {
    if (_currentUserPhone == null) return;
    final prefs = await SharedPreferences.getInstance();
    final chatKey = _getChatKey(_currentUserPhone!, widget.recipientPhoneNumber);
    await prefs.setString('messages_$chatKey', jsonEncode(_messages));
  }

  Future<void> _sendMessage() async {
    if (_currentUserPhone == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Not logged in')),
      );
      return;
    }

    final plainText = _msgController.text.trim();
    if (plainText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a message')),
      );
      return;
    }

    final recipientPhone = widget.recipientPhoneNumber;
    if (recipientPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No recipient selected')),
      );
      return;
    }

    try {
      final aesKey = AESHelper.generateRandomKey(32);
      final iv = AESHelper.generateRandomKey(16);

      final encryptedMessage = AESHelper.encrypt(plainText, aesKey, iv);

      // Get recipient's public key using their phone number
      final recipientKeyPem = await ApiService.getPublicKey(recipientPhone);
      if (recipientKeyPem == null || recipientKeyPem.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Contact "$recipientPhone" not found or not registered')),
          );
        }
        return;
      }

      final recipientPublicKey = RSAHelper.parsePublicKeyFromPem(recipientKeyPem);
      final encryptedAesKey = RSAHelper.rsaEncrypt(recipientPublicKey, aesKey);

      final ivBase64 = base64Encode(iv);

      await ApiService.sendMessage(
        from: _currentUserPhone!,
        to: recipientPhone,
        encryptedMessageBase64: base64Encode(encryptedMessage),
        encryptedAesKeyBase64: base64Encode(encryptedAesKey),
        ivBase64: ivBase64,
      );

      if (mounted) {
        setState(() {
          _messages.add("You: $plainText");
          _msgController.clear();
        });
        await _saveMessages();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to send: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _receiveMessages() async {
    if (_currentUserPhone == null) return;
    
    final received = await ApiService.receiveMessages(_currentUserPhone!);
    for (var msg in received) {
      try {
        // Only show messages from the current recipient
        final sender = msg['from']!;
        if (sender != widget.recipientPhoneNumber) continue;

        final encryptedMessage = base64Decode(msg['message']!);
        final encryptedAesKey = base64Decode(msg['aes_key']!);
        final iv = base64Decode(msg['iv']!);

        final decryptedAesKey = RSAHelper.rsaDecrypt(myKeyPair.privateKey, encryptedAesKey);
        final plainMessage = AESHelper.decrypt(encryptedMessage, decryptedAesKey, iv);

        // Avoid duplicate messages
        final messageText = "$sender: $plainMessage";
        if (!_messages.contains(messageText)) {
          setState(() {
            _messages.add(messageText);
          });
          await _saveMessages();
        }
      } catch (e) {
        print("Decryption error: $e");
      }
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _msgController.dispose();
    for (var controller in _messageAnimations.values) {
      controller.dispose();
    }
    _messageAnimations.clear();
    super.dispose();
  }

  Widget _buildMessageBubble(String message, int index) {
    final isSentByMe = message.startsWith("You:");
    final displayText = isSentByMe ? message.substring(4).trim() : message;
    final isError = message.contains('❌');
    
    // Create animation controller for this message if it doesn't exist
    if (!_messageAnimations.containsKey(index)) {
      _messageAnimations[index] = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 400),
      );
      _messageAnimations[index]!.forward();
    }
    
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(isSentByMe ? 20 * (1 - value) : -20 * (1 - value), 0),
          child: Opacity(
            opacity: value,
            child: Align(
              alignment: isSentByMe ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                constraints: const BoxConstraints(maxWidth: 280),
                decoration: BoxDecoration(
                  gradient: isError 
                      ? null
                      : isSentByMe 
                          ? const LinearGradient(
                              colors: [Color(0xFF6B46C1), Color(0xFF8B5CF6)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                  color: isError 
                      ? Colors.red.shade50
                      : isSentByMe 
                          ? null
                          : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(24),
                    topRight: const Radius.circular(24),
                    bottomLeft: Radius.circular(isSentByMe ? 24 : 6),
                    bottomRight: Radius.circular(isSentByMe ? 6 : 24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(isSentByMe ? 0.15 : 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                      spreadRadius: 0,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        displayText,
                        style: TextStyle(
                          fontSize: 16,
                          color: isError 
                              ? Colors.red.shade800
                              : isSentByMe 
                                  ? Colors.white 
                                  : Colors.black87,
                          height: 1.4,
                          fontWeight: isSentByMe ? FontWeight.w500 : FontWeight.normal,
                        ),
                      ),
                    ),
                    if (isSentByMe && !isError) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        Icons.done_all_rounded,
                        size: 14,
                        color: Colors.white70,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.white.withOpacity(0.3),
              child: Text(
                widget.recipientPhoneNumber.isNotEmpty 
                    ? widget.recipientPhoneNumber.replaceAll(RegExp(r'[^0-9]'), '').substring(0, 1).toUpperCase()
                    : 'U',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.recipientPhoneNumber.isNotEmpty ? widget.recipientPhoneNumber : 'Chat',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    'Tap to view profile',
                    style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.8)),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF6B46C1),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.videocam, color: Colors.white),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.phone, color: Colors.white),
            onPressed: () {},
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onPressed: () {},
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF5F5F5), Color(0xFFE8E8E8)],
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 800),
                            curve: Curves.elasticOut,
                            builder: (context, value, child) {
                              return Transform.scale(
                                scale: value,
                                child: Container(
                                  padding: const EdgeInsets.all(24),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF6B46C1), Color(0xFF8B5CF6)],
                                    ),
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF6B46C1).withOpacity(0.3),
                                        blurRadius: 20,
                                        spreadRadius: 5,
                                      ),
                                    ],
                                  ),
                                  child: const OrbitChatLogo(
                                    size: 48,
                                    showAnimation: false,
                                  ),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'No messages yet 💬',
                            style: TextStyle(
                              color: Colors.grey[700],
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Start the conversation!',
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      reverse: false,
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final message = _messages[index];
                        return _buildMessageBubble(message, index);
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SafeArea(
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.add_circle_outline_rounded, color: Color(0xFF6B46C1)),
                        onPressed: () {},
                      ),
                    ),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F0F0),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: TextField(
                          controller: _msgController,
                          decoration: const InputDecoration(
                            hintText: 'Type a message...',
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          ),
                          maxLines: null,
                          textCapitalization: TextCapitalization.sentences,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6B46C1), Color(0xFF8B5CF6)],
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF6B46C1).withOpacity(0.4),
                            blurRadius: 12,
                            spreadRadius: 0,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: _sendMessage,
                          borderRadius: BorderRadius.circular(30),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            child: const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}