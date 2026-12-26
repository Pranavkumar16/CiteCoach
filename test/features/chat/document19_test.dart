import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:citecoach/features/chat/data/chat_repository.dart';
import 'package:citecoach/features/chat/data/llm_service.dart';
import 'package:citecoach/features/chat/data/rag_service.dart';
import 'package:citecoach/features/chat/domain/chat_message.dart';
import 'package:citecoach/features/chat/providers/chat_provider.dart';
import 'package:citecoach/features/processing/data/bm25_service.dart';
import 'package:citecoach/core/database/tables/question_cache_table.dart';

class Store extends ChatRepository {
  Store() : super(null);
  final reads = <String>[], writes = <String>[];
  @override
  Future<ChatMessage?> saveMessage(ChatMessage m) async => m;
  @override
  Future<QuestionCacheRecord?> getCachedAnswer(int id, String q) async {
    reads.add(q);
    return null;
  }

  @override
  Future<bool> cacheAnswer(
      {required int documentId,
      required String question,
      required String answer,
      required String context,
      required List<Map<String, dynamic>> citations}) async {
    writes.add(question);
    return true;
  }
}

class Model extends LlmService {
  @override
  bool get isModelLoaded => true;
  final evidence = <RetrievalResult>[];
  @override
  Future<GenerationResult> generate(
      {required String query,
      required RetrievalResult retrievalResult,
      List<ChatMessage> conversationHistory = const [],
      StreamCallback? onToken}) async {
    evidence.add(retrievalResult);
    onToken?.call('First');
    onToken?.call(' word');
    return GenerationResult(
        response:
            'First word [Page ${retrievalResult.citations.first.pageNumber}]',
        citations: retrievalResult.citations);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  test(
      'Distinct questions retain non-Latin characters and meaningful punctuation',
      () {
    expect(QuestionCacheTable.normalizeQuestion('నీరు?'), 'నీరు');
    expect(QuestionCacheTable.normalizeQuestion('3.5?'),
        isNot(QuestionCacheTable.normalizeQuestion('35?')));
    expect(RagService.isFollowUp('Explain simply'), isTrue);
  });
  late Database db;
  late RagService rag;
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute(
        'CREATE TABLE document_chunks (id INTEGER PRIMARY KEY,document_id INTEGER,chunk_text TEXT,page_number INTEGER,chunk_index INTEGER)');
    await db.execute(
        'CREATE TABLE document_pages (document_id INTEGER,page_number INTEGER,page_text TEXT)');
    final batch = db.batch();
    for (int i = 1; i <= 100; i++) {
      final s = i == 98
          ? 'Cancellation requests must be in writing.'
          : i == 55
              ? 'Refund within ten days.'
              : 'General information section $i.';
      batch.rawInsert(
          'INSERT INTO document_chunks VALUES(?,?,?,?,?)', [i, 1, s, i, i]);
      batch.rawInsert('INSERT INTO document_pages VALUES(?,?,?)', [
        1,
        i,
        i == 99 ? '${"x" * 5800}\nDelivery   date: 12 May' : 'Delivery notes $s'
      ]);
    }
    batch.rawInsert('INSERT INTO document_chunks VALUES(101,2,?,1,0)',
        ['Refund in two days.']);
    await batch.commit(noResult: true);
    rag = RagService(db, BM25Service());
  });
  tearDown(() async => db.close());
  test('Complete labelled lines after page 12 and character 5500, no model',
      () async {
    final model = Model();
    final chat =
        ChatNotifier(repository: Store(), ragService: rag, llmService: model);
    await chat.initialize(1);
    await chat.sendMessage('What is the delivery date?');
    expect(chat.state.messages.last.content, contains('12 May [Page 99]'));
    expect(chat.state.messages.last.citations.single.pageNumber, 99);
    expect(model.evidence, isEmpty);
    expect(await rag.lookup(2, 'Delivery date?'), isNull);
    chat.dispose();
  });
  test(
      'Overlapping requests share one index and cached excerpts stay document specific',
      () async {
    final start = rag.prepare(1);
    final a = await rag.retrieveForChat(1, 'termination');
    await start;
    expect(a.citations.first.pageNumber, 98);
    expect(identical(a, await rag.retrieveForChat(1, 'termination')), isTrue);
    expect((await rag.retrieveForChat(2, 'termination')).isSuccess, isFalse);
    await db.rawUpdate(
        "UPDATE document_chunks SET chunk_text='Updated cancellation policy' WHERE id=98");
    rag.invalidateIndex(1);
    expect((await rag.retrieveForChat(1, 'termination')).context,
        contains('Updated'));
  });
  test(
      'Why follows current evidence, skips generic cache and streams first word',
      () async {
    final model = Model(), repo = Store();
    final chat =
        ChatNotifier(repository: repo, ragService: rag, llmService: model);
    await chat.initialize(1);
    final parts = <String>[];
    chat.addListener((state) {
      if (state.streamingContent.isNotEmpty) parts.add(state.streamingContent);
    });
    for (final q in ['Cancellation', 'Why?', 'Refund', 'Why?']) {
      await chat.sendMessage(q);
    }
    expect(parts, contains('First'));
    expect(model.evidence.map((e) => e.citations.first.pageNumber),
        [98, 98, 55, 55]);
    expect(repo.reads, ['Cancellation', 'Refund']);
    expect(repo.writes, repo.reads);
    await chat.initialize(2);
    await chat.sendMessage('Why?');
    expect(model.evidence.length, 4);
    chat.dispose();
  });
  test(
      'Chat fallback never leaks into literal retrieval or beats exact evidence',
      () async {
    expect(
        (await rag.retrieveForChat(1, 'termination'))
            .citations
            .first
            .pageNumber,
        98);
    expect((await rag.retrieve(1, 'termination')).context, isEmpty);
    await db.rawUpdate(
        "UPDATE document_chunks SET chunk_text='Termination terms' WHERE id=5");
    rag.invalidateIndex(1);
    final exact = await rag.retrieveForChat(1, 'termination');
    expect(exact.citations.single.pageNumber, 5);
  });
  test('An open chat respects document reprocessing on follow-up', () async {
    final model = Model();
    final chat =
        ChatNotifier(repository: Store(), ragService: rag, llmService: model);
    await chat.initialize(1);
    await chat.sendMessage('Refund');
    await db.rawUpdate(
        "UPDATE document_chunks SET chunk_text='Refund in one day' WHERE id=55");
    rag.invalidateIndex(1);
    await chat.sendMessage('Why?');
    expect(model.evidence.last.context, contains('one day'));
    chat.dispose();
  });
  test('Grounded prompts keep an identical evidence prefix on follow-up', () {
    final l = Model();
    String build(String query, List<ChatMessage> history) =>
        l.buildGroundedPrompt(
            query: query,
            context: '[Page 8] Rain.',
            citations: [],
            history: history);
    final a = build('Weather?', []);
    final b =
        build('Why?', [ChatMessage.user(documentId: 1, content: 'Weather?')]);
    expect(b, startsWith(a.split('Question:').first));
    expect(b, contains('Previous conversation'));
  });
  test('Unicode indexing and bounded candidate lists for 1000 chunks', () {
    final engine = BM25Service();
    final index = engine.buildIndex(List.generate(
        1000,
        (i) => IndexableChunk(
            id: i,
            text: i == 920 ? 'पानी నీరు refund' : 'Chapter $i',
            pageNumber: i ~/ 10 + 1,
            chunkIndex: i)));
    expect(index.postings!['refund'], [920]);
    expect(engine.search(index, 'reimbursement'), isEmpty);
    for (final q in ['నీరు', 'पानी', engine.alternatives('reimbursement')]) {
      expect(engine.search(index, q).single.chunk.pageNumber, 93);
    }
  });
}
