class Constants {
  // API Endpoints
  static const String baseUrl = 'https://secure-server-2nm3.onrender.com/api';
  
  // Timeouts
  static const Duration apiTimeout = Duration(seconds: 30);
  static const Duration otpTimeout = Duration(seconds: 60);
  
  // Storage Keys
  static const String userPhoneKey = 'user_phone';
  static const String userTokenKey = 'user_token';
  
  // Error Messages
  static const String networkError = 'Network error occurred. Please try again.';
  static const String invalidOtp = 'Invalid OTP. Please try again.';
  static const String otpExpired = 'OTP has expired. Please request a new one.';
  static const String serverError = 'Server error occurred. Please try again later.';
} 