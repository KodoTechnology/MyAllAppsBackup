import '../models/workflow.dart';

class PluginManifest {
  PluginManifest({
    required this.id,
    required this.name,
    required this.version,
    required this.permissions,
  });

  final String id;
  final String name;
  final String version;
  final List<String> permissions;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'version': version,
    'permissions': permissions,
  };
}

class ActionDefinition {
  ActionDefinition({
    required this.type,
    required this.title,
    required this.category,
    required this.description,
  });

  final String type;
  final String title;
  final String category;
  final String description;
}

class PluginRegistry {
  final Map<String, PluginManifest> _plugins = {};
  final Map<String, ActionDefinition> _actions = {};

  Iterable<PluginManifest> get plugins => _plugins.values;
  Iterable<ActionDefinition> get actions => _actions.values;

  void registerPlugin(
    PluginManifest manifest, {
    Iterable<ActionDefinition> actions = const [],
  }) {
    final existing = _plugins[manifest.id];
    if (existing != null) {
      throw StateError('Plugin ${manifest.id} is already registered');
    }
    _plugins[manifest.id] = manifest;
    for (final action in actions) {
      _actions[action.type] = action;
    }
  }

  bool unregisterPlugin(String id) {
    final removed = _plugins.remove(id);
    if (removed == null) return false;
    _actions.removeWhere((key, value) => key.startsWith('$id.') || key == id);
    return true;
  }

  WorkflowStep createStep(
    String type, {
    Map<String, dynamic> config = const {},
  }) {
    final action = _actions[type];
    if (action == null) throw ArgumentError('Unknown action type: $type');
    return WorkflowStep(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      title: action.title,
      config: Map<String, dynamic>.from(config),
    );
  }
}
