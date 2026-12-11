import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:project_parakh_mobile/core/api_client.dart';
import 'package:project_parakh_mobile/core/storage_service.dart';
import 'package:project_parakh_mobile/providers/auth_provider.dart';
import 'package:project_parakh_mobile/providers/compliance_provider.dart';
import 'package:project_parakh_mobile/providers/scan_provider.dart';
import 'package:project_parakh_mobile/providers/sync_provider.dart';
import 'package:project_parakh_mobile/screens/login_screen.dart';

void main() {
  testWidgets('LoginScreen renders without hardcoded credentials', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final apiClient = ApiClient(storage, baseUrl: 'https://api.example.com/api/v1');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider(apiClient, storage)),
          ChangeNotifierProvider(create: (_) => ScanProvider(apiClient)),
          ChangeNotifierProvider(create: (_) => ComplianceProvider(apiClient, storage)),
          ChangeNotifierProvider(create: (_) => SyncProvider(apiClient, storage)),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pump();

    expect(find.text('PARAKH Portal Sign In'), findsOneWidget);
    expect(find.text('password123'), findsNothing);
    expect(find.text('DOCA-INSP-2026'), findsNothing);
  });
}
