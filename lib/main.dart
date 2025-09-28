// lib/main.dart
import 'package:dbrosetta_ui/migration_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
// ... other imports
import 'package:dbrosetta_ui/services/backend_service.dart';
import 'package:dbrosetta_ui/services/api_client.dart';

// Global instance of our service that manages the C# process
final backendService = BackendService();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    // Start the backend service before the Flutter UI runs
    await backendService.start();
    runApp(const MyApp());
  } catch (e) {
    runApp(ErrorApp(errorMessage: e.toString()));
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final Future<String> _apiUrlFuture;

  @override
  void initState() {
    super.initState();
    _apiUrlFuture = backendService.apiUrl;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _apiUrlFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          // While waiting, show a clean loading screen
          return const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Starting backend engine...'),
                  ],
                ),
              ),
            ),
          );
        }

        if (snapshot.hasError) {
          return ErrorApp(errorMessage: snapshot.error.toString());
        }

        // --- SUCCESS! ---
        // We have the URL, so we can build the actual application UI
        if (snapshot.hasData) {
          final apiClient = ApiClient(apiUrl: snapshot.data!);
          return ChangeNotifierProvider(
            create: (context) => MigrationProvider(apiClient: apiClient),
            child: MaterialApp(
              title: 'DbRosetta Translator',
              theme: ThemeData.dark(useMaterial3: true),
              home: const MigrationScreen(), // Your main UI screen
            ),
          );
        }

        // Default fallback
        return const ErrorApp(errorMessage: "An unknown error occurred.");
      },
    );
  }
}

// ... The rest of your code (ErrorApp, MigrationScreen, etc.)
// A simple widget to display if the backend fails to start
class ErrorApp extends StatelessWidget {
  final String errorMessage;
  const ErrorApp({super.key, required this.errorMessage});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Text(
              'Failed to start backend service:\n\n$errorMessage',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}

// --- MigrationScreen must now be a StatefulWidget to handle shutdown ---
class MigrationScreen extends StatefulWidget {
  const MigrationScreen({super.key});

  @override
  State<MigrationScreen> createState() => _MigrationScreenState();
}

class _MigrationScreenState extends State<MigrationScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    // Listen for app lifecycle events (like closing the window)
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    // Clean up the observer and stop the backend process
    WidgetsBinding.instance.removeObserver(this);
    backendService.stop();
    super.dispose();
  }

  // This method is called when the app is about to close
  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.detached) {
      backendService.stop();
    }
  }

  // The rest of the build logic is the same, but it's inside the State class now
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<MigrationProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('DbRosetta Universal Translator')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SingleChildScrollView(
          child: Column(
            // <-- The content is no longer empty
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildConnectionForm(context, provider),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed:
                    provider.status == MigrationStatus.running
                        ? null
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
                child: ListView.builder(
                  itemCount: provider.logMessages.length,
                  itemBuilder: (context, index) {
                    // Make the list scroll to the bottom automatically
                    final ScrollController scrollController =
                        ScrollController();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (scrollController.hasClients) {
                        scrollController.jumpTo(
                          scrollController.position.maxScrollExtent,
                        );
                      }
                    });
                    return Text(
                      provider.logMessages[index],
                      style: const TextStyle(fontFamily: 'monospace'),
                    );
                  },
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
