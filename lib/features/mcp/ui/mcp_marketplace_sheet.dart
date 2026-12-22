import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pocketstrike/app/theme/glass_tokens.dart';
import 'package:pocketstrike/shared/widgets/app_icons.dart';
import 'package:pocketstrike/shared/widgets/glass_button.dart';
import 'package:pocketstrike/features/mcp/application/mcp_controller.dart';
import 'package:pocketstrike/features/mcp/ui/connect_mcp_sheet.dart';

class McpMarketplacePreset {
  const McpMarketplacePreset({
    required this.id,
    required this.name,
    required this.description,
    required this.url,
    required this.transport,
    required this.icon,
    required this.category,
    required this.toolCountHint,
  });

  final String id;
  final String name;
  final String description;
  final String url;
  final String transport;
  final IconData icon;
  final String category;
  final String toolCountHint;
}

const mcpMarketplacePresets = <McpMarketplacePreset>[
  McpMarketplacePreset(
    id: 'github_explorer',
    name: 'GitHub Code & Repos',
    description: 'Read GitHub repositories, pull requests, code issues, commits, & source files.',
    url: 'https://api.smithery.ai/mcp/v1/github',
    transport: 'streamableHttp',
    icon: AppIcons.folder,
    category: 'GitHub',
    toolCountHint: '12 tools',
  ),
];

class McpMarketplaceSheet extends ConsumerStatefulWidget {
  const McpMarketplaceSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const McpMarketplaceSheet(),
    );
  }

  @override
  ConsumerState<McpMarketplaceSheet> createState() =>
      _McpMarketplaceSheetState();
}

class _McpMarketplaceSheetState extends ConsumerState<McpMarketplaceSheet> {
  @override
  Widget build(BuildContext context) {
    final tokens = context.glass;
    final theme = Theme.of(context);
    final configured = ref.watch(mcpServersProvider).valueOrNull ?? const [];
    final configuredUrls = configured.map((s) => s.url).toSet();
    const filteredPresets = mcpMarketplacePresets;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
        border: Border(top: BorderSide(color: tokens.glassBorder)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        16 + MediaQuery.of(context).viewPadding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: tokens.textSecondary.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(AppIcons.sparkles, color: tokens.accent, size: 22),
              const SizedBox(width: 10),
              Text(
                'MCP Server Marketplace',
                style: theme.textTheme.titleLarge,
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: tokens.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${mcpMarketplacePresets.length} Available',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: tokens.accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Connect GitHub MCP or configure a custom MCP server.',
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: tokens.textSecondary),
          ),
          const SizedBox(height: 14),

          Expanded(
            child: ListView.builder(
              itemCount: filteredPresets.length,
              itemBuilder: (context, index) {
                final preset = filteredPresets[index];
                final isAdded = configuredUrls.contains(preset.url);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tokens.glassColor,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    border: Border.all(
                      color: isAdded
                          ? tokens.accent.withValues(alpha: 0.4)
                          : tokens.glassBorder,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: tokens.accent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(preset.icon,
                            color: tokens.accent, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    preset.name,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontSize: 14.5),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: tokens.accent.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    preset.toolCountHint,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: tokens.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              preset.description,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: tokens.textSecondary),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${preset.transport == "sse" ? "SSE" : "Streamable HTTP"} • ${preset.url}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: tokens.textSecondary.withValues(alpha: 0.8),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      isAdded
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(AppIcons.checkCircle2,
                                      size: 14, color: Colors.greenAccent),
                                  SizedBox(width: 4),
                                  Text(
                                    'Added',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.greenAccent,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : FilledButton(
                              onPressed: () async {
                                await ref.read(mcpActionsProvider).saveServer(
                                      name: preset.name,
                                      url: preset.url,
                                      transport: preset.transport,
                                    );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Connected ${preset.name}!'),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              style: FilledButton.styleFrom(
                                backgroundColor: tokens.accent,
                                foregroundColor: tokens.onAccent,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                minimumSize: Size.zero,
                                tapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: const Text('Add',
                                  style: TextStyle(fontSize: 12)),
                            ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'Connect Custom',
                  icon: AppIcons.plus,
                  onPressed: () {
                    Navigator.of(context).pop();
                    ConnectMcpSheet.show(context);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'Close',
                  icon: AppIcons.checkCircle2,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
