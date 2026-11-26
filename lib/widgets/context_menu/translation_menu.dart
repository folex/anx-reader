import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/enums/lang_list.dart';
import 'package:anx_reader/service/translate/index.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

class TranslationMenu extends StatefulWidget {
  const TranslationMenu({
    super.key,
    required this.content,
    required this.decoration,
    required this.axis,
    this.contextText,
    this.onAsk,
    this.onCompose,
  });
  final String content;
  final BoxDecoration decoration;
  final Axis axis;
  final String? contextText;
  final Future<String> Function(String, ValueChanged<String>)? onAsk;
  final ValueChanged<bool>? onCompose;

  @override
  State<TranslationMenu> createState() => _TranslationMenuState();
}

class _TranslationMenuState extends State<TranslationMenu> {
  final _question = TextEditingController();
  final _composerKey = GlobalKey();
  bool _composing = false;
  bool _busy = false;
  String? _asked;
  String? _answer;
  String? _error;

  Future<void> _send() async {
    final question = _question.text.trim();
    if (question.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _asked = question;
      _answer = null;
      _error = null;
    });
    _question.clear();
    FocusScope.of(context).unfocus();
    try {
      final reply = await widget.onAsk!(question, (text) {
        if (mounted) setState(() => _answer = text);
      });
      if (mounted) setState(() => _answer = reply);
    } catch (error) {
      if (!mounted) return;
      if (_question.text.isEmpty) _question.text = question;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Widget _langPicker(bool isFrom) {
    final MenuController menuController = MenuController();

    return PointerInterceptor(
      child: MenuAnchor(
        style: MenuStyle(
          backgroundColor: WidgetStateProperty.all(
            Theme.of(context).colorScheme.secondaryContainer,
          ),
          maximumSize: WidgetStateProperty.all(const Size(300, 300)),
        ),
        controller: menuController,
        menuChildren: [
          for (var lang in LangListEnum.values)
            PointerInterceptor(
              child: MenuItemButton(
                onPressed: () {
                  setState(() {
                    if (isFrom) {
                      Prefs().translateFrom = lang;
                    } else {
                      Prefs().translateTo = lang;
                    }
                  });
                },
                child: Text(lang.getNative(context)),
              ),
            ),
        ],
        builder: (context, controller, child) {
          return TextButton(
            onPressed: controller.isOpen ? controller.close : controller.open,
            child: Text(
              isFrom
                  ? Prefs().translateFrom.getNative(context)
                  : Prefs().translateTo.getNative(context),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = Prefs();
    final service = prefs.translateService;
    final vertical = widget.axis == Axis.vertical;
    return Container(
      width: vertical ? 220 : double.infinity,
      constraints: BoxConstraints(
        maxHeight: service.isWebView || _composing ? 440 : 260,
      ),
      decoration: widget.decoration,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _langPicker(true),
                const Icon(Icons.arrow_forward, size: 16),
                _langPicker(false),
              ],
            ),
            KeyedSubtree(
              key: ValueKey((
                service,
                prefs.translateFrom,
                prefs.translateTo,
                widget.content,
                widget.contextText,
              )),
              child: translateText(
                widget.content,
                service: service,
                contextText: widget.contextText,
              ),
            ),
            if (_asked != null) ...[
              const Divider(),
              Text(_asked!, style: Theme.of(context).textTheme.labelLarge),
              if (_answer case final answer?) Text(answer),
              if (_busy) const LinearProgressIndicator(),
              if (_error case final error?)
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (widget.onAsk != null)
              if (_composing)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                    key: _composerKey,
                    controller: _question,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 4,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Ask about this…',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: 'Send',
                        onPressed: _busy ? null : _send,
                        icon: const Icon(Icons.arrow_upward, size: 18),
                      ),
                    ),
                  ),
                )
              else
                TextButton.icon(
                  style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                  label: const Text('Ask AI'),
                  onPressed: () {
                    widget.onCompose?.call(true);
                    setState(() => _composing = true);
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      final fieldContext = _composerKey.currentContext;
                      if (fieldContext != null) {
                        Scrollable.ensureVisible(fieldContext,
                            alignment: 1,
                            duration: const Duration(milliseconds: 150));
                      }
                    });
                  },
                ),
          ],
        ),
      ),
    );
  }
}
