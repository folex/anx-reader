import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/providers/ai_history.dart';
import 'package:anx_reader/service/ai/ai_history.dart';
import 'package:anx_reader/widgets/context_menu/selection_ai_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:langchain_core/chat_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestHistory extends AiHistoryNotifier {
  void seed() {
    state = AsyncData([
      AiChatHistoryEntry(
        id: 'conversation',
        serviceId: Prefs().selectedAiService,
        model: 'test',
        createdAt: 1,
        updatedAt: 1,
        messages: [
          ChatMessage.humanText('Give two synonyms.'),
          ChatMessage.humanText('Give TWO synonyms.'),
          ChatMessage.humanText('One-off request.'),
        ],
        completed: true,
      ),
    ]);
  }
}

void main() {
  testWidgets('selection actions run built-ins and persist a custom prompt',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await Prefs().initPrefs();
    final instructions = <String>[];
    final history = _TestHistory();
    await tester.pumpWidget(ProviderScope(
      overrides: [aiHistoryProvider.overrideWith((_) => history)],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: SelectionAiActions(
              onRun: instructions.add,
              onEditorOpen: (_) {},
            ),
          ),
        ),
      ),
    ));

    Future<void> choose(String action) async {
      await tester.tap(find.text('Actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await choose('Etymology');
    await choose('Use in context');
    expect(instructions.first, contains('brief etymology for each word'));
    expect(instructions.last, contains('used in the supplied sentence(s)'));

    await choose('New prompt');
    history.seed();
    await tester.pump();
    expect(find.text('Repeated in your chats'), findsOneWidget);
    expect(find.text('One-off request.'), findsNothing);
    await tester.tap(find.text('Give TWO synonyms.'));
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      'Give TWO synonyms.',
    );
    await tester.enterText(find.byType(TextField).at(0), 'Find synonyms');
    await tester.enterText(find.byType(TextField).at(1), 'Give two synonyms.');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await choose('Find synonyms');
    expect(instructions.last, 'Give two synonyms.');
    expect(Prefs().userPrompts.single.name, 'Find synonyms');
  });

  test('selection questions include the complete sentence when present', () {
    expect(
      selectionQuestion('Explain this.', 'vino', 'Se le vino encima.'),
      'Explain this.\n\nSelected text: vino\n\nSentence context: Se le vino encima.',
    );
    expect(selectionQuestion('Explain this.', 'vino', 'vino'),
        'Explain this.\n\nSelected text: vino');
  });
}
