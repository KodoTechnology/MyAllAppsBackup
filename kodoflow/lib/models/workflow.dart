import 'dart:convert';

class WorkflowStep {
  WorkflowStep({
    required this.id,
    required this.type,
    this.title = '',
    this.config = const {},
    List<WorkflowStep>? children,
  }) : children = children ?? [];

  final String id;
  final String type;
  String title;
  Map<String, dynamic> config;
  List<WorkflowStep> children;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'title': title,
    'config': config,
    'children': children.map((step) => step.toJson()).toList(),
  };

  factory WorkflowStep.fromJson(Map<String, dynamic> json) => WorkflowStep(
    id: json['id'] as String,
    type: json['type'] as String,
    title: json['title'] as String? ?? '',
    config: Map<String, dynamic>.from(json['config'] as Map? ?? {}),
    children: (json['children'] as List? ?? [])
        .map(
          (item) =>
              WorkflowStep.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(),
  );

  WorkflowStep copy() => WorkflowStep.fromJson(
    jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>,
  );
}

class Workflow {
  Workflow({
    required this.id,
    required this.name,
    this.trigger = 'Manual',
    List<WorkflowStep>? steps,
  }) : steps = steps ?? [];

  final String id;
  String name;
  String trigger;
  List<WorkflowStep> steps;

  Map<String, dynamic> toJson() => {
    'format': 'KodoFlow',
    'version': 1,
    'id': id,
    'name': name,
    'trigger': trigger,
    'steps': steps.map((step) => step.toJson()).toList(),
  };

  factory Workflow.fromJson(Map<String, dynamic> json) => Workflow(
    id: json['id'] as String,
    name: json['name'] as String,
    trigger: json['trigger'] as String? ?? 'Manual',
    steps: (json['steps'] as List? ?? [])
        .map(
          (item) =>
              WorkflowStep.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList(),
  );

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  Workflow copy() =>
      Workflow.fromJson(jsonDecode(toJsonString()) as Map<String, dynamic>);
}
