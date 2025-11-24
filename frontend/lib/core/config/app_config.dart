class AppConfig {
  // Set to true to use Railway backend, false for local development
  static const bool useRailway = true;
  
  // Railway backend URL - replace with your actual Railway URL
  // You can find this in your Railway dashboard under your service
  static const String railwayBaseUrl = 'https://cycletravels-production.up.railway.app';
  
  // Local development URL
  static const String localBaseUrl = 'http://localhost:8000';
  
  // Get the appropriate base URL based on configuration
  static String get baseUrl {
    if (useRailway) {
      return '$railwayBaseUrl/api/v1';
    } else {
      return '$localBaseUrl/api/v1';
    }
  }
  
  // App version
  static const String appVersion = '1.0.0';
  
  // Add other app-wide configuration here
}

