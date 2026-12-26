import 'package:citecoach/features/thinkly/web_context.dart';
import 'package:citecoach/features/thinkly/web_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Location, purity, weight and new topic', () {
    final state = WebContext();
    final us =
        GoldRequest.parse(state.resolve('What is the current gold price?'))!;
    expect(us.code, 'USD');
    final sg = state.resolve('in Singapore');
    expect(sg, 'What is the current gold price in Singapore');
    expect(GoldRequest.parse(sg)!.code, 'SGD');
    state.resolve('22K');
    final weight = state.resolve('for 10 grams');
    expect(weight, contains('Singapore 22K for 10 grams'));
    expect(GoldRequest.parse(state.resolve('what about India?'))!.code, 'INR');
    expect(state.resolve('Who wrote Hamlet?'), 'Who wrote Hamlet?');
    state.clear();
    expect(state.resolve('in Singapore'), 'in Singapore');
  });
  test('Retains non-gold question and replaces changed location', () {
    final state = WebContext();
    state.resolve('weather in India');
    expect(state.resolve('in Singapore?'), 'weather in Singapore');
    expect(state.resolve('tomorrow'), 'weather in Singapore tomorrow');
  });
  test('Dated local spot rates, no stale, future or mismatched currency', () {
    final sg = GoldRequest.parse('gold price in Singapore')!;
    const sample =
        'Last Update: Saturday 26 December 2026, 03:41 am, GMT 4,722.67 Singapore Dollar/Ounce';
    final p = WebPage(sg.uri, 'Gold', sample);
    final now = DateTime.utc(2026, 12, 26, 5);
    final value = sg.format(p, now)!;
    expect(value, contains('SGD 151.84 for 1 g'));
    expect(value, contains('11:41 SGT'));
    expect(sg.format(p, now.add(const Duration(days: 1))), isNull);
    expect(sg.format(p, now.subtract(const Duration(hours: 5))), isNull);
    expect(
        sg.format(
            WebPage(sg.uri, '',
                sample.replaceAll('Singapore Dollar', 'U.S. Dollar')),
            now),
        isNull);
    expect(sg.format(WebPage(sg.uri, '', 'No data'), now), isNull);
    expect(GoldRequest.parse('why did gold prices rise in Singapore?'), isNull);
  });
}
