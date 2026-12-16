import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/features/chat/data/quick_answer.dart';

void main() {
  const menu = {
    1: 'Delivery menu\nVeg soup 4.50\nNon-veg noodles 9.90\nVegetarian rice 8.50\nVeg soup 4.50',
    2: 'Vegetarian dumplings 5.50\nNON VEG soup\nChicken and veg soup'
  };
  test('Menu overview uses source pages', () {
    final a = QuickAnswer.find('What is this document about?', menu)!;
    expect(a.text, contains('food menu'));
    expect(a.text, contains('[Page 1]'));
    expect(
        QuickAnswer.find('What is this document about?',
            {1: 'A history of international trade'}),
        isNull);
  });
  test('Menu lookup quotes labelled lines only', () {
    final a = QuickAnswer.find('Veg option', menu)!;
    expect(a.text, contains('Vegetarian dumplings 5.50 [Page 2]'));
    expect(a.text, isNot(contains('Chicken')));
    expect(a.text, isNot(contains('noodles')));
    expect(RegExp('Veg soup').allMatches(a.text).length, 1);
    expect(
        QuickAnswer.find(
            'Veg option', {1: 'Menu\nNon Veg dumplings\nNon-vegetarian rice'}),
        isNull);
    expect(QuickAnswer.find('What is the cheapest veg option?', menu), isNull);
  });
}
