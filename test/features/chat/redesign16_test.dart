import 'package:citecoach/features/thinkly/dashboard.dart';
import 'package:citecoach/features/thinkly/spaces.dart';
import 'package:citecoach/features/thinkly/pilot.dart';
import 'package:citecoach/features/thinkly/scan.dart';
import 'package:citecoach/core/widgets/liquid_glass.dart';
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
 for(final width in [390,320]){
 testWidgets('Autopilot and agent setup at $width',(t)async{
 t.view.physicalSize=Size(width.toDouble(),844);
 t.view.devicePixelRatio=1;
 addTearDown(t.view.resetPhysicalSize);addTearDown(t.view.resetDevicePixelRatio);
 SharedPreferences.setMockInitialValues({'askedTasks':true,'keep_agent':1});
 Plan.init(await SharedPreferences.getInstance());
 final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
 final now=DateTime.now().millisecondsSinceEpoch;
 var tracked=0;
 messenger.setMockMethodCallHandler(bridge14,(call)async{
 switch(call.method){
 case 'configs':return [jsonEncode({'id':1,'enabled':true,'name':'Meeting assistant','space':'Work','mode':'Proactive'})];
 case 'list':return {'items':[jsonEncode({'key':'quote','title':'Send the proposal','due':now+5400000,'id':1,'done':false}),jsonEncode({'key':'deck','title':'Review design feedback','due':now+86400000,'id':2,'done':false})]};
 case 'track':tracked++;return 1;
 default:throw MissingPluginException();
 }
 });
 var items=[jsonEncode({'id':'1','text':'Alex will submit the report tomorrow.','app':'Teams','at':now})];
 messenger.setMockMethodCallHandler(signals,(call)async{
 if(call.method=='remove')items=[];
 return {'apps':['Teams'],'allowed':true,'items':items};
 });
 final key=GlobalKey();
 Future<void> mount(Widget page,[int? tab])async{
 await t.pumpWidget(ProviderScope(child:MaterialApp(theme:AppTheme.fromExtension(AppThemeData.daylight()),home:RepaintBoundary(key:key,child:Scaffold(body:page,bottomNavigationBar:tab==null?null:Padding(padding:const EdgeInsets.fromLTRB(12,4,12,10),child:LiquidGlass(bar:true,radius:32,child:Dock16(tab))))))));
 await t.pumpAndSettle();
 }
 Future<void> shot(String name)async{
 expect(t.takeException(),isNull);
 if(width!=390)return;
 await t.runAsync(()async{
 final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
 final image=await boundary.toImage(pixelRatio:2);
 final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
 Directory('build/ui-previews').createSync(recursive:true);
 File('build/ui-previews/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
 image.dispose();
 });
 }
 Future<void> tap(String label)async{
 await t.ensureVisible(find.text(label));await t.pumpAndSettle();
 await t.tap(find.text(label));await t.pumpAndSettle();
 }
 await mount(const Dashboard(),0);
 await t.runAsync(()async{await precacheImage(const AssetImage('assets/icons/app_icon.png'),key.currentContext!);});await t.pumpAndSettle();
 expect(find.text('Send the proposal'),findsOneWidget);
 await shot('Home');
 await mount(const ScanScreen(),2);await shot('Scan');
 await mount(const Pilot());await shot('Autopilot');
 expect(tracked,0);
 await tap('Track in Today');expect(tracked,1);
 expect(find.text('Track in Today'),findsNothing);
 await t.pump(const Duration(seconds:5));await t.pumpAndSettle();
 await mount(const AgentWizard());
 await tap('Meeting assistant');await shot('Goal');await tap('Continue');
 await tap('Meetings');await shot('Sources');await tap('Continue');
 await tap('Autonomous');await shot('Mode');
 expect(find.text('Create agent'),findsOneWidget);
 });
 }
}
