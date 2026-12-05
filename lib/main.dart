import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const FitnessApp());

// ---------- Daily goals (change these to whatever you like) ----------
const int stepGoal = 10000;
const int calorieGoal = 500;
const int minuteGoal = 30;

const List<String> exerciseTypes = [
  'Walking',
  'Running',
  'Cycling',
  'Gym',
  'Yoga',
  'Swimming',
  'Other',
];

const Map<String, IconData> exerciseIcons = {
  'Walking': Icons.directions_walk,
  'Running': Icons.directions_run,
  'Cycling': Icons.directions_bike,
  'Gym': Icons.fitness_center,
  'Yoga': Icons.self_improvement,
  'Swimming': Icons.pool,
  'Other': Icons.sports,
};

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

// ---------- Data model ----------
class Entry {
  final String id;
  final String date; // yyyy-MM-dd
  final String type;
  final int minutes;
  final int calories;
  final int steps;

  Entry({
    required this.id,
    required this.date,
    required this.type,
    required this.minutes,
    required this.calories,
    required this.steps,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'type': type,
    'minutes': minutes,
    'calories': calories,
    'steps': steps,
  };

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
    id: j['id'] as String,
    date: j['date'] as String,
    type: j['type'] as String,
    minutes: j['minutes'] as int,
    calories: j['calories'] as int,
    steps: j['steps'] as int,
  );
}

class FitnessApp extends StatelessWidget {
  const FitnessApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'fitness app',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.green, useMaterial3: true),
    home: const HomeScreen(),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Entry> _entries = [];
  int _tab = 0; // 0 = dashboard, 1 = history
  int _metric = 0; // 0 = steps, 1 = calories, 2 = minutes

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------- Local storage ----------
  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('entries');
    if (raw == null) return;
    setState(() {
      _entries = (jsonDecode(raw) as List)
          .map((e) => Entry.fromJson(e as Map<String, dynamic>))
          .toList();
    });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'entries', jsonEncode(_entries.map((e) => e.toJson()).toList()));
  }

  // ---------- Helpers ----------
  int _total(String key, int metric) {
    int sum = 0;
    for (final e in _entries) {
      if (e.date == key) {
        sum += metric == 0 ? e.steps : (metric == 1 ? e.calories : e.minutes);
      }
    }
    return sum;
  }

  List<DateTime> _lastSevenDays() {
    final now = DateTime.now();
    return List.generate(
        7, (i) => DateTime(now.year, now.month, now.day - (6 - i)));
  }

  Future<void> _addEntry() async {
    final entry = await showModalBottomSheet<Entry>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _AddEntrySheet(),
    );
    if (entry == null) return;
    setState(() => _entries.add(entry));
    _save();
  }

  void _deleteEntry(Entry e) {
    setState(() => _entries.removeWhere((x) => x.id == e.id));
    _save();
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('fitness app'), centerTitle: true),
      body: _tab == 0 ? _buildDashboard() : _buildHistory(),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addEntry,
        icon: const Icon(Icons.add),
        label: const Text('Log activity'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
        ],
      ),
    );
  }

  Widget _buildDashboard() {
    final today = dateKey(DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        Text('Today', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        _ProgressCard(
          icon: Icons.directions_walk,
          label: 'Steps',
          value: _total(today, 0),
          goal: stepGoal,
          unit: 'steps',
        ),
        _ProgressCard(
          icon: Icons.local_fire_department,
          label: 'Calories burned',
          value: _total(today, 1),
          goal: calorieGoal,
          unit: 'kcal',
        ),
        _ProgressCard(
          icon: Icons.timer,
          label: 'Workout time',
          value: _total(today, 2),
          goal: minuteGoal,
          unit: 'min',
        ),
        const SizedBox(height: 16),
        Text('This week', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Steps')),
              ButtonSegment(value: 1, label: Text('Calories')),
              ButtonSegment(value: 2, label: Text('Minutes')),
            ],
            selected: {_metric},
            onSelectionChanged: (s) => setState(() => _metric = s.first),
          ),
        ),
        const SizedBox(height: 16),
        _buildWeeklyChart(),
      ],
    );
  }

  Widget _buildWeeklyChart() {
    final days = _lastSevenDays();
    final values = days.map((d) => _total(dateKey(d), _metric)).toList();
    int maxV = 1;
    for (final v in values) {
      if (v > maxV) maxV = v;
    }
    final weekTotal = values.fold<int>(0, (a, b) => a + b);
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final scheme = Theme.of(context).colorScheme;
    final metricName = ['steps', 'kcal', 'min'][_metric];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Weekly total: $weekTotal $metricName',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            SizedBox(
              height: 160,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(7, (i) {
                  final isToday = i == 6;
                  final barHeight = 100.0 * values[i] / maxV;
                  return Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text('${values[i]}',
                            style: Theme.of(context).textTheme.labelSmall),
                        const SizedBox(height: 4),
                        Container(
                          height: barHeight < 4 ? 4 : barHeight,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: isToday
                                ? scheme.primary
                                : scheme.primary.withAlpha(110),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(labels[days[i].weekday - 1],
                            style: Theme.of(context).textTheme.labelSmall),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistory() {
    if (_entries.isEmpty) {
      return const Center(
        child: Text('No activities logged yet.\nTap "Log activity" to start.',
            textAlign: TextAlign.center),
      );
    }
    final sorted = [..._entries]
      ..sort((a, b) {
        final c = b.date.compareTo(a.date);
        return c != 0 ? c : b.id.compareTo(a.id);
      });

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 90),
      itemCount: sorted.length,
      itemBuilder: (context, i) {
        final e = sorted[i];
        return Dismissible(
          key: ValueKey(e.id),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Theme.of(context).colorScheme.errorContainer,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            child: const Icon(Icons.delete),
          ),
          onDismissed: (_) => _deleteEntry(e),
          child: Card(
            child: ListTile(
              leading: CircleAvatar(
                  child: Icon(exerciseIcons[e.type] ?? Icons.sports)),
              title: Text(e.type),
              subtitle: Text(
                  '${e.date}\n${e.minutes} min  •  ${e.calories} kcal  •  ${e.steps} steps'),
              isThreeLine: true,
            ),
          ),
        );
      },
    );
  }
}

