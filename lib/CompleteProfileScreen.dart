import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'HomeScreen.dart';

class CompleteProfileScreen extends StatefulWidget {
  final bool isEditMode;

  const CompleteProfileScreen({super.key, this.isEditMode = false});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _rollNoController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  File? _localPhotoFile; // newly picked, not yet saved
  String? _photoBase64; // already-saved photo from Firestore
  bool _removePhotoRequested = false;
  bool _isSaving = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadExistingProfile();
  }

  @override
  void dispose() {
    _rollNoController.dispose();
    super.dispose();
  }

  Future<void> _loadExistingProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    if (mounted) {
      setState(() {
        _rollNoController.text = prefs.getString('studentRollNo') ?? '';
        _photoBase64 = prefs.getString('studentProfilePhotoBase64');
      });
    }

    if (uid == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('students')
          .doc(uid)
          .get();
      final data = doc.data();
      if (data != null && mounted) {
        setState(() {
          _rollNoController.text = data['rollNo'] ?? _rollNoController.text;
          _photoBase64 = data['photoBase64'] ?? _photoBase64;
        });
      }
    } catch (_) {}

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 60,
      maxWidth: 512,
      maxHeight: 512,
    );
    if (picked == null) return;

    if (!mounted) return;
    setState(() {
      _localPhotoFile = File(picked.path);
      _removePhotoRequested = false;
    });
  }

  void _removePhoto() {
    setState(() {
      _localPhotoFile = null;
      _photoBase64 = null;
      _removePhotoRequested = true;
    });
  }

  Future<void> _showPhotoPicker() async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _pickImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take a photo'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await _pickImage(ImageSource.camera);
                },
              ),
              if (_localPhotoFile != null || _photoBase64 != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Remove photo'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _removePhoto();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are not signed in. Please log in again.')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      String? finalPhotoBase64 = _photoBase64;

      if (_localPhotoFile != null) {
        final bytes = await _localPhotoFile!.readAsBytes();
        if (bytes.lengthInBytes > 700000) {
          if (!mounted) return;
          setState(() => _isSaving = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Photo is too large. Please pick a smaller image.')),
          );
          return;
        }
        finalPhotoBase64 = base64Encode(bytes);
      } else if (_removePhotoRequested) {
        finalPhotoBase64 = null;
      }

      final rollNo = _rollNoController.text.trim();

      await FirebaseFirestore.instance.collection('students').doc(uid).set({
        'rollNo': rollNo,
        'photoBase64': finalPhotoBase64,
        'profileCompleted': true,
      }, SetOptions(merge: true));

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('studentRollNo', rollNo);
      await prefs.setBool('studentProfileCompleted', true);
      if (finalPhotoBase64 != null) {
        await prefs.setString('studentProfilePhotoBase64', finalPhotoBase64);
      } else {
        await prefs.remove('studentProfilePhotoBase64');
      }

      if (!mounted) return;
      setState(() => _isSaving = false);

      if (widget.isEditMode) {
        Navigator.pop(context, true);
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const StudentHomePage()),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save profile. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isEditMode ? 'Edit Profile' : 'Complete Your Profile';
    final buttonText = widget.isEditMode ? 'Save Changes' : 'Save & Continue';

    ImageProvider? avatarImage;
    if (_localPhotoFile != null) {
      avatarImage = FileImage(_localPhotoFile!);
    } else if (_photoBase64 != null) {
      avatarImage = MemoryImage(base64Decode(_photoBase64!));
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B1F3B),
        foregroundColor: Colors.white,
        title: Text(title),
        elevation: 0,
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isEditMode
                            ? 'Update your roll number and photo below.'
                            : 'Please add your roll number and optional profile photo to continue.',
                        style: const TextStyle(fontSize: 15, color: Colors.black54),
                      ),
                      const SizedBox(height: 22),
                      Center(
                        child: GestureDetector(
                          onTap: _showPhotoPicker,
                          child: CircleAvatar(
                            radius: 46,
                            backgroundColor:
                                const Color(0xFF1B1F3B).withOpacity(0.12),
                            backgroundImage: avatarImage,
                            child: avatarImage == null
                                ? const Icon(Icons.add_a_photo_outlined,
                                    size: 30, color: Color(0xFF1B1F3B))
                                : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: _showPhotoPicker,
                          child: const Text('Add / Change Photo'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Roll Number',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _rollNoController,
                        textCapitalization: TextCapitalization.characters,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your roll number';
                          }
                          return null;
                        },
                        decoration: InputDecoration(
                          hintText: 'e.g. BCA-5-01',
                          prefixIcon: const Icon(Icons.badge_outlined),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: ElevatedButton(
                          onPressed: _isSaving ? null : _saveProfile,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1B1F3B),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2.5, color: Colors.white),
                                )
                              : Text(buttonText,
                                  style: const TextStyle(
                                      fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}