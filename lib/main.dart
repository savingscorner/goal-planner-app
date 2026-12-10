import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: 'https://fywricwnebfzrwbpmxph.supabase.co',
    anonKey: 'sb_publishable_HzOklE_OF6JDlp26bOaqrw_ccB54rAN',
  );
  runApp(const MyApp());
}

final supabase = Supabase.instance.client;

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Girish Goal Planner',
      theme: ThemeData(primarySwatch: Colors.teal, useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Map<String, dynamic>> goals = [];
  bool loading = true;
  String errorMsg = '';

  @override
  void initState() {
    super.initState();
    loadGoals();
  }

  Future<void> loadGoals() async {
    setState(() { loading = true; errorMsg = ''; });
    try {
      final res = await supabase.from('goals').select().order('created_at', ascending: false);
      setState(() { goals = List<Map<String, dynamic>>.from(res); loading = false; });
    } catch (e) {
      setState(() { errorMsg = 'Error: $e'; loading = false; });
    }
  }

  Future<void> addGoal() async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add New Goal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Goal Name (e.g. Swaraa - Education)')),
            TextField(controller: targetCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Target Amount')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true && nameCtrl.text.isNotEmpty) {
      try {
        await supabase.from('goals').insert({
          'name': nameCtrl.text,
          'target_amount': double.tryParse(targetCtrl.text) ?? 0,
          'current_amount': 0,
        });
        loadGoals();
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Goal Added!')));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> makePdf() async {
    final pdf = pw.Document();
    pdf.addPage(pw.Page(build: (ctx) => pw.Column(
      children: [pw.Text('Girish Goal Planner Report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold)), pw.SizedBox(height: 20),
        ...goals.map((g) => pw.Text('${g['name']} - Target: ${g['target_amount']} - Saved: ${g['current_amount']}'))],
    )));
    await Printing.layoutPdf(onLayout: (f) async => pdf.save());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Girish Goal Planner'), backgroundColor: Colors.teal),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : errorMsg.isNotEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(16), child: Text(errorMsg, style: const TextStyle(color: Colors.red))))
              : goals.isEmpty
                  ? const Center(child: Text('No Goals Yet.\nTap + Add Goal to Add Your First Goal!', textAlign: TextAlign.center, style: TextStyle(fontSize: 18)))
                  : RefreshIndicator(
                      onRefresh: loadGoals,
                      child: ListView.builder(
                        itemCount: goals.length,
                        itemBuilder: (ctx, i) {
                          final g = goals[i];
                          final target = (g['target_amount'] ?? 0).toDouble();
                          final current = (g['current_amount'] ?? 0).toDouble();
                          final pct = target > 0 ? (current / target).clamp(0, 1) : 0.0;
                          return Card(
                            margin: const EdgeInsets.all(8),
                            child: ListTile(
                              title: Text(g['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Saved: Rs $current / Target: Rs $target'),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(value: pct),
                                  Text('${(pct * 100).toStringAsFixed(0)}% Complete'),
                                ],
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete, color: Colors.red),
                                onPressed: () async {
                                  await supabase.from('goals').delete().eq('id', g['id']);
                                  loadGoals();
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: addGoal,
        icon: const Icon(Icons.add),
        label: const Text('Add Goal'),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(8),
        child: ElevatedButton.icon(onPressed: makePdf, icon: const Icon(Icons.picture_as_pdf), label: const Text('Get A4 Report / PDF')),
      ),
    );
  }
}
