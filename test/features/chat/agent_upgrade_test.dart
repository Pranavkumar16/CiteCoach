import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:citecoach/core/database/database_provider.dart';
import 'package:citecoach/core/theme/app_theme.dart';
import 'package:citecoach/core/theme/app_theme_data.dart';
import 'package:citecoach/features/library/providers/library_provider.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:citecoach/features/thinkly/insights.dart';
import 'package:citecoach/features/thinkly/spaces.dart';

class _TestStore implements Database {
  final int count;
  _TestStore(this.count);
  @override
  dynamic noSuchMethod(Invocation call) {
    if (call.memberName == #execute) return Future<void>.value();
    if (call.memberName == #rawQuery) {
      return Future<List<Map<String,Object?>>>.value([{'name':'space_tools'}]);
    }
    if (call.memberName == #query) {
      return Future<List<Map<String,Object?>>>.value([
        for(int i=1;i<=count;i++)
          {'id':i,'name':'Agent $i','kind':'agent','space':'Work','instructions':'Draft $i'}
      ]);
    }
    return super.noSuchMethod(call);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Lexend')..addFont(rootBundle.load('assets/fonts/Lexend-Regular.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Plan.init(await SharedPreferences.getInstance());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(bridge14,(call) async {
      if(call.method=='list') return {'enabled':true,'items':['{"key":"a","due":0}','{"key":"b","due":1}']};
      return true;
    });
  });
  Widget wrap(int count,Widget child)=>ProviderScope(
    overrides:[databaseProvider.overrideWith((ref)async=>_TestStore(count)),
      documentsProvider.overrideWith((ref)=>[])],
    child:MaterialApp(theme:AppTheme.fromExtension(AppThemeData.daylight()),home:Scaffold(body:child)));
  for(final count in [0,1]){
    testWidgets('tip for $count agents has no pricing and stays dismissed',(tester)async{
      tester.view.physicalSize=const Size(360,580);
      tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final key=GlobalKey();
      final home=wrap(count,RepaintBoundary(key:key,child:ColoredBox(color:Colors.white,child:ListView(padding:const EdgeInsets.all(18),children:const [Overview141()]))));
      await tester.pumpWidget(home);
      await tester.pumpAndSettle();
      expect(find.text(count==0?'Leave with a plan':'Keep work and study separate'),findsOneWidget);
      expect(find.textContaining('29.99',findRichText:true),findsNothing);
      expect(find.text('2 pending  ·  1 overdue'),findsOneWidget);
      await tester.runAsync(() async {
        final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image=await boundary.toImage(pixelRatio:2);
        final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
        Directory('build/ui-previews').createSync(recursive:true);
        File('build/ui-previews/tip-$count.png').writeAsBytesSync(bytes!.buffer.asUint8List());
        image.dispose();
      });
      await tester.tap(find.byTooltip('Dismiss tip'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Dismiss tip'),findsNothing);
      expect(Plan.prefs.getBool(count==0?'introAgent141':'proAgent141'),isTrue);
    });
  }
  testWidgets('returning to Free lets the owner keep one of five without deletion',(tester)async{
    tester.view.physicalSize=const Size(430,2100);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    await Plan.grant(true);
    await tester.pumpWidget(wrap(5,Builder(builder:(ctx)=>TextButton(onPressed:()async{
      if(await Plan.chooseFree(ctx))await Plan.grant(false);
    },child:const Text('Choose')))));
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agent 3 · Work'));
    await tester.pumpAndSettle();
    expect(Plan.prefs.getInt('keep_agent'),3);
    expect(Plan.pro,isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(wrap(5,Consumer(builder:(ctx,ref,_)=>ref.watch(databaseProvider).hasValue?const Spaces():const SizedBox())));
    await tester.pumpAndSettle();
    expect(find.text('Draft 3',skipOffstage:false),findsOneWidget);
    expect(find.textContaining('Paused ·',skipOffstage:false),findsNWidgets(4));
    await Plan.grant(true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Paused ·',skipOffstage:false),findsNothing);
    expect(find.text('Draft 1',skipOffstage:false),findsOneWidget);
  });
}