// ---------- Progress card ----------
class _ProgressCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  final int goal;
  final String unit;

  const _ProgressCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.goal,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final progress = (value / goal).clamp(0.0, 1.0).toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(label,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const Spacer(),
                Text('$value / $goal $unit'),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: progress, minHeight: 10),
            ),
            const SizedBox(height: 6),
            Text(
              value >= goal
                  ? 'Goal reached! 🎉'
                  : '${goal - value} $unit to go',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- Bottom sheet to log an activity ----------
class _AddEntrySheet extends StatefulWidget {
  const _AddEntrySheet();

  @override
  State<_AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends State<_AddEntrySheet> {
  final _minutes = TextEditingController();
  final _calories = TextEditingController();
  final _steps = TextEditingController();
  String _type = exerciseTypes.first;
  DateTime _date = DateTime.now();
  String? _error;

  @override
  void dispose() {
    _minutes.dispose();
    _calories.dispose();
    _steps.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _submit() {
    final m = int.tryParse(_minutes.text.trim()) ?? 0;
    final c = int.tryParse(_calories.text.trim()) ?? 0;
    final s = int.tryParse(_steps.text.trim()) ?? 0;
    if (m == 0 && c == 0 && s == 0) {
      setState(() => _error = 'Enter at least one value.');
      return;
    }
    Navigator.pop(
      context,
      Entry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        date: dateKey(_date),
        type: _type,
        minutes: m,
        calories: c,
        steps: s,
      ),
    );
  }

  Widget _numberField(TextEditingController ctrl, String label) => TextField(
    controller: ctrl,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(
        labelText: label, border: const OutlineInputBorder()),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Log activity',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(
                  labelText: 'Exercise type', border: OutlineInputBorder()),
              items: exerciseTypes
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 12),
            _numberField(_minutes, 'Workout time (minutes)'),
            const SizedBox(height: 12),
            _numberField(_calories, 'Calories burned (kcal)'),
            const SizedBox(height: 12),
            _numberField(_steps, 'Steps'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today),
              label: Text('Date: ${dateKey(_date)}'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!,
                  style:
                  TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 16),
            FilledButton(onPressed: _submit, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}