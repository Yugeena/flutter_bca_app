import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class StudentStudyMaterialsScreen extends StatefulWidget {
  const StudentStudyMaterialsScreen({super.key});

  @override
  State<StudentStudyMaterialsScreen> createState() =>
      _StudentStudyMaterialsScreenState();
}

class _StudentStudyMaterialsScreenState
    extends State<StudentStudyMaterialsScreen> {
  int? _semester;
  bool _loading = true;

  final CollectionReference _materialsRef =
      FirebaseFirestore.instance.collection('materials');

  @override
  void initState() {
    super.initState();
    _loadSemester();
  }

  Future<void> _loadSemester() async {
    final prefs = await SharedPreferences.getInstance();
    int? semester = prefs.getInt('studentSemester');

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('students')
            .doc(uid)
            .get();
        final data = doc.data();
        if (data != null && data['semester'] is num) {
          semester = (data['semester'] as num).toInt();
          await prefs.setInt('studentSemester', semester);
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _semester = semester;
      _loading = false;
    });
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open material link')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text('Study Materials'),
        backgroundColor: const Color(0xFF1B1F3B),
        foregroundColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'Study Materials',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B1F3B),
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Download and review your learning resources',
                        style: TextStyle(fontSize: 14, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_semester == null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Text(
                      'Semester not set yet. Complete your profile first.',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                  )
                else
                  StreamBuilder<QuerySnapshot>(
                    stream: _materialsRef
                        .where('semester', isEqualTo: _semester)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Text(
                            'Something went wrong loading materials.',
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        );
                      }

                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final docs = snapshot.data?.docs ?? [];
                      final materials = docs.map((doc) {
                        final data = doc.data() as Map<String, dynamic>;
                        return _MaterialItem(
                          title: (data['title'] ?? '').toString(),
                          subtitle: (data['category'] ?? '').toString(),
                          icon: _iconForCategory((data['category'] ?? '').toString()),
                          link: (data['driveLink'] ?? '').toString(),
                        );
                      }).toList();

                      if (materials.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Text(
                            'No materials added yet for your semester.',
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        );
                      }

                      return Column(
                        children: materials
                            .map((item) => Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: Colors.grey.shade200),
                                  ),
                                  child: InkWell(
                                    onTap: item.link.isEmpty
                                        ? null
                                        : () => _openLink(item.link),
                                    borderRadius: BorderRadius.circular(14),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(10),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1B1F3B)
                                                .withOpacity(0.08),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Icon(
                                              item.icon,
                                              color: const Color(0xFF1B1F3B)),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                item.subtitle.isEmpty
                                                    ? 'Material'
                                                    : item.subtitle,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: Colors.grey.shade700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (item.link.isNotEmpty)
                                          const Icon(
                                            Icons.open_in_new_rounded,
                                            size: 18,
                                            color: Colors.black45,
                                          ),
                                      ],
                                    ),
                                  ),
                                ))
                            .toList(),
                      );
                    },
                  ),
              ],
            ),
    );
  }

  IconData _iconForCategory(String category) {
    final normalized = category.trim().toLowerCase();
    switch (normalized) {
      case 'syllabus':
        return Icons.description_rounded;
      case 'lecture notes':
        return Icons.edit_note_rounded;
      case 'slides / ppt':
        return Icons.slideshow_rounded;
      case 'assignments':
        return Icons.assignment_rounded;
      case 'previous question papers':
        return Icons.quiz_rounded;
      default:
        return Icons.description_rounded;
    }
  }
}

class _MaterialItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final String link;

  const _MaterialItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.link = '',
  });
}