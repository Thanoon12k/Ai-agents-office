import 'dart:convert';

import 'package:ai_agent_office/main.dart';
import 'package:ai_agent_office/office_store.dart';
import 'package:ai_agent_office/task_engine.dart';
// Keep Flutter SDK Material while it supports the target toolchain.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yet_another_json_isolate/yet_another_json_isolate.dart';

// Keep deterministic widget fake time; the production SDK still uses its
// standard background JSON isolate and HTTP client.
class _TestJsonCodec implements YAJsonIsolate {
  @override String? get debugName => 'test';
  @override Future<void> initialize() async {}
  @override Future<void> dispose() async {}
  @override Future<dynamic> decode(String json) async => jsonDecode(json);
  @override Future<String> encode(Object? json) async => jsonEncode(json);
}

String _segment(Map<String, Object?> value) =>
    base64UrlEncode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

void main() {
  for(final deleting in [false,true]) {
  testWidgets('configured screen signs in, reads real adapter and ${deleting ? "deletes account" : "signs out"}', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const userId = '00000000-0000-4000-8000-000000000001';
    const email = 'demo@example.com';
    const authKey = 'sb_publishable_fixture';
    final expires = DateTime.now().add(const Duration(hours: 1));
    final jwt =
        '${_segment({'alg': 'HS256', 'typ': 'JWT'})}.'
        '${_segment({'sub': userId, 'exp': expires.millisecondsSinceEpoch ~/ 1000})}.'
        'fixture';
    final traffic = <String>[];
    final traces = <String>[];
    final client = (await tester.runAsync(
      () async => SupabaseClient(
        'https://test.example',
        authKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        isolate: _TestJsonCodec(),
        httpClient: MockClient((request) async {
          traffic.add('${request.method} ${request.url.path}');
          if (request.url.path == '/auth/v1/token') {
            expect(request.url.queryParameters['grant_type'], 'password');
            expect((jsonDecode(request.body) as Map)['email'], email);
            return http.Response(
              jsonEncode({
                'access_token': jwt,
                'token_type': 'bearer',
                'expires_in': 3600,
                'refresh_token': 'mock-refresh',
                'user': {
                  'id': userId,
                  'aud': 'authenticated',
                  'role': 'authenticated',
                  'email': email,
                  'created_at': '2026-12-08T00:00:00Z',
                  'app_metadata': <String, dynamic>{},
                  'user_metadata': <String, dynamic>{},
                },
              }),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/rest/v1/agent_office_tasks') {
            traces.add(
              'auth=${request.headers['authorization'] == 'Bearer $jwt'}, api=${request.headers['apikey'] == authKey}, query=${request.url.queryParameters}',
            );
            return http.Response(
              '[]',
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          if (request.url.path == '/functions/v1/delete-agent-office-account') {
            expect(request.headers['authorization'], 'Bearer $jwt');
            expect(jsonDecode(request.body), {'confirm':true});
            return http.Response('{"deleted":true}',200,request:request,
              headers:{'content-type':'application/json'});
          }
          if (request.url.path == '/auth/v1/logout') {
            return http.Response('', 204, request: request);
          }
          throw StateError('Unexpected mocked route: ${request.url.path}');
        }),
      ),
    ))!;
    addTearDown(() => tester.runAsync(client.dispose));
    final demo = OfficeStore(autoRun: false);
    addTearDown(demo.dispose);
    demo.add('Local account-free example', 'sample text', Skill.checklist);
    await tester.pumpWidget(OfficeApp(store: demo, client: client));
    await tester.pump(const Duration(milliseconds: 450));
    expect(traffic, isEmpty);

    await tester.tap(find.text('دخول أو إنشاء حساب'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.enterText(find.byType(TextField).first, email);
    await tester.enterText(find.byType(TextField).last, 'fixture-password');
    await tester.ensureVisible(find.text('دخول'));
    await tester.tap(find.text('دخول'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text(email), findsOneWidget);
    expect(find.text('Local account-free example'), findsNothing);
    expect(
      find.text('متزامن مع الحساب. المهام القديمة المحلية ما تنرفع.'),
      findsOneWidget,
      reason: '$traffic $traces',
    );
    expect(traffic, contains('GET /rest/v1/agent_office_tasks'));
    expect(traces.single, contains('auth=true, api=true'));
    expect(traces.single, contains('user_id: eq.$userId'));
    expect(traces.single, contains('deleted_at: is.null'));
    expect(traffic, isNot(contains('POST /rest/v1/agent_office_tasks')));

    if(deleting){
      await tester.ensureVisible(find.text('حذف الحساب والبيانات'));
      await tester.tap(find.text('حذف الحساب والبيانات'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds:450));
      await tester.tap(find.text('حذف الحساب'));
    }else{
      await tester.tap(find.text('تسجيل خروج'));
    }
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    if(deleting) expect(traffic,contains('POST /functions/v1/delete-agent-office-account'));
    expect(find.text(email), findsNothing);
    expect(find.text('دخول أو إنشاء حساب'), findsOneWidget);
    expect(demo.jobs.single.title, 'Local account-free example');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  }
}
