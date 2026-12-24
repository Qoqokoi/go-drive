import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_drive/features/auth/providers/auth_provider.dart';
import 'package:go_drive/features/auth/screens/login_screen.dart';
import 'package:provider/provider.dart';

Widget _buildLoginTestApp() {
  return ChangeNotifierProvider(
    create: (_) => AuthProvider(),
    child: const MaterialApp(home: LoginScreen()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    dotenv.loadFromString(envString: 'BASE_URL=http://localhost:8080/api');
  });

  testWidgets('menampilkan error validasi saat form login disubmit kosong', (tester) async {
    await tester.pumpWidget(_buildLoginTestApp());

    final submitBtn = find.text('Masuk');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();

    expect(find.text('Email wajib diisi'), findsOneWidget);
    expect(find.text('Kata sandi wajib diisi'), findsOneWidget);
  });

  testWidgets('menolak format email tidak valid dan kata sandi kurang dari 6 karakter', (tester) async {
    await tester.pumpWidget(_buildLoginTestApp());

    await tester.enterText(find.byType(TextFormField).at(0), 'bukan-email');
    await tester.enterText(find.byType(TextFormField).at(1), '123');

    final submitBtn = find.text('Masuk');
    await tester.ensureVisible(submitBtn);
    await tester.tap(submitBtn);
    await tester.pump();

    expect(find.text('Format email tidak valid'), findsOneWidget);
    expect(find.text('Kata sandi minimal 6 karakter'), findsOneWidget);
  });
}
