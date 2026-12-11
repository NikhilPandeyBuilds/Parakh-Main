import 'package:flutter/foundation.dart';

/// Project PARAKH — Constants and API Endpoints
class AppConstants {
  static const String appName = 'PARAKH';
  static const String appFullName = 'Project PARAKH — Legal Metrology Compliance';
  static const String ministryName = 'Ministry of Consumer Affairs, Food & Public Distribution';
  static const String departmentName = 'Department of Consumer Affairs (DoCA)';
  static const String problemStatementId = '26034';

  /// Build-time backend API URL supplied via:
  /// `--dart-define=PARAKH_API_BASE_URL=https://<your-backend-host>/api/v1`
  static const String envApiBaseUrl = String.fromEnvironment(
    'PARAKH_API_BASE_URL',
    defaultValue: '',
  );

  /// Local development fallback URL (used only in non-release / localhost dev sessions).
  static const String localDevApiUrl = 'http://127.0.0.1:8000/api/v1';

  static String resolveDefaultApiBaseUrl() {
    final defined = envApiBaseUrl.trim();
    if (defined.isNotEmpty) {
      return defined.endsWith('/') ? defined.substring(0, defined.length - 1) : defined;
    }
    if (!kReleaseMode) {
      return localDevApiUrl;
    }
    if (kIsWeb && (Uri.base.host == 'localhost' || Uri.base.host == '127.0.0.1')) {
      return localDevApiUrl;
    }
    return '';
  }

  static Map<String, String> get baseHeaders => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  // Endpoint routes matching FastAPI backend (/api/v1/...)
  static const String authLogin = '/auth/login';
  static const String authRefresh = '/auth/refresh';
  static const String authMe = '/auth/me';
  static const String scanUpload = '/scan/upload';
  static const String verifyCompliance = '/analysis/verify-compliance';
  static const String evidenceCommit = '/evidence/commit';
  static const String evidenceVerify = '/evidence/verify';
  static const String inspectionsList = '/inspections';
  static const String legalNotices = '/legal-notices';
  static const String syncStatus = '/sync/status';
  static const String healthCheck = '/health';

  // Legal Metrology Rules (Packaged Commodities Rules, 2011)
  static const Map<String, String> legalRules = {
    'RULE_MRP': 'Rule 6(1)(e): Maximum Retail Price (MRP) declaration with "incl. of all taxes" format',
    'RULE_NET_QTY': 'Rule 6(1)(f): Net Quantity standard units (g/kg/ml/l) & minimum font size verification',
    'RULE_DATE': 'Rule 6(1)(d): Month & Year of manufacture / packaging declaration',
    'RULE_CONSUMER_CARE': 'Rule 6(1)(h): Mandatory Consumer Care phone number & email/address',
    'RULE_MANUFACTURER': 'Rule 6(1)(a): Complete Manufacturer / Packer name and geographical address',
    'RULE_OPENFOODFACTS': 'Rule Open Food Facts: Barcode cross-verification against Open Food Facts registered database',
  };
}
