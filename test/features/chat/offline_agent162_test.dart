import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citecoach/core/theme/app_theme.dart';
import 'package:citecoach/core/theme/app_theme_data.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:citecoach/features/setup/data/model_downloader.dart';
import 'package:citecoach/features/chat/data/llm_service.dart';

void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
 testWidgets('Agent reads only its current tasks, never calls AI or reschedules reports',(t)async{
 t.view.physicalSize=const Size(390,1900);
 t.view.devicePixelRatio=1;
 addTearDown(t.view.resetPhysicalSize);
 addTearDown(t.view.resetDevicePixelRatio);
 SharedPreferences.setMockInitialValues({'keep_agent':1});
 Plan.init(await SharedPreferences.getInstance());
 bool done=false;
 final calls=<String>[];
 messenger.setMockMethodCallHandler(bridge14,(call)async{
 calls.add(call.method);
 if(call.method=='configs')return <String>[];
 if(call.method=='list')return {'items':[
 jsonEncode({'id':5,'agentId':1,'done':done,'due':0,'title':'Call Sam','key':'call sam'}),
 jsonEncode({'id':6,'agentId':2,'done':false,'due':0,'title':'Unrelated project','key':'private'})]};
 throw MissingPluginException();
 });
 await t.pumpWidget(ProviderScope(overrides:[llmServiceProvider.overrideWith((ref)=>throw StateError('AI must stay unloaded'))],child:const MaterialApp(home:AgentPage({'id':1,'name':'Personal planner','space':'Work','instructions':'My schedule'}))));
 await t.pumpAndSettle();
 await t.enterText(find.byType(TextField).last,'What are my pending tasks?');
 await t.pumpAndSettle();
 calls.clear();
 for(final state in [false,true]){
 done=state;
 await t.tap(find.text('Ask agent'));
 await t.pumpAndSettle();
 expect(find.textContaining('Unrelated project'),findsNothing);
 expect(find.textContaining('Call Sam'),done?findsNothing:findsOneWidget);
 if(done)expect(find.text('Open tasks · 0'),findsOneWidget);
 }
 expect(calls,['list','list']);
 });
 test('package consistency',(){
 final source=File('pubspec.yaml').readAsStringSync();
 expect(source,contains('version: 1.6.2+13'));
 for(final v in ModelVariant.values){
 expect(v.urls.single,endsWith('/${v.fileName}'));
 expect(v.urls.single,contains(RegExp(r'/resolve/[0-9a-f]{40}/')));
 }
 expect(ModelDownloader.compactSha256.length,64);
 });
}
