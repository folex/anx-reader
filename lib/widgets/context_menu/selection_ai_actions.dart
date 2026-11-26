import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/providers/ai_history.dart';
import 'package:anx_reader/providers/user_prompts.dart';
import 'package:anx_reader/service/ai/ai_history.dart';
import 'package:anx_reader/service/chatgpt/chatgpt_plan.dart';
import 'package:anx_reader/widgets/icon_and_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:langchain_core/chat_models.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

const _etymology =
    'Give the etymology of the selected word. If several words are selected, '
    'give a brief etymology for each word. Identify inflected forms by their '
    'lemma and flag uncertain origins.';
const _useInContext =
    'Explain how the selected word or expression is used in the supplied '
    'sentence(s). Explain its meaning here, the relevant construction or '
    'collocation, and how I could use it in a similar sentence. If the sentence '
    'is missing, say so. Avoid plot spoilers.';

String selectionQuestion(
    String instruction, String selection, String? excerpt) {
  final context = excerpt?.trim() ?? '';
  return [
    instruction.trim(),
    'Selected text: ${selection.trim()}',
    if (context.isNotEmpty && context != selection.trim())
      'Sentence context: $context',
  ].join('\n\n');
}

class SelectionAiActions extends ConsumerWidget {
  const SelectionAiActions({
    super.key,
    required this.onRun,
    required this.onEditorOpen,
  });

  final ValueChanged<String> onRun;
  final ValueChanged<bool> onEditorOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prompts = ref.watch(userPromptsProvider).where((p) => p.enabled);
    final menu = MenuController();
    MenuItemButton action(String title, String prompt, IconData icon) =>
        MenuItemButton(
          leadingIcon: Icon(icon),
          onPressed: () => onRun(prompt),
          child: Text(title),
        );
    return MenuAnchor(
      controller: menu,
      style:
          const MenuStyle(maximumSize: WidgetStatePropertyAll(Size(300, 360))),
      menuChildren: [
        PointerInterceptor(
          child: action('Etymology', _etymology, Icons.history_edu_outlined),
        ),
        PointerInterceptor(
          child: action('Use in context', _useInContext, Icons.format_quote),
        ),
        for (final prompt in prompts)
          PointerInterceptor(
            child: action(prompt.name, prompt.content, Icons.bolt_outlined),
          ),
        PointerInterceptor(
          child: MenuItemButton(
            leadingIcon: const Icon(Icons.add),
            child: const Text('New prompt'),
            onPressed: () async {
              onEditorOpen(true);
              try {
                final result = await showDialog<(String, String)>(
                  context: context,
                  builder: (_) => const _PromptEditor(),
                );
                if (result != null && context.mounted) {
                  ref.read(userPromptsProvider.notifier).addPrompt(
                        name: result.$1,
                        content: result.$2,
                      );
                }
              } finally {
                if (context.mounted) onEditorOpen(false);
              }
            },
          ),
        ),
      ],
      builder: (_, controller, __) => IconAndText(
        compact: true,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(Icons.account_tree_outlined),
        text: 'Actions',
      ),
    );
  }
}

class _PromptEditor extends ConsumerStatefulWidget {
  const _PromptEditor();

  @override
  ConsumerState<_PromptEditor> createState() => _PromptEditorState();
}

class _PromptEditorState extends ConsumerState<_PromptEditor> {
  final _name = TextEditingController();
  final _prompt = TextEditingController();
  late final Future<void> _accountReady = ChatGptPlan.instance.initialize();

  List<String> _suggestions(List<AiChatHistoryEntry> history) {
    final plan = ChatGptPlan.instance;
    final accountId = plan.active?.id;
    if (plan.enabled && accountId == null) return [];
    final prefix = 'chatgpt:$accountId:book:';
    final service = Prefs().selectedAiService;
    final entries = history.where((entry) => plan.enabled
        ? entry.id.startsWith(prefix)
        : entry.serviceId == service);
    final repeated = <String, (String, int)>{};
    for (final entry in entries) {
      for (final message in entry.messages.whereType<HumanChatMessage>()) {
        final content =
            message.contentAsString.split('\n\nSelected text: ').first.trim();
        if (content.length < 8 || content.length > 280) continue;
        final key = content.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        if (key == _etymology.toLowerCase() ||
            key == _useInContext.toLowerCase()) {
          continue;
        }
        repeated[key] = (content, (repeated[key]?.$2 ?? 0) + 1);
      }
    }
    final ranked = repeated.values.where((item) => item.$2 > 1).toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return ranked.take(5).map((item) => item.$1).toList();
  }

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(aiHistoryProvider).asData?.value ?? [];
    return PointerInterceptor(
      child: AlertDialog(
        title: const Text('New prompt'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _prompt,
              decoration: const InputDecoration(labelText: 'Instructions'),
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              minLines: 2,
              maxLines: 5,
              onChanged: (_) => setState(() {}),
            ),
            FutureBuilder<void>(
              future: _accountReady,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done ||
                    snapshot.hasError) {
                  return const SizedBox.shrink();
                }
                final suggestions = _suggestions(history);
                if (suggestions.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    const Text('Repeated in your chats'),
                    for (final suggestion in suggestions)
                      TextButton(
                        onPressed: () =>
                            setState(() => _prompt.text = suggestion),
                        child: Text(suggestion,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _name.text.trim().isEmpty || _prompt.text.trim().isEmpty
                ? null
                : () => Navigator.pop(
                    context, (_name.text.trim(), _prompt.text.trim())),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
