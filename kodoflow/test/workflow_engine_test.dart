import 'package:flutter_test/flutter_test.dart';
import 'package:kodoflow/engine/workflow_engine.dart';
import 'package:kodoflow/models/workflow.dart';
import 'package:kodoflow/plugins/plugin_registry.dart';

void main() {
  test('variable and repeat actions execute', () async {
    final engine = WorkflowEngine();
    final workflow = Workflow(
      id: 'test',
      name: 'Test',
      steps: [
        WorkflowStep(
          id: '1',
          type: 'set_variable',
          config: {'name': 'name', 'value': 'Kodo'},
        ),
        WorkflowStep(
          id: '2',
          type: 'repeat',
          config: {'count': 3},
          children: [
            WorkflowStep(
              id: '3',
              type: 'log',
              config: {'message': 'Hello {{name}}'},
            ),
          ],
        ),
      ],
    );

    final record = await engine.execute(workflow);
    expect(record.success, isTrue);
    expect(engine.variables['name'], 'Kodo');
    expect(record.logs.where((line) => line == 'Hello Kodo'), hasLength(3));
  });

  test('if branch evaluates equality', () async {
    final engine = WorkflowEngine();
    final workflow = Workflow(
      id: 'if-test',
      name: 'If Test',
      steps: [
        WorkflowStep(
          id: '1',
          type: 'set_variable',
          config: {'name': 'answer', 'value': 'yes'},
        ),
        WorkflowStep(
          id: '2',
          type: 'if',
          config: {'left': '{{answer}}', 'operator': 'equals', 'right': 'yes'},
          children: [
            WorkflowStep(
              id: '3',
              type: 'log',
              config: {'branch': 'then', 'message': 'matched'},
            ),
            WorkflowStep(
              id: '4',
              type: 'log',
              config: {'branch': 'else', 'message': 'not matched'},
            ),
          ],
        ),
      ],
    );

    final record = await engine.execute(workflow);
    expect(record.success, isTrue);
    expect(record.logs, contains('matched'));
    expect(record.logs, isNot(contains('not matched')));
  });

  test('workflow JSON round trip preserves nested actions', () {
    final workflow = Workflow(
      id: 'json',
      name: 'JSON',
      steps: [
        WorkflowStep(
          id: 'outer',
          type: 'repeat',
          config: {'count': 2},
          children: [
            WorkflowStep(
              id: 'inner',
              type: 'wait',
              config: {'milliseconds': 10},
            ),
          ],
        ),
      ],
    );

    final restored = Workflow.fromJson(workflow.toJson());
    expect(restored.steps.single.children.single.type, 'wait');
  });

  test('plugin registry validates action registration', () {
    final registry = PluginRegistry();
    registry.registerPlugin(
      PluginManifest(
        id: 'test.plugin',
        name: 'Test',
        version: '1.0',
        permissions: const ['network'],
      ),
      actions: [
        ActionDefinition(
          type: 'test.plugin.action',
          title: 'Test Action',
          category: 'Test',
          description: 'Test',
        ),
      ],
    );

    expect(
      registry.createStep('test.plugin.action').type,
      'test.plugin.action',
    );
  });
}
