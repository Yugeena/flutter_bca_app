import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'CompleteProfileScreen.dart';
import 'LoginScreen.dart';
import 'StudentAttendanceScreen.dart';
import 'StudentNoticeScreen.dart';
import 'StudentStudyMaterialsScreen.dart';
import 'app_theme.dart';

class StudentProfileScreen extends StatefulWidget {
  const StudentProfileScreen({super.key});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  bool _loading = true;
  String? _fullName;
  String? _email;
  String? _rollNo;
  int? _semester;
  String? _profilePhotoBase64;

  Map<String, int> _attendanceCountsFromSnapshot(
    QuerySnapshot snapshot,
    int semester,
    String rollNo,
  ) {
    var total = 0;
    var present = 0;

    for (final doc in snapshot.docs) {
      final raw = doc.data();
      if (raw is! Map<String, dynamic>) continue;

      final sem = raw['semester'];
      if (sem != null && sem is num && sem.toInt() != semester) continue;

      final directRoll = raw['rollNo']?.toString().trim();
      final directStatus = raw['status']?.toString().trim().toLowerCase();
      if (directRoll != null && directRoll == rollNo) {
        if (directStatus == 'present' || directStatus == 'absent') {
          total++;
          if (directStatus == 'present') present++;
        }
        continue;
      }

      final statuses = raw['statuses'];
      if (statuses is Map) {
        final status = statuses[rollNo]?.toString().trim().toLowerCase();
        if (status == 'present' || status == 'absent') {
          total++;
          if (status == 'present') present++;
        }
      }
    }

    return {'present': present, 'total': total};
  }

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();

    if (mounted) {
      setState(() {
        _fullName = prefs.getString("studentFullName");
        _email = prefs.getString("studentEmail");
        _rollNo = prefs.getString("studentRollNo");
        _semester = prefs.getInt("studentSemester");
        _profilePhotoBase64 = prefs.getString("studentProfilePhotoBase64");
      });
    }

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('students')
            .doc(uid)
            .get();
        final data = doc.data();
        if (data != null) {
          final name = data['name'] ?? _fullName;
          final email = data['email'] ?? _email;
          final rollNo = data['rollNo'] ?? _rollNo;
          final semester = data['semester'] ?? _semester;
          final photoBase64 = data['photoBase64'] ?? _profilePhotoBase64;

          if (name != null) await prefs.setString("studentFullName", name);
          if (email != null) await prefs.setString("studentEmail", email);
          if (rollNo != null) await prefs.setString("studentRollNo", rollNo);
          if (semester != null) {
            await prefs.setInt("studentSemester", semester);
          }
          if (photoBase64 != null) {
            await prefs.setString("studentProfilePhotoBase64", photoBase64);
          }

          if (mounted) {
            setState(() {
              _fullName = name;
              _email = email;
              _rollNo = rollNo;
              _semester = semester;
              _profilePhotoBase64 = photoBase64;
            });
          }
        }
      } catch (_) {}
    }

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool("isLoggedIn", false);

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Are you sure you want to logout?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _logout();
            },
            child: const Text(
              "Logout",
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("Change Password"),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: currentCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: "Current Password",
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return "Enter your current password";
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: newCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: "New Password",
                        ),
                        validator: (value) {
                          if (value == null || value.trim().length < 6) {
                            return "Password must be at least 6 characters";
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: confirmCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: "Confirm New Password",
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return "Please confirm your new password";
                          }
                          if (value != newCtrl.text) {
                            return "Passwords do not match";
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text("Cancel"),
                ),
                FilledButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;

                          setDialogState(() => isSaving = true);

                          final user = FirebaseAuth.instance.currentUser;
                          if (user == null || user.email == null) {
                            setDialogState(() => isSaving = false);
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    "You are not signed in. Please log in again."),
                              ),
                            );
                            return;
                          }

                          try {
                            final credential = EmailAuthProvider.credential(
                              email: user.email!,
                              password: currentCtrl.text,
                            );
                            await user.reauthenticateWithCredential(credential);
                            await user.updatePassword(newCtrl.text);

                            if (!ctx.mounted) return;
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text("Password updated successfully")),
                            );
                          } on FirebaseAuthException catch (e) {
                            setDialogState(() => isSaving = false);
                            String message = "Could not update password.";
                            if (e.code == 'wrong-password' ||
                                e.code == 'invalid-credential') {
                              message = "Current password is incorrect";
                            } else if (e.code == 'weak-password') {
                              message = "New password is too weak.";
                            } else if (e.code == 'requires-recent-login') {
                              message =
                                  "Please log out and log in again, then retry.";
                            }
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text(message)),
                            );
                          } catch (e) {
                            setDialogState(() => isSaving = false);
                            if (!ctx.mounted) return;
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      "Something went wrong. Please try again.")),
                            );
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text("Save"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _manageNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    bool enabled = prefs.getBool("studentNotificationsEnabled") ?? true;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection('students')
            .doc(uid)
            .get();
        final data = doc.data();
        final fromBackend = data?['notificationsEnabled'];
        if (fromBackend is bool) {
          enabled = fromBackend;
          await prefs.setBool("studentNotificationsEnabled", enabled);
        }
      } catch (_) {}
    }

    bool value = enabled;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text("Notifications"),
              content: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: value,
                title: const Text("Enable notifications"),
                onChanged: (newValue) {
                  setDialogState(() => value = newValue);
                },
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text("Close"),
                ),
                FilledButton(
                  onPressed: () async {
                    await prefs.setBool("studentNotificationsEnabled", value);

                    if (uid != null) {
                      try {
                        await FirebaseFirestore.instance
                            .collection('students')
                            .doc(uid)
                            .set(
                          {'notificationsEnabled': value},
                          SetOptions(merge: true),
                        );
                      } catch (_) {}
                    }

                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          value
                              ? "Notifications enabled"
                              : "Notifications disabled",
                        ),
                      ),
                    );
                  },
                  child: const Text("Save"),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showHelpSupport() async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Help & Support"),
        content: const Text(
          "Contact the college support desk for help with your account, attendance, or study materials.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close"),
          ),
        ],
      ),
    );
  }

  Future<void> _setRollNumber() async {
    final ctrl = TextEditingController(text: _rollNo ?? "");
    bool isSaving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 22,
                right: 22,
                top: 22,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 22,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Set Roll Number",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Used to match your attendance records.",
                    style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: ctrl,
                    decoration: InputDecoration(
                      hintText: "e.g. BCA-5-01",
                      filled: true,
                      fillColor: AppColors.scaffoldBackground,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide:
                            const BorderSide(color: AppColors.primary, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              final value = ctrl.text.trim();
                              if (value.isEmpty) return;

                              setSheetState(() => isSaving = true);

                              final uid =
                                  FirebaseAuth.instance.currentUser?.uid;
                              try {
                                if (uid != null) {
                                  await FirebaseFirestore.instance
                                      .collection('students')
                                      .doc(uid)
                                      .set(
                                    {'rollNo': value},
                                    SetOptions(merge: true),
                                  );
                                }
                                final prefs =
                                    await SharedPreferences.getInstance();
                                await prefs.setString("studentRollNo", value);

                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                _loadProfile();
                              } catch (e) {
                                setSheetState(() => isSaving = false);
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          "Could not save roll number. Try again.")),
                                );
                              }
                            },
                      child: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.5, color: Colors.white),
                            )
                          : const Text(
                              "Save",
                              style: TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final name = _fullName ?? "Student";
    final initial = name.isNotEmpty ? name[0].toUpperCase() : "S";

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              decoration: const BoxDecoration(
                gradient: AppColors.headerGradient,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(28),
                  bottomRight: Radius.circular(28),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    "Profile",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),

            Transform.translate(
              offset: const Offset(0, -30),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 32,
                                backgroundColor: AppColors.primaryTint,
                                backgroundImage: _profilePhotoBase64 != null
                                    ? MemoryImage(
                                        base64Decode(_profilePhotoBase64!))
                                    : null,
                                child: _profilePhotoBase64 == null
                                    ? Text(
                                        initial,
                                        style: const TextStyle(
                                          color: AppColors.primary,
                                          fontSize: 26,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryTint,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: const Text(
                                        "BCA Student",
                                        style: TextStyle(
                                          color: AppColors.primaryDark,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          _InfoRow(
                            icon: Icons.badge_outlined,
                            label: "Roll No.",
                            value: _rollNo ?? "Not set",
                            valueColor: _rollNo == null ? Colors.orange : null,
                            onTap: _setRollNumber,
                          ),
                          _InfoRow(
                            icon: Icons.school_outlined,
                            label: "Semester",
                            value:
                                _semester != null ? "Semester $_semester" : "—",
                          ),
                          _InfoRow(
                            icon: Icons.email_outlined,
                            label: "Email",
                            value: _email ?? "—",
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Row(
                      children: [
                        Expanded(
                          child: StreamBuilder<QuerySnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('attendance')
                                .snapshots(),
                            builder: (context, snapshot) {
                              String value = "--";

                              if (_semester != null &&
                                  _rollNo != null &&
                                  snapshot.hasData) {
                                final counts = _attendanceCountsFromSnapshot(
                                  snapshot.data!,
                                  _semester!,
                                  _rollNo!,
                                );
                                final total = counts['total'] ?? 0;
                                final present = counts['present'] ?? 0;
                                if (total > 0) {
                                  value = "${((present / total) * 100).round()}%";
                                }
                              }

                              return _StatCard(
                                icon: Icons.fact_check_rounded,
                                label: "Attendance",
                                value: value,
                                color: AppColors.success,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const StudentAttendanceScreen(),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: StreamBuilder<QuerySnapshot>(
                            stream: _semester == null
                                ? null
                                : FirebaseFirestore.instance
                                    .collection('materials')
                                    .where('semester', isEqualTo: _semester)
                                    .snapshots(),
                            builder: (context, snapshot) {
                              final value = _semester == null
                                  ? "--"
                                  : "${snapshot.data?.docs.length ?? 0}";

                              return _StatCard(
                                icon: Icons.menu_book_rounded,
                                label: "Materials",
                                value: value,
                                color: AppColors.primary,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const StudentStudyMaterialsScreen(),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: StreamBuilder<QuerySnapshot>(
                            stream: FirebaseFirestore.instance
                                .collection('notices')
                                .snapshots(),
                            builder: (context, snapshot) {
                              final count = snapshot.data?.docs.length ?? 0;

                              return _StatCard(
                                icon: Icons.campaign_rounded,
                                label: "Notices",
                                value: "$count",
                                color: Colors.orange,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const StudentNoticeScreen(),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    _SettingsTile(
                      icon: Icons.edit_note_rounded,
                      title: "Edit Profile",
                      subtitle: "Update your roll number and photo",
                      onTap: () async {
                        final updated = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                const CompleteProfileScreen(isEditMode: true),
                          ),
                        );
                        if (updated == true && mounted) {
                          _loadProfile();
                        }
                      },
                    ),
                    _SettingsTile(
                      icon: Icons.lock_outline_rounded,
                      title: "Change Password",
                      subtitle: "Update your account password",
                      onTap: _changePassword,
                    ),
                    _SettingsTile(
                      icon: Icons.notifications_none_rounded,
                      title: "Notifications",
                      subtitle: "Manage your notification preferences",
                      onTap: _manageNotifications,
                    ),
                    _SettingsTile(
                      icon: Icons.help_outline_rounded,
                      title: "Help & Support",
                      subtitle: "Get help and support",
                      onTap: _showHelpSupport,
                    ),
                    _SettingsTile(
                      icon: Icons.info_outline_rounded,
                      title: "About App",
                      subtitle: "App information and details",
                      onTap: () {
                        showAboutDialog(
                          context: context,
                          applicationName: "PKMC BCA Student App",
                          applicationVersion: "1.0.0",
                          applicationLegalese: "© 2026 PKMC University",
                        );
                      },
                    ),
                    _SettingsTile(
                      icon: Icons.logout_rounded,
                      title: "Logout",
                      subtitle: "Sign out from your account",
                      iconColor: AppColors.danger,
                      titleColor: AppColors.danger,
                      onTap: _confirmLogout,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      "PKMC BCA Student App\nVersion 1.0.0",
                      textAlign: TextAlign.center,
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade500),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;
  final VoidCallback? onTap;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: Colors.grey.shade600),
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(fontSize: 13.5, color: Colors.grey.shade700),
            ),
            const Spacer(),
            Text(
              value,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: valueColor ?? Colors.black87,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded,
                  size: 18, color: Colors.black38),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? titleColor;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.iconColor,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        leading: Icon(icon, color: iconColor ?? AppColors.primary),
        title: Text(
          title,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            color: titleColor ?? Colors.black87,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        trailing:
            const Icon(Icons.chevron_right_rounded, color: Colors.black38),
      ),
    );
  }
}