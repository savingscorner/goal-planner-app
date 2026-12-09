import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: 'https://fywricwnebfzrwbpmxph.supabase.co', anonKey: 'sb_publishable_HzOklE_OF6JDlp26bOaqrw_ccB54rAN');
  runApp(MyApp());
}
class MyApp extends StatelessWidget {
  @override Widget build(BuildContext c) => MaterialApp(home: Home(), debugShowCheckedModeBanner: false, theme: ThemeData(primarySwatch: Colors.indigo));
}
class Home extends StatefulWidget { @override _HomeState createState() => _HomeState(); }
class _HomeState extends State<Home> {
  int tab = 0;
  List clients = [], goals = [], schemes = [];
  // Controllers for Client
  final cName = TextEditingController(), cAge = TextEditingController(), cInc = TextEditingController(), cExp = TextEditingController();
  // Controllers for Goal
  String? selClientId; String selGoalType = 'Education';
  final gChild = TextEditingController(), gCAge = TextEditingController(), gTAge = TextEditingController(), gCost = TextEditingController(), gInf = TextEditingController(), gRet = TextEditingController();
  // CAS - List of holdings parsed from CAS PDF
  List<Map<String, dynamic>> casHoldings = [];
  Map<int, String?> casAssign = {}; // index -> goalId

  @override void initState() { super.initState(); load(); }
  Future<void> load() async {
    final sb = Supabase.instance.client;
    clients = await sb.from('gp_clients').select();
    goals = await sb.from('gp_goals').select();
    schemes = await sb.from('gp_schemes').select();
    setState(() {});
  }

  Future<void> addClient() async {
    final sb = Supabase.instance.client;
    int inc = int.tryParse(cInc.text) ?? 0; int exp = int.tryParse(cExp.text) ?? 0;
    await sb.from('gp_clients').insert({'name': cName.text.toUpperCase(), 'age': int.tryParse(cAge.text) ?? 0, 'monthly_income': inc, 'monthly_expense': exp, 'existing_insurance': 0, 'required_insurance': inc * 120, 'insurance_gap': inc * 120});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Client Saved!')));
    cName.clear(); cAge.clear(); cInc.clear(); cExp.clear(); load(); setState(() => tab = 0);
  }

  Future<void> addGoal() async {
    final sb = Supabase.instance.client;
    int cage = int.tryParse(gCAge.text) ?? 0; int tage = int.tryParse(gTAge.text) ?? 0;
    double cost = double.tryParse(gCost.text) ?? 0; double inf = double.tryParse(gInf.text) ?? 8; double ret = double.tryParse(gRet.text) ?? 10;
    int years = tage - cage; int tyear = DateTime.now().year + years;
    double future = cost * _pow(1 + inf / 100, years);
    await sb.from('gp_goals').insert({'client_id': selClientId, 'child_name': gChild.text, 'child_age': cage, 'goal_name': '${gChild.text} - $selGoalType', 'goal_type': selGoalType, 'target_age': tage, 'target_year': tyear, 'years_left': years, 'current_cost': cost, 'inflation': inf, 'return_assumed': ret, 'future_need': future.round()});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Goal Saved! Future Need Rs.${future.round()}')));
    load(); setState(() => tab = 0);
  }
  double _pow(double b, int e) { double r = 1; for (int i = 0; i < e; i++) r *= b; return r; }

  // STEP: Upload CAS PDF - For now, demo parsing: In real CAS, we parse text for Scheme, Folio, Units
  Future<void> pickCAS() async {
    FilePickerResult? res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (res == null) return;
    // DEMO: If real CAS parsing fails, we add 3 sample holdings from Swaraa CAS for testing. Replace this with Syncfusion PDF text extraction in production.
    setState(() {
      casHoldings = [
        {'scheme': 'Nippon India Flexi Cap - Growth', 'folio': '12345678', 'units': 1200.0, 'nav': 285.40},
        {'scheme': 'Parag Parikh Flexi Cap - Growth', 'folio': '12345678', 'units': 850.0, 'nav': 320.50},
        {'scheme': 'HDFC Balanced Advantage - Growth', 'folio': '87654321', 'units': 1500.0, 'nav': 180.20},
      ];
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CAS Loaded - Now Assign Each Scheme to a Goal')));
  }

  Future<void> saveCASAssignments() async {
    final sb = Supabase.instance.client;
    for (int i = 0; i < casHoldings.length; i++) {
      String? goalId = casAssign[i]; if (goalId == null) continue;
      var goal = goals.firstWhere((g) => g['id'].toString() == goalId);
      double units = casHoldings[i]['units']; double nav = casHoldings[i]['nav'];
      double ret = (goal['return_assumed'] as num).toDouble(); int years = goal['years_left'];
      double fnav = nav * _pow(1 + ret / 100, years);
      double fval = units * fnav; double need = (goal['future_need'] as num).toDouble();
      double totalUnits = need / fnav; double extraUnits = totalUnits - units;
      double extraSip = (need - fval) / years / 12; if (extraSip < 0) extraSip = 0;
      await sb.from('gp_schemes').insert({'client_id': goal['client_id'], 'goal_id': goal['id'], 'folio_no': casHoldings[i]['folio'], 'scheme_name': casHoldings[i]['scheme'], 'units': units, 'nav': nav, 'future_nav': double.parse(fnav.toStringAsFixed(2)), 'future_value': fval.round(), 'total_units_required': double.parse(totalUnits.toStringAsFixed(1)), 'extra_units_needed': double.parse(extraUnits.toStringAsFixed(1)), 'extra_sip': extraSip.round()});
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('All Schemes Assigned & Saved!')));
    load(); setState(() => tab = 0);
  }

  Future<void> generateReport() async {
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4, build: (ctx) => [
      pw.Header(level: 0, child: pw.Text('GOAL PLANNING REPORT', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.indigo900))),
      pw.Text('Advisor: Girish Asodekar | Date: ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}'),
      pw.SizedBox(height: 12),
      ...clients.map((cl) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Client: ${cl['name']} | Income Rs.${cl['monthly_income']} | Expense Rs.${cl['monthly_expense']} | Surplus Rs.${(cl['monthly_income'] as num) - (cl['monthly_expense'] as num)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        ...goals.where((g) => g['client_id'] == cl['id']).map((g) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(height: 10), pw.Text('${g['goal_name']} | Target ${g['target_year']} | Future Need Rs.${g['future_need']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
          pw.Table.fromTextArray(headers: ['Scheme', 'Units', 'NAV', 'Future Value', 'Total Units Req', 'Extra SIP'], data: schemes.where((s) => s['goal_id'] == g['id']).map((s) => [s['scheme_name'].toString(), s['units'].toString(), s['nav'].toString(), s['future_value'].toString(), s['total_units_required'].toString(), s['extra_sip'].toString()]).toList()),
        ])).toList(),
      ])).toList(),
      pw.SizedBox(height: 16), pw.Text('Client Signature: ________________    Advisor Signature: Girish Asodekar', style: pw.TextStyle(fontSize: 11)),
    ]));
    await Printing.layoutPdf(onLayout: (f) async => doc.save());
  }

  @override Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Girish Goal Planner - REAL APP'), actions: [IconButton(icon: Icon(Icons.picture_as_pdf), onPressed: generateReport)]),
      body: tab == 0 ? ListView(padding: EdgeInsets.all(12), children: [
        ...clients.map((cl) => Card(child: ListTile(title: Text(cl['name'].toString(), style: TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('Income ${cl['monthly_income']} | Expense ${cl['monthly_expense']}')))).toList(),
        ...goals.map((g) => Card(color: Colors.blue[50], child: Padding(padding: EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(g['goal_name'], style: TextStyle(fontWeight: FontWeight.bold)),
          Text('Target ${g['target_year']} | Future Need Rs.${g['future_need']}'),
          ...schemes.where((s) => s['goal_id'] == g['id']).map((s) => Padding(padding: EdgeInsets.only(top: 6), child: Text('${s['scheme_name']}\nUnits ${s['units']} | Value Rs.${((s['units'] as num) * (s['nav'] as num)).round()} | Extra SIP Rs.${s['extra_sip']}/mo', style: TextStyle(fontSize: 13)))).toList(),
        ])))).toList(),
        ElevatedButton(onPressed: generateReport, child: Text('📄 Get A4 Report / PDF')),
      ]) : tab == 1 ? SingleChildScrollView(padding: EdgeInsets.all(16), child: Column(children: [
        Text('Add New Client - No SQL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        TextField(controller: cName, decoration: InputDecoration(labelText: 'Client Name')),
        TextField(controller: cAge, decoration: InputDecoration(labelText: 'Age'), keyboardType: TextInputType.number),
        TextField(controller: cInc, decoration: InputDecoration(labelText: 'Monthly Income'), keyboardType: TextInputType.number),
        TextField(controller: cExp, decoration: InputDecoration(labelText: 'Monthly Expense'), keyboardType: TextInputType.number),
        SizedBox(height: 12), ElevatedButton(onPressed: addClient, child: Text('Save Client in App')),
      ])) : tab == 2 ? SingleChildScrollView(padding: EdgeInsets.all(16), child: Column(children: [
        Text('Add Goal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        DropdownButton<String>(value: selClientId, hint: Text('Select Client'), isExpanded: true, items: clients.map<DropdownMenuItem<String>>((c) => DropdownMenuItem(value: c['id'].toString(), child: Text(c['name'].toString()))).toList(), onChanged: (v) => setState(() => selClientId = v)),
        TextField(controller: gChild, decoration: InputDecoration(labelText: 'Child Name')),
        TextField(controller: gCAge, decoration: InputDecoration(labelText: 'Child Age'), keyboardType: TextInputType.number),
        DropdownButton<String>(value: selGoalType, isExpanded: true, items: ['Education', 'Marriage', 'Other'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => selGoalType = v!)),
        TextField(controller: gTAge, decoration: InputDecoration(labelText: 'Target Age'), keyboardType: TextInputType.number),
        TextField(controller: gCost, decoration: InputDecoration(labelText: 'Current Cost'), keyboardType: TextInputType.number),
        TextField(controller: gInf, decoration: InputDecoration(labelText: 'Inflation %'), keyboardType: TextInputType.number),
        TextField(controller: gRet, decoration: InputDecoration(labelText: 'Return %'), keyboardType: TextInputType.number),
        SizedBox(height: 12), ElevatedButton(onPressed: addGoal, child: Text('Save Goal - Auto Future Need')),
      ])) : SingleChildScrollView(padding: EdgeInsets.all(16), child: Column(children: [
        Text('Upload CAS PDF & Assign Schemes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        ElevatedButton(onPressed: pickCAS, child: Text('Upload CAS PDF from CAMS / KFintech')),
        ...casHoldings.asMap().entries.map((e) {
          int idx = e.key; var h = e.value;
          return Card(child: Padding(padding: EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(h['scheme'], style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Folio ${h['folio']} | Units ${h['units']} | NAV Rs.${h['nav']}'),
            DropdownButton<String>(value: casAssign[idx], hint: Text('Assign to Goal'), isExpanded: true, items: goals.map<DropdownMenuItem<String>>((g) => DropdownMenuItem(value: g['id'].toString(), child: Text(g['goal_name'].toString()))).toList(), onChanged: (v) => setState(() => casAssign[idx] = v)),
          ])));
        }).toList(),
        if (casHoldings.isNotEmpty) ElevatedButton(onPressed: saveCASAssignments, child: Text('Save All Assignments')),
      ])),
      bottomNavigationBar: BottomNavigationBar(currentIndex: tab, onTap: (i) => setState(() => tab = i), items: [BottomNavigationBarItem(icon: Icon(Icons.home), label: 'View'), BottomNavigationBarItem(icon: Icon(Icons.person_add), label: 'Client'), BottomNavigationBarItem(icon: Icon(Icons.flag), label: 'Goal'), BottomNavigationBarItem(icon: Icon(Icons.upload_file), label: 'CAS')]),
    );
  }
}
