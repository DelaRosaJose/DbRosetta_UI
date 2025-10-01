import 'package:dbrosetta_ui/migration_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

void main() {
  // For the FFI architecture, we don't need any async setup in main.
  // We can just run the app directly.
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => MigrationProvider(),
      child: MaterialApp(
        title: 'DbRosetta Universal Translator',
        theme: ThemeData.dark(useMaterial3: true),
        debugShowCheckedModeBanner: false,
        home: const MigrationScreen(),
      ),
    );
  }
}

// MigrationScreen should be a StatefulWidget to manage the ScrollController
// and to ensure any lifecycle-based cleanup can be done in dispose().
class MigrationScreen extends StatefulWidget {
  const MigrationScreen({super.key});

  @override
  State<MigrationScreen> createState() => _MigrationScreenState();
}

class _MigrationScreenState extends State<MigrationScreen> {
  // --- THIS IS THE FIX for Auto-Scrolling ---
  // The ScrollController must be a state variable, created once.
  late final ScrollController _logScrollController;

  @override
  void initState() {
    super.initState();
    _logScrollController = ScrollController();

    // Listen to the provider to know when to scroll.
    final provider = context.read<MigrationProvider>();
    provider.addListener(_scrollToBottom);
  }

  @override
  void dispose() {
    // Clean up the controller and the listener to prevent memory leaks.
    final provider = context.read<MigrationProvider>();
    provider.removeListener(_scrollToBottom);
    _logScrollController.dispose();
    super.dispose();
  }

  // This method will be called whenever the provider's log messages change.
  void _scrollToBottom() {
    // Use a post-frame callback to ensure the list has been built before we scroll.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_logScrollController.hasClients) {
        _logScrollController.animateTo(
          _logScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // Use context.watch to rebuild the UI when the provider notifies listeners.
    final provider = context.watch<MigrationProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('DbRosetta Universal Translator')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildConnectionForm(context, provider),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed:
                    provider.status == MigrationStatus.running
                        ? null // Disable button while it's running
                        : () =>
                            context.read<MigrationProvider>().startMigration(),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child:
                    provider.status == MigrationStatus.running
                        ? const CircularProgressIndicator()
                        : const Text(
                          'Start Migration',
                          style: TextStyle(fontSize: 16),
                        ),
              ),
              const SizedBox(height: 24),
              Text(
                'Logs & Progress',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Divider(),
              Container(
                height: 300,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Scrollbar(
                  thumbVisibility: true,
                  controller: _logScrollController,
                  child: ListView.builder(
                    controller:
                        _logScrollController, // Assign the controller here
                    itemCount: provider.logMessages.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.0),
                        child: Text(
                          provider.logMessages[index],
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // The _buildConnectionForm method also moves inside the State class
  Widget _buildConnectionForm(
    BuildContext context,
    MigrationProvider provider,
  ) {
    return Column(
      // <-- The content is no longer empty
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Source Database', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: provider.sourceDialect,
          items:
              ['SqlServer']
                  .map(
                    (label) =>
                        DropdownMenuItem(value: label, child: Text(label)),
                  )
                  .toList(),
          onChanged: (value) {},
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: provider.sourceConnController,
          decoration: const InputDecoration(
            labelText: 'Source Connection String',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Destination Database',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: provider.destinationDialect,
          items:
              ['PostgreSql', 'SQLite']
                  .map(
                    (label) =>
                        DropdownMenuItem(value: label, child: Text(label)),
                  )
                  .toList(),
          onChanged: (value) {
            if (value != null) {
              context.read<MigrationProvider>().destinationDialect = value;
            }
          },
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: provider.destConnController,
          decoration: const InputDecoration(
            labelText: 'Destination Connection String',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }
}
