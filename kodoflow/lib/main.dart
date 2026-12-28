import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'engine/workflow_engine.dart';
import 'models/workflow.dart';
import 'plugins/plugin_registry.dart';
import 'storage/workflow_store.dart';

void main() => runApp(const KodoFlowApp());

class KodoFlowApp extends StatelessWidget {
  const KodoFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KodoFlow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0C10),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF8CA6FF),
          secondary: Color(0xFF75D9C4),
          surface: Color(0xFF171922),
        ),
        cardTheme: const CardThemeData(
          color: Color(0xFF171922),
          elevation: 0,
          margin: EdgeInsets.zero,
        ),
        dividerColor: const Color(0x22FFFFFF),
      ),
      home: const StudioPage(),
    );
  }
}

class StudioPage extends StatefulWidget {
  const StudioPage({super.key});

  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  final WorkflowStore _store = WorkflowStore();
  final WorkflowEngine _engine = WorkflowEngine();
  final PluginRegistry _plugins = PluginRegistry();
  final TextEditingController _searchController = TextEditingController();
  final List<Workflow> _workflows = [];
  final List<Map<String, dynamic>> _history = [];
  final List<String> _logs = [];
  final List<List<Workflow>> _undoStack = [];
  final List<List<Workflow>> _redoStack = [];
  final ValueNotifier<int> _historyRevision = ValueNotifier(0);
  int _selectedWorkflow = 0;
  int _selectedDestination = 0;
  String _search = '';
  bool _running = false;
  bool _loading = true;

  static const _categories = [
    'System',
    'Files',
    'Input',
    'Internet',
    'Data',
    'Logic',
  ];

