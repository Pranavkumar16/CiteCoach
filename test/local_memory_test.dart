import 'package:citecoach/features/thinkly/memory.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
void main(){
  setUp(()async{
    SharedPreferences.setMockInitialValues({'previewAccess':true,'ask.style':'Brief'});
    Plan.init(await SharedPreferences.getInstance());
  });
  test('Memory requires an explicit save and survives reload',()async{
    expect(LocalMemory.prompt,isEmpty);
    await LocalMemory.save('  I study history  ');
    await Plan.prefs.reload();
    expect(LocalMemory.prompt,contains('I study history'));
    await LocalMemory.save(' ');
    expect(LocalMemory.prompt,isEmpty);
    expect(Plan.prefs.getString('ask.style'),'Brief');
  });
  test('Memory bounds whole graphemes',(){
    expect(LocalMemory.limit('🌱'*201),'🌱'*200);
  });
  test('Release ignores preview credentials',(){expect(Plan.pro,isFalse);});
}
