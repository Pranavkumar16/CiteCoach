import 'package:citecoach/features/thinkly/study.dart';
import 'package:citecoach/features/thinkly/study_material.dart';
import 'package:citecoach/features/thinkly/instant.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:citecoach/features/chat/data/llm_service.dart';
import 'package:citecoach/features/setup/data/setup_repository.dart';
import 'package:citecoach/features/setup/domain/setup_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

const pairs='Q: Name the planet we live on.\nA: Earth\nQ: Which planet is red?\nA: Mars\nQ: Our star?\nA: Sun';
class Setup implements SetupRepository{
 @override SetupState loadSetupState()=>SetupState.completed();
 @override dynamic noSuchMethod(Invocation i)=>super.noSuchMethod(i);
}
class Fake extends LlmService{
 int calls=0;
 @override Future<GenerationResult> askResult(String question,{StreamCallback? onToken,bool quick=false})async{
  calls++; return const GenerationResult(response:pairs,citations:[]);
 }
}
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 setUp(()async{SharedPreferences.setMockInitialValues({});Plan.init(await SharedPreferences.getInstance());});
 test('Exact simple arithmetic avoids model generation',(){
 expect(instantAnswer('What is 92 x 7?'),'644');
 expect(instantAnswer('3/0'),contains('undefined'));
 expect(instantAnswer('explain 2+3'),isNull);
 expect(instantAnswer('3+4*5'),isNull);
 });
 test('Parse labelled items and ignore incomplete or repeated answers',(){
 expect(studyPairs('$pairs\n$pairs\nQ: broken'),hasLength(3));
 expect(studyPairs('Question 1: Capital? | Answer: Rome').single.answer,'Rome');
 });
 test('Review saved mistakes without generating new questions',()async{
 final l=Lesson('Science','P3',studyPairs(pairs))..cursor=2..missed=[0];
 expect(await saveLesson(l),true);
 final saved=savedLessons().single;
 expect(saved.cursor,2);
 saved.reset(retry:true);expect(saved.order,[0]);
 await saveLesson(saved,remove:true);expect(savedLessons(),isEmpty);
 });
 test('PDF test excludes answers while its separate key includes them',()async{
 for(final key in [false,true]){
 final doc=PdfDocument(inputBytes:await studyPdf(studyPairs(pairs),'Solar system','P3',key));
 final text=PdfTextExtractor(doc).extractText();
 expect(text.contains('Earth'),key);
 expect(text.contains('planet'),!key);
 doc.dispose();
 }
 });
 testWidgets('Changing between quiz, cards and test uses one generation',(t)async{
 final fake=Fake();
 await t.pumpWidget(ProviderScope(overrides:[llmServiceProvider.overrideWithValue(fake),setupRepositoryProvider.overrideWithValue(Setup())],child:const MaterialApp(home:StudyBuilder(Activity.quiz))));
 Future<void> tap(String label)async{
 await t.ensureVisible(find.text(label));await t.pumpAndSettle();await t.tap(find.text(label));await t.pumpAndSettle();
 }
 await t.enterText(find.byType(TextField).first,'Solar system');
 await tap('Start quiz');
 await tap('Reveal answer');expect(find.text('Earth'),findsOneWidget);
 await tap('Review again');await tap('Cards');await tap('Flip card');expect(find.text('Mars'),findsOneWidget);
 await tap('Test');expect(find.text('Share answer key PDF'),findsOneWidget);
 expect(fake.calls,1);expect(t.takeException(),isNull);
 });
}