  final _actionDefinitions = <ActionDefinition>[
    ActionDefinition(
      type: 'shell',
      title: 'Run Shell Command',
      category: 'System',
      description: 'Execute a process or script',
    ),
    ActionDefinition(
      type: 'wait',
      title: 'Wait',
      category: 'System',
      description: 'Delay workflow execution',
    ),
    ActionDefinition(
      type: 'http',
      title: 'Make HTTP Request',
      category: 'Internet',
      description: 'Call a REST API',
    ),
    ActionDefinition(
      type: 'create_file',
      title: 'Create File',
      category: 'Files',
      description: 'Write text to a file',
    ),
    ActionDefinition(
      type: 'delete_file',
      title: 'Delete File',
      category: 'Files',
      description: 'Remove a file',
    ),
    ActionDefinition(
      type: 'copy_file',
      title: 'Copy File',
      category: 'Files',
      description: 'Copy a file to a destination',
    ),
    ActionDefinition(
      type: 'set_variable',
      title: 'Set Variable',
      category: 'Data',
      description: 'Store a workflow value',
    ),
    ActionDefinition(
      type: 'if',
      title: 'If / Else',
      category: 'Logic',
      description: 'Run actions conditionally',
    ),
    ActionDefinition(
      type: 'repeat',
      title: 'Repeat',
      category: 'Logic',
      description: 'Repeat nested actions',
    ),
    ActionDefinition(
      type: 'foreach',
      title: 'For Each',
      category: 'Logic',
      description: 'Loop over a list',
    ),
    ActionDefinition(
      type: 'log',
      title: 'Write Log',
      category: 'Data',
      description: 'Record an execution message',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _engine.logStream.listen((line) {
      if (mounted) setState(() => _logs.add(line));
    });
    for (final action in _actionDefinitions) {
      _plugins.registerPlugin(
        PluginManifest(
          id: 'builtin.${action.type}',
          name: 'Built-in ${action.title}',
          version: '1.0',
          permissions: const ['local-execution'],
        ),
        actions: [action],
      );
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final workflows = await _store.loadWorkflows();
      final history = await _store.loadHistory();
      if (!mounted) return;
      setState(() {
        _workflows
          ..clear()
          ..addAll(workflows.isEmpty ? _sampleWorkflows() : workflows);
        _history
          ..clear()
          ..addAll(history);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _workflows
          ..clear()
          ..addAll(_sampleWorkflows());
        _loading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load saved workflows: $error')),
      );
    }
  }

  List<Workflow> _sampleWorkflows() => [
    Workflow(
      id: 'welcome',
      name: 'Welcome Automation',
      trigger: 'Manual',
      steps: [
        WorkflowStep(
          id: 's1',
          type: 'log',
          title: 'Write startup message',
          config: {'message': 'KodoFlow is ready, {{workflow_name}}'},
        ),
        WorkflowStep(
          id: 's2',
          type: 'wait',
          title: 'Wait briefly',
          config: {'milliseconds': 500},
        ),
      ],
    ),
    Workflow(
      id: 'healthcheck',
      name: 'Website Health Check',
      trigger: 'Scheduled',
      steps: [
        WorkflowStep(
          id: 'h1',
          type: 'http',
          title: 'Check example.com',
          config: {'url': 'https://example.com', 'method': 'GET'},
        ),
        WorkflowStep(
          id: 'h2',
          type: 'log',
          title: 'Record status',
          config: {'message': 'Status: {{http_status}}'},
        ),
      ],
    ),
  ];

  Workflow get _workflow => _workflows[_selectedWorkflow];

  Future<void> _save() async {
    try {
      await _store.saveWorkflows(_workflows);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save workflows: $error')),
      );
    }
  }

  Future<void> _runWorkflow() async {
    if (_running || _loading || _workflows.isEmpty) return;
    setState(() {
      _running = true;
      _logs.clear();
    });
    final record = await _engine.execute(_workflow);
    await _store.recordExecution(record);
    if (!mounted) return;
    setState(() {
      _running = false;
      _history.insert(0, {
        'workflowId': record.workflowId,
        'startedAt': record.startedAt.toIso8601String(),
        'finishedAt': record.finishedAt.toIso8601String(),
        'success': record.success,
        'logs': record.logs,
      });
    });
  }

  void _addAction(ActionDefinition action) {
    _recordUndo();
    setState(() {
      _workflow.steps.add(_plugins.createStep(action.type));
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF101118),
        title: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: const Color(0xFF8CA6FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.bolt, size: 18, color: Color(0xFF101118)),
            ),
            const SizedBox(width: 10),
            const Text(
              'KodoFlow',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: [
          if (!wide)
            IconButton(
              tooltip: 'New Workflow',
              onPressed: _loading ? null : _createWorkflow,
              icon: const Icon(Icons.add),
            ),
          ValueListenableBuilder<int>(
            valueListenable: _historyRevision,
            builder: (context, revision, child) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _undoStack.isEmpty || _loading ? null : _undo,
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  tooltip: 'Redo',
                  onPressed: _redoStack.isEmpty || _loading ? null : _redo,
                  icon: const Icon(Icons.redo),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: _running || _loading ? null : _runWorkflow,
            icon: _running
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(_running ? 'Running' : 'Run'),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          if (wide) _sidebar(),
          Expanded(
            child: _selectedDestination == 0
                ? _builder()
                : _selectedDestination == 1
                ? _historyView()
                : _settingsView(),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _selectedDestination,
              onDestinationSelected: (index) =>
                  setState(() => _selectedDestination = index),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.account_tree_outlined),
                  label: 'Studio',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  label: 'Settings',
                ),
              ],
            ),
    );
  }

  Widget _sidebar() {
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Material(
        color: const Color(0xFF101118),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: FilledButton.icon(
                onPressed: _loading ? null : _createWorkflow,
                icon: const Icon(Icons.add),
                label: const Text('New Workflow'),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _workflows.length,
                itemBuilder: (context, index) {
                  final workflow = _workflows[index];
                  final selected =
                      index == _selectedWorkflow && _selectedDestination == 0;
                  return ListTile(
                    selected: selected,
                    selectedTileColor: const Color(0x18FFFFFF),
                    leading: const Icon(Icons.bolt_outlined, size: 20),
                    title: Text(
                      workflow.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(workflow.trigger),
                    onTap: () => setState(() {
                      _selectedWorkflow = index;
                      _selectedDestination = 0;
                    }),
                  );
                },
              ),
            ),
            SizedBox(
              height: 216,
              child: NavigationDrawer(
                selectedIndex: _selectedDestination,
                backgroundColor: Colors.transparent,
                elevation: 0,
                onDestinationSelected: (index) =>
                    setState(() => _selectedDestination = index),
                children: const [
                  NavigationDrawerDestination(
                    icon: Icon(Icons.account_tree_outlined),
                    label: Text('Studio'),
                  ),
                  NavigationDrawerDestination(
                    icon: Icon(Icons.history),
                    label: Text('History'),
                  ),
                  NavigationDrawerDestination(
                    icon: Icon(Icons.settings),
                    label: Text('Settings'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _builder() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_workflows.isEmpty) return const Center(child: Text('No workflows'));
    return LayoutBuilder(
      builder: (context, constraints) {
        final showLibrary = constraints.maxWidth >= 720;
        return Row(
          children: [
            if (showLibrary) SizedBox(width: 260, child: _actionLibrary()),
            Expanded(child: _workflowCanvas()),
            if (constraints.maxWidth >= 1050)
              SizedBox(width: 260, child: _executionPanel()),
          ],
        );
      },
    );
  }

  Widget _actionLibrary() {
    final filtered = _actionDefinitions.where(
      (action) =>
          _search.isEmpty ||
          '${action.title} ${action.category}'.toLowerCase().contains(
            _search.toLowerCase(),
          ),
    );
    return Container(
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _search = value),
              decoration: const InputDecoration(
                hintText: 'Search actions',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              children: [
                for (final category in _categories)
                  if (filtered.any(
                    (action) => action.category == category,
                  )) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        category,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFAAB1C7),
                        ),
                      ),
                    ),
                    for (final action in filtered.where(
                      (a) => a.category == category,
                    ))
                      Card(
                        child: InkWell(
                          onTap: () => _addAction(action),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Icon(
                                  _iconForAction(action.type),
                                  color: const Color(0xFF8CA6FF),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        action.title,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        action.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Color(0xFF9CA2B5),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.add, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _workflowCanvas() {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _workflow.name,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Trigger: ${_workflow.trigger}',
                        style: const TextStyle(color: Color(0xFF9CA2B5)),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_horiz),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                    PopupMenuItem(value: 'export', child: Text('Export JSON')),
                    PopupMenuItem(
                      value: 'backup',
                      child: Text('Create backup'),
                    ),
                  ],
                  onSelected: _workflowMenu,
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _workflow.steps.length,
              onReorderItem: (oldIndex, newIndex) {
                _recordUndo();
                setState(() {
                  final step = _workflow.steps.removeAt(oldIndex);
                  _workflow.steps.insert(newIndex, step);
                });
                _save();
              },
              itemBuilder: (context, index) =>
                  _stepCard(_workflow.steps[index], index),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
            child: OutlinedButton.icon(
              onPressed: () => _showActionPicker(context),
              icon: const Icon(Icons.add),
              label: const Text('Add Action'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepCard(WorkflowStep step, int index) {
    final isRunning =
        _running &&
        _logs.isNotEmpty &&
        _logs.last.contains(step.title.isEmpty ? step.type : step.title);
    return Card(
      key: ValueKey(step.id),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isRunning ? const Color(0xFF75D9C4) : const Color(0x18FFFFFF),
        ),
      ),
      child: ExpansionTile(
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0x228CA6FF),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            _iconForAction(step.type),
            color: const Color(0xFF8CA6FF),
            size: 20,
          ),
        ),
        title: Text(
          step.title.isEmpty ? step.type : step.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          step.type,
          style: const TextStyle(fontSize: 12, color: Color(0xFF9CA2B5)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Duplicate',
              icon: const Icon(Icons.copy_all, size: 18),
              onPressed: () {
                _recordUndo();
                setState(
                  () => _workflow.steps.insert(index + 1, _duplicateStep(step)),
                );
                _save();
              },
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () {
                _recordUndo();
                setState(() => _workflow.steps.removeAt(index));
                _save();
              },
            ),
            const Icon(Icons.drag_handle),
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: _configFields(step),
          ),
        ],
      ),
    );
  }

  Widget _configFields(WorkflowStep step) {
    final fields = _fieldsForStep(step);
    return Column(
      children: [
        TextField(
          controller: TextEditingController(text: step.title),
          decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (value) {
            if (value == step.title) return;
            _recordUndo();
            step.title = value;
            _save();
          },
        ),
        const SizedBox(height: 10),
        for (final field in fields) ...[
          TextField(
            controller: TextEditingController(
              text: step.config[field.key]?.toString(),
            ),
            decoration: InputDecoration(
              labelText: field.label,
              hintText: 'Use {{variable_name}}',
            ),
            onChanged: (value) {
              if (value == step.config[field.key]) return;
              _recordUndo();
              step.config[field.key] = value;
              _save();
            },
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  List<_ConfigField> _fieldsForStep(WorkflowStep step) => switch (step.type) {
    'shell' => const [_ConfigField('command', 'Command')],
    'wait' => const [_ConfigField('milliseconds', 'Milliseconds')],
    'http' => const [
      _ConfigField('method', 'Method'),
      _ConfigField('url', 'URL'),
      _ConfigField('body', 'Request body'),
    ],
    'create_file' => const [
      _ConfigField('path', 'File path'),
      _ConfigField('content', 'Content'),
    ],
    'delete_file' => const [_ConfigField('path', 'File path')],
    'copy_file' => const [
      _ConfigField('source', 'Source path'),
      _ConfigField('destination', 'Destination path'),
    ],
    'set_variable' => const [
      _ConfigField('name', 'Variable name'),
      _ConfigField('value', 'Value'),
    ],
    'if' => const [
      _ConfigField('left', 'Left value'),
      _ConfigField('operator', 'Operator'),
      _ConfigField('right', 'Right value'),
    ],
    'repeat' => const [_ConfigField('count', 'Repeat count')],
    'foreach' => const [_ConfigField('variable', 'Variable name')],
    'log' => const [_ConfigField('message', 'Message')],
    _ => const [],
  };

  Widget _executionPanel() {
    return Container(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x22FFFFFF))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Live Execution',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: _logs.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.circle, size: 7, color: Color(0xFF75D9C4)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectableText(
                        _logs[index],
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyView() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Execution History',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        if (_history.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No executions yet'),
            ),
          ),
        for (final item in _history)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Icon(
                item['success'] == true
                    ? Icons.check_circle
                    : Icons.error_outline,
                color: item['success'] == true
                    ? const Color(0xFF75D9C4)
                    : const Color(0xFFFF7D7D),
              ),
              title: Text(_workflowName(item['workflowId']?.toString())),
              subtitle: Text(item['startedAt']?.toString() ?? ''),
              trailing: Text(item['success'] == true ? 'Success' : 'Failed'),
            ),
          ),
      ],
    );
  }

  Widget _settingsView() {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'Settings',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        const Card(
          child: ListTile(
            leading: Icon(Icons.palette_outlined),
            title: Text('Appearance'),
            subtitle: Text('Dark glass theme'),
            trailing: Icon(Icons.chevron_right),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: const Text('Create workspace backup'),
            subtitle: const Text('Copy workflows to the documents folder'),
            onTap: () async {
              final directory = await _store.backup(_workflows);
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Backup created: ${directory.path}')),
              );
            },
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.extension),
            title: Text('Plugin Manager'),
            subtitle: Text('Built-in plugin registry ready for extensions'),
          ),
        ),
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('KodoFlow 1.0'),
            subtitle: Text('Flutter automation studio'),
          ),
        ),
      ],
    );
  }

  String _workflowName(String? id) {
    for (final workflow in _workflows) {
      if (workflow.id == id) return workflow.name;
    }
    return 'Unknown workflow';
  }

  void _createWorkflow() {
    if (_loading) return;
    _recordUndo();
    setState(() {
      _workflows.add(_newWorkflow());
      _selectedWorkflow = _workflows.length - 1;
      _selectedDestination = 0;
    });
    _save();
  }

  void _showActionPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Add Action',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          for (final action in _actionDefinitions)
            ListTile(
              leading: Icon(_iconForAction(action.type)),
              title: Text(action.title),
              subtitle: Text(action.description),
              onTap: () {
                Navigator.pop(context);
                _addAction(action);
              },
            ),
        ],
      ),
    );
  }

  Future<void> _workflowMenu(String value) async {
    if (value == 'duplicate') {
      _recordUndo();
      setState(() {
        _workflows.add(
          Workflow(
            id: 'wf_${DateTime.now().microsecondsSinceEpoch}',
            name: '${_workflow.name} Copy',
            trigger: _workflow.trigger,
            steps: _workflow.steps.map(_duplicateStep).toList(),
          ),
        );
        _selectedWorkflow = _workflows.length - 1;
      });
      await _save();
    } else if (value == 'export') {
      final file = await _store.exportWorkflow(_workflow);
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: _workflow.toJsonString()));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Exported to ${file.path}; JSON copied')),
      );
    } else if (value == 'backup') {
      final directory = await _store.backup(_workflows);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup created: ${directory.path}')),
      );
    }
  }

  List<Workflow> _workflowSnapshot() =>
      _workflows.map((workflow) => workflow.copy()).toList();

  Workflow _newWorkflow() => Workflow(
    id: 'wf_${DateTime.now().microsecondsSinceEpoch}',
    name: 'Untitled Workflow',
    trigger: 'Manual',
  );

  WorkflowStep _duplicateStep(WorkflowStep step) => WorkflowStep(
    id: 'step_${DateTime.now().microsecondsSinceEpoch}',
    type: step.type,
    title: step.title,
    config: Map<String, dynamic>.from(step.config),
    children: step.children.map(_duplicateStep).toList(),
  );

  void _recordUndo() {
    _undoStack.add(_workflowSnapshot());
    if (_undoStack.length > 50) _undoStack.removeAt(0);
    _redoStack.clear();
    _historyRevision.value++;
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_workflowSnapshot());
    final previous = _undoStack.removeLast();
    setState(() {
      _workflows
        ..clear()
        ..addAll(previous);
      _selectedWorkflow = _workflows.isEmpty
          ? 0
          : _selectedWorkflow.clamp(0, _workflows.length - 1).toInt();
    });
    _historyRevision.value++;
    _save();
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_workflowSnapshot());
    final next = _redoStack.removeLast();
    setState(() {
      _workflows
        ..clear()
        ..addAll(next);
      _selectedWorkflow = _workflows.isEmpty
          ? 0
          : _selectedWorkflow.clamp(0, _workflows.length - 1).toInt();
    });
    _historyRevision.value++;
    _save();
  }

  IconData _iconForAction(String type) => switch (type) {
    'shell' => Icons.terminal,
    'wait' => Icons.timer_outlined,
    'http' => Icons.public,
    'create_file' ||
    'copy_file' ||
    'delete_file' => Icons.insert_drive_file_outlined,
    'set_variable' => Icons.data_object,
    'if' => Icons.call_split,
    'repeat' || 'foreach' => Icons.repeat,
    'log' => Icons.description_outlined,
    _ => Icons.bolt,
  };

  @override
  void dispose() {
    _engine.dispose();
    _historyRevision.dispose();
    _searchController.dispose();
    super.dispose();
  }
}

class _ConfigField {
  const _ConfigField(this.key, this.label);
  final String key;
  final String label;
}
