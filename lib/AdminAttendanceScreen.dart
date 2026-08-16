import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum AttendanceStatus { present, absent, unmarked }

class AdminAttendanceScreen extends StatefulWidget {
  const AdminAttendanceScreen({super.key});

  @override
  State<AdminAttendanceScreen> createState() => _AdminAttendanceScreenState();
}

class _AdminAttendanceScreenState extends State<AdminAttendanceScreen> {
  int selectedSemester = 1;
  DateTime selectedDate = DateTime.now();
  bool _isSaving = false;

  final List<String> semesters = List.generate(8, (i) => "${i + 1}");

  // rollNo -> status, for students currently loaded for this semester/date
  final Map<String, AttendanceStatus> _statuses = {};

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2023),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() {
        selectedDate = picked;
        _statuses.clear();
      });
    }
  }

  String get _dateKey =>
      "${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}";

  String get _docId => "${selectedSemester}_$_dateKey";

  String get _formattedDate {
    const months = [
      "Jan", "Feb", "Mar", "Apr", "May", "Jun",
      "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ];
    return "${selectedDate.day.toString().padLeft(2, '0')} "
        "${months[selectedDate.month - 1]} ${selectedDate.year}";
  }

  Future<void> _loadExistingStatuses() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('attendance')
          .doc(_docId)
          .get();

      if (doc.exists) {
        final data = doc.data();
        final statuses = data?['statuses'] as Map<String, dynamic>?;
        if (statuses != null) {
          setState(() {
            _statuses.clear();
            statuses.forEach((rollNo, status) {
              _statuses[rollNo] = status == 'present'
                  ? AttendanceStatus.present
                  : status == 'absent'
                      ? AttendanceStatus.absent
                      : AttendanceStatus.unmarked;
            });
          });
        }
      }
    } catch (_) {}
  }

  void _markAll(List<String> rollNumbers, AttendanceStatus status) {
    setState(() {
      for (final r in rollNumbers) {
        _statuses[r] = status;
      }
    });
  }

  Future<void> _saveAttendance(List<String> rollNumbers) async {
    setState(() => _isSaving = true);

    final unmarked = rollNumbers
        .where((r) => (_statuses[r] ?? AttendanceStatus.unmarked) == AttendanceStatus.unmarked)
        .length;

    final statusMap = <String, String>{};
    for (final r in rollNumbers) {
      final status = _statuses[r] ?? AttendanceStatus.unmarked;
      if (status != AttendanceStatus.unmarked) {
        statusMap[r] = status == AttendanceStatus.present ? 'present' : 'absent';
      }
    }

    try {
      await FirebaseFirestore.instance.collection('attendance').doc(_docId).set({
        'semester': selectedSemester,
        'date': Timestamp.fromDate(
          DateTime(selectedDate.year, selectedDate.month, selectedDate.day),
        ),
        'statuses': statusMap,
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            unmarked > 0
                ? "Saved. $unmarked student(s) still unmarked."
                : "Attendance saved for ${rollNumbers.length} students.",
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Failed to save attendance. Try again.")),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text("Mark Attendance"),
        backgroundColor: const Color(0xFF1B1F3B),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _DropdownField(
                        label: "Semester",
                        value: selectedSemester.toString(),
                        items: semesters,
                        onChanged: (v) {
                          setState(() {
                            selectedSemester = int.parse(v!);
                            _statuses.clear();
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Date",
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: _pickDate,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF5F7FB),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(_formattedDate,
                                      style: const TextStyle(fontSize: 14)),
                                  const Icon(Icons.calendar_today_rounded,
                                      size: 16, color: Color(0xFF1B1F3B)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('students')
                  .where('semester', isEqualTo: selectedSemester)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text("Something went wrong loading students."));
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final docs = snapshot.data!.docs;
                final students = docs.map((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  return {
                    'name': (data['name'] ?? '').toString(),
                    'rollNo': (data['rollNo'] ?? '').toString(),
                  };
                }).where((s) => s['rollNo']!.isNotEmpty).toList();

                if (docs.isNotEmpty && _statuses.isEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) => _loadExistingStatuses());
                }

                final rollNumbers = students.map((s) => s['rollNo']!).toList();
                final presentCount = rollNumbers.where((r) => _statuses[r] == AttendanceStatus.present).length;
                final absentCount = rollNumbers.where((r) => _statuses[r] == AttendanceStatus.absent).length;

                if (students.isEmpty) {
                  return Center(
                    child: Text(
                      docs.isEmpty
                          ? "No students found for Semester $selectedSemester"
                          : "Students in this semester haven't set a roll number yet.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  );
                }

                return Column(
                  children: [
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _SummaryChip(label: "Present", count: presentCount, color: Colors.green),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _SummaryChip(label: "Absent", count: absentCount, color: Colors.redAccent),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _SummaryChip(label: "Total", count: students.length, color: const Color(0xFF1B1F3B)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _markAll(rollNumbers, AttendanceStatus.present),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Colors.green),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text("Mark all present", style: TextStyle(color: Colors.green)),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _markAll(rollNumbers, AttendanceStatus.absent),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Colors.redAccent),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  child: const Text("Mark all absent", style: TextStyle(color: Colors.redAccent)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
                        itemCount: students.length,
                        itemBuilder: (context, index) {
                          final s = students[index];
                          final rollNo = s['rollNo']!;
                          final name = s['name']!;
                          final status = _statuses[rollNo] ?? AttendanceStatus.unmarked;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: const Color(0xFF1B1F3B).withOpacity(0.1),
                                  child: Text(
                                    name.isNotEmpty ? name[0] : "?",
                                    style: const TextStyle(color: Color(0xFF1B1F3B), fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                                      const SizedBox(height: 2),
                                      Text(rollNo, style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                    ],
                                  ),
                                ),
                                _StatusToggle(
                                  status: status,
                                  onChanged: (newStatus) {
                                    setState(() => _statuses[rollNo] = newStatus);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isSaving ? null : () => _saveAttendance(rollNumbers),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1B1F3B),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22, height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                                  )
                                : const Text(
                                    "Save Attendance",
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _SummaryChip({required this.label, required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: color.withOpacity(0.08), borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Text("$count", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: color)),
        ],
      ),
    );
  }
}

class _StatusToggle extends StatelessWidget {
  final AttendanceStatus status;
  final ValueChanged<AttendanceStatus> onChanged;

  const _StatusToggle({required this.status, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _ToggleIcon(
          icon: Icons.check_circle_rounded,
          isActive: status == AttendanceStatus.present,
          activeColor: Colors.green,
          onTap: () => onChanged(AttendanceStatus.present),
        ),
        const SizedBox(width: 6),
        _ToggleIcon(
          icon: Icons.cancel_rounded,
          isActive: status == AttendanceStatus.absent,
          activeColor: Colors.redAccent,
          onTap: () => onChanged(AttendanceStatus.absent),
        ),
      ],
    );
  }
}

class _ToggleIcon extends StatelessWidget {
  final IconData icon;
  final bool isActive;
  final Color activeColor;
  final VoidCallback onTap;

  const _ToggleIcon({required this.icon, required this.isActive, required this.activeColor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Icon(icon, size: 30, color: isActive ? activeColor : Colors.grey.shade300),
    );
  }
}

class _DropdownField extends StatelessWidget {
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  const _DropdownField({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey.shade700)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF5F7FB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}