import 'package:flutter_test/flutter_test.dart';
import 'package:pocketstrike/features/agent/data/extra_agent_tools.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ExtraAgentTools includes web_search and excludes generate_image', () {
    final tools = ExtraAgentTools.all();
    final webTool = tools.where((t) => t.name == 'web_search').firstOrNull;
    final imageTool = tools.where((t) => t.name == 'generate_image').firstOrNull;

    expect(webTool, isNotNull);
    expect(webTool!.inputSchema['properties'], contains('query'));
    expect(imageTool, isNull);
  });
}
