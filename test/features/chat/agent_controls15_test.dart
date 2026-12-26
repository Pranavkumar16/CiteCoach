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
import 'package:citecoach/features/thinkly/agent_page.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(()async{
    await (FontLoader('Lexend')..addFont(rootBundle.load('assets/fonts/Lexend-Regular.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  testWidgets('save an autonomous weekly schedule, verify persistence and run the report',(tester)async{
    tester.view.physicalSize=const Size(390,2040);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'askedTasks':true});
    Plan.init(await SharedPreferences.getInstance());
    String? saved;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(bridge14,(call)async{
      switch(call.method){
        case 'list':return {'items':<String>[]};
        case 'configs':return <String>[if(saved!=null)saved!];
        case 'configure':saved=call.arguments['json'] as String;return true;
        case 'report':return 'Weekly report generated';
        default:throw MissingPluginException();
      }
    });
    final key=GlobalKey();
    await tester.pumpWidget(ProviderScope(child:MaterialApp(theme:AppTheme.fromExtension(AppThemeData.daylight()),home:RepaintBoundary(key:key,child:const AgentPage({'id':1,'space':'Work','name':'Meeting assistant','instructions':'Track commitments and prepare a weekly report.'})))));
    await tester.pumpAndSettle();
    for(final label in ['Assistant settings','Track tasks automatically','Weekly','Shares','Advanced','Local memory','Save assistant settings']){
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final config=jsonDecode(saved!);
    expect(config['frequency'],'Weekly');
    expect(config['weekday'],5);
    expect(config['mode'],'Autonomous');
    expect(config['memory'],true);
    expect(config['events'],contains('Shares'));
    expect(Plan.prefs.getInt('keep_agent'),1);
    expect(tester.takeException(),isNull);
    await tester.runAsync(()async{
      final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image=await boundary.toImage(pixelRatio:2);
      final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
      Directory('build/ui-previews').createSync(recursive:true);
      File('build/ui-previews/agents15.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.ensureVisible(find.text('Run report now'));
    await tester.tap(find.text('Run report now'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly report generated'),findsOneWidget);
  });
}
