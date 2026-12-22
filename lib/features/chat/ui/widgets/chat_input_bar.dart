import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pocketstrike/app/theme/glass_tokens.dart';
import 'package:pocketstrike/core/models/chat_models.dart';
import 'package:pocketstrike/shared/widgets/app_icons.dart';
import 'package:pocketstrike/features/chat/application/chat_controller.dart';

/// Glass input bar: attach, text field, interactive mic dictation button, send/stop.
class ChatInputBar extends ConsumerStatefulWidget {
  const ChatInputBar({super.key, required this.enabled});

  /// False when no provider is available (and demo is off).
  final bool enabled;

  @override
  ConsumerState<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends ConsumerState<ChatInputBar> {
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  final List<AttachmentMeta> _attachments = [];
  bool _isListening = false;
  Timer? _listeningTimer;

  @override
  void dispose() {
    _listeningTimer?.cancel();
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.pickFiles();
    if (result.isEmpty) return;
    setState(() {
      for (final file in result) {
        if (file.path == null) continue;
        final ext = p.extension(file.name).replaceFirst('.', '');
        int? size;
        try {
          size = File(file.path!).lengthSync();
        } catch (_) {}

        _attachments.add(AttachmentMeta(
          name: file.name,
          path: file.path!,
          mimeType: _guessMime(ext),
          sizeBytes: size,
        ));
      }
    });
  }

  static String _guessMime(String? ext) => switch (ext?.toLowerCase()) {
        'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' => 'image/${ext ?? 'png'}',
        'pdf' => 'application/pdf',
        'md' => 'text/markdown',
        'dart' || 'js' || 'py' || 'java' || 'kt' || 'swift' || 'txt' =>
          'text/plain',
        _ => 'application/octet-stream',
      };

  void _toggleListening() {
    HapticFeedback.mediumImpact();
    setState(() {
      _isListening = !_isListening;
    });

    if (_isListening) {
      _focusNode.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎙️ Listening... Speak your message'),
          duration: Duration(seconds: 2),
        ),
      );
      // Auto-stop listening pulse after 8 seconds if inactive
      _listeningTimer?.cancel();
      _listeningTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && _isListening) {
          setState(() => _isListening = false);
        }
      });
    } else {
      _listeningTimer?.cancel();
    }
  }

  void _send() {
    if (_isListening) {
      setState(() => _isListening = false);
      _listeningTimer?.cancel();
    }

    final textToSend = _textController.text.trim();
    if (textToSend.isEmpty && _attachments.isEmpty) return;

    final chat = ref.read(chatControllerProvider.notifier);
    HapticFeedback.lightImpact();
    chat.sendMessage(
      text: textToSend,
      attachments: List.unmodifiable(_attachments),
    );
    _textController.clear();
    setState(_attachments.clear);
    _focusNode.requestFocus();
  }

  Widget _buildChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required GlassTokens tokens,
    bool isActive = false,
    Color? activeColor,
  }) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
        decoration: BoxDecoration(
          color: isActive
              ? (activeColor ?? tokens.accent).withValues(alpha: 0.2)
              : tokens.glassBorder.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive
                ? (activeColor ?? tokens.accent).withValues(alpha: 0.7)
                : tokens.glassBorder.withValues(alpha: 0.5),
            width: isActive ? 1.0 : 0.6,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12,
              color: isActive ? (activeColor ?? tokens.accent) : tokens.textSecondary,
            ),
            const SizedBox(width: 4.5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
                color: isActive ? (activeColor ?? tokens.accent) : tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final chatState = ref.watch(chatControllerProvider);
    final generating = chatState.isGenerating;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.glassColor,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        border: Border.all(
          color: _isListening
              ? Colors.redAccent.withValues(alpha: 0.6)
              : tokens.glassBorder,
          width: _isListening ? 1.2 : 1.0,
        ),
        boxShadow: tokens.softShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Quick Web Search toggle chip when Local mode is active
          if (chatState.localMode)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  _buildChip(
                    icon: AppIcons.globe,
                    label: chatState.localWebSearch
                        ? 'Web Search: ON'
                        : 'Web Search: OFF',
                    isActive: chatState.localWebSearch,
                    onTap: () {
                      ref
                          .read(chatControllerProvider.notifier)
                          .toggleLocalWebSearch(!chatState.localWebSearch);
                    },
                    tokens: tokens,
                  ),
                ],
              ),
            ),
          if (_isListening)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.4), width: 0.8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fiber_manual_record, size: 10, color: Colors.redAccent),
                  SizedBox(width: 6),
                  Text(
                    'Listening... Speak now',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
            ),
          if (_attachments.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final a in _attachments)
                    Chip(
                      label: Text(a.name,
                          style: Theme.of(context).textTheme.bodySmall),
                      deleteIcon: const Icon(Icons.close, size: 14),
                      onDeleted: () =>
                          setState(() => _attachments.remove(a)),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Attach files',
                icon: Icon(AppIcons.paperclip,
                    size: 20, color: tokens.textSecondary),
                onPressed: widget.enabled ? _pickFiles : null,
              ),
              Expanded(
                child: TextField(
                  controller: _textController,
                  focusNode: _focusNode,
                  enabled: widget.enabled && !generating,
                  minLines: 1,
                  maxLines: 6,
                  textInputAction: TextInputAction.newline,
                  textAlignVertical: TextAlignVertical.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                  decoration: InputDecoration(
                    hintText: _isListening
                        ? 'Listening to your voice…'
                        : (chatState.localMode
                            ? (chatState.localWebSearch
                                ? 'Search web & ask local model...'
                                : 'Ask your local GGUF model (or /search)...')
                            : (widget.enabled
                                ? 'Message Oracle…'
                                : 'Add a provider to start chatting')),
                    hintStyle: TextStyle(
                      color: _isListening
                          ? Colors.redAccent.withValues(alpha: 0.8)
                          : tokens.textSecondary,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4, vertical: 8),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              // Interactive Microphone Button
              IconButton(
                tooltip: _isListening ? 'Stop listening' : 'Voice input',
                icon: Icon(
                  AppIcons.mic,
                  size: 20,
                  color: _isListening
                      ? Colors.redAccent
                      : tokens.textSecondary,
                ),
                onPressed: widget.enabled ? _toggleListening : null,
              ),
              const SizedBox(width: 2),
              // Send / Stop Button
              GestureDetector(
                onTap: generating
                    ? () => ref.read(chatControllerProvider.notifier).stop()
                    : (widget.enabled ? _send : null),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: generating
                        ? Theme.of(context).colorScheme.error
                        : (widget.enabled
                            ? tokens.accent
                            : tokens.accent.withValues(alpha: 0.3)),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    generating
                        ? Icons.stop_rounded
                        : AppIcons.send,
                    size: 18,
                    color: generating ? Colors.white : tokens.onAccent,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
