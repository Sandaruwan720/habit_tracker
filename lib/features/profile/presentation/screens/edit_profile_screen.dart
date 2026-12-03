import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../../core/providers/profile_provider.dart';
import '../../../../theme/app_colors.dart';
import '../../data/services/avatar_image_service.dart';
import '../../domain/entities/user_profile_entity.dart';
import '../widgets/avatar_crop_dialog.dart';
import '../widgets/user_avatar.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.imageService});

  final AvatarImageService? imageService;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final AvatarImageService _imageService;

  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _countryCtrl;
  late final TextEditingController _motivationCtrl;

  DateTime? _dateOfBirth;
  String? _gender;
  bool _dirty = false;
  bool _saving = false;
  bool _pickingAvatar = false;
  UserProfileEntity? _initial;

  static const List<String> _genderOptions = [
    'Prefer not to say',
    'Female',
    'Male',
    'Non-binary',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _imageService = widget.imageService ?? AvatarImageService();
    final profile = context.read<ProfileProvider>().profile;
    _initial = profile;
    _fullNameCtrl = TextEditingController(text: profile?.fullName ?? '');
    _displayNameCtrl = TextEditingController(text: profile?.displayName ?? '');
    _usernameCtrl = TextEditingController(text: profile?.username ?? '');
    _bioCtrl = TextEditingController(text: profile?.bio ?? '');
    _phoneCtrl = TextEditingController(text: profile?.phoneNumber ?? '');
    _countryCtrl = TextEditingController(text: profile?.country ?? '');
    _motivationCtrl =
        TextEditingController(text: profile?.motivationStatement ?? '');
    _dateOfBirth = profile?.dateOfBirth;
    _gender = profile?.gender;

    for (final ctrl in [
      _fullNameCtrl,
      _displayNameCtrl,
      _usernameCtrl,
      _bioCtrl,
      _phoneCtrl,
      _countryCtrl,
      _motivationCtrl,
    ]) {
      ctrl.addListener(() {
        if (!_dirty) setState(() => _dirty = true);
      });
    }
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _displayNameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    _phoneCtrl.dispose();
    _countryCtrl.dispose();
    _motivationCtrl.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscardIfDirty() async {
    if (!_dirty) return true;
    final c = context.appColors;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
        title: Text(
          'Discard unsaved changes?',
          style: GoogleFonts.plusJakartaSans(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'You have edited your profile. Leaving now will discard your unsaved changes.',
          style: GoogleFonts.plusJakartaSans(color: c.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Keep Editing',
                style: GoogleFonts.plusJakartaSans(color: c.accent)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Discard',
                style: GoogleFonts.plusJakartaSans(
                    color: c.error, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = context.read<ProfileProvider>();
    final current = provider.profile ?? _initial;
    if (current == null) return;

    setState(() => _saving = true);
    try {
      String? trimOrNull(String v) => v.trim().isEmpty ? null : v.trim();
      final updated = current.copyWith(
        fullName: trimOrNull(_fullNameCtrl.text),
        clearFullName: trimOrNull(_fullNameCtrl.text) == null,
        displayName: trimOrNull(_displayNameCtrl.text),
        clearDisplayName: trimOrNull(_displayNameCtrl.text) == null,
        username: trimOrNull(_usernameCtrl.text)?.toLowerCase(),
        clearUsername: trimOrNull(_usernameCtrl.text) == null,
        bio: trimOrNull(_bioCtrl.text),
        clearBio: trimOrNull(_bioCtrl.text) == null,
        dateOfBirth: _dateOfBirth,
        clearDateOfBirth: _dateOfBirth == null,
        gender: _gender,
        clearGender: _gender == null || _gender == 'Prefer not to say',
        phoneNumber: trimOrNull(_phoneCtrl.text),
        clearPhoneNumber: trimOrNull(_phoneCtrl.text) == null,
        country: trimOrNull(_countryCtrl.text),
        clearCountry: trimOrNull(_countryCtrl.text) == null,
        motivationStatement: trimOrNull(_motivationCtrl.text),
        clearMotivationStatement: trimOrNull(_motivationCtrl.text) == null,
      );
      await provider.updateProfile(updated);
      if (!mounted) return;
      _dirty = false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Profile saved locally and queued for sync.'),
          backgroundColor: context.appColors.completion,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to save profile locally. Please try again.'),
          backgroundColor: context.appColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showAvatarOptions() async {
    final c = context.appColors;
    final profile = context.read<ProfileProvider>().profile;
    final hasAvatar = profile?.hasAvatar ?? false;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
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
                leading: Icon(Icons.photo_library_outlined, color: c.accent),
                title: Text(
                  hasAvatar ? 'Replace from Gallery' : 'Choose from Gallery',
                  style: GoogleFonts.plusJakartaSans(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickAndCropAvatar(ImageSource.gallery);
                },
              ),
              if (!kIsWeb)
                ListTile(
                  leading: Icon(Icons.camera_alt_outlined, color: c.accent),
                  title: Text(
                    'Take Photo with Camera',
                    style: GoogleFonts.plusJakartaSans(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _pickAndCropAvatar(ImageSource.camera);
                  },
                ),
              if (profile?.localAvatarBytesBase64 != null &&
                  profile!.localAvatarBytesBase64!.isNotEmpty)
                ListTile(
                  leading: Icon(Icons.crop_rounded, color: c.textSecondary),
                  title: Text(
                    'Crop & Reposition Current Photo',
                    style: GoogleFonts.plusJakartaSans(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _reCropExisting(profile.localAvatarBytesBase64!);
                  },
                ),
              if (hasAvatar)
                ListTile(
                  leading: Icon(Icons.delete_outline_rounded, color: c.error),
                  title: Text(
                    'Remove Photo & Restore Initials',
                    style: GoogleFonts.plusJakartaSans(
                      color: c.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _removeAvatar();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndCropAvatar(ImageSource source) async {
    setState(() => _pickingAvatar = true);
    try {
      final raw = await _imageService.pickImageBytes(source: source);
      if (!mounted || raw == null) return;
      final cropped = await AvatarCropDialog.show(
        context,
        sourceBytes: raw,
        imageService: _imageService,
      );
      if (!mounted || cropped == null) return;
      await context.read<ProfileProvider>().saveAvatarBytes(cropped);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Profile photo saved locally.'),
          backgroundColor: context.appColors.completion,
        ),
      );
    } on AvatarSelectionException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: context.appColors.error,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to update profile photo right now.'),
          backgroundColor: context.appColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  Future<void> _reCropExisting(String b64) async {
    setState(() => _pickingAvatar = true);
    try {
      final raw = base64Decode(b64);
      final cropped = await AvatarCropDialog.show(
        context,
        sourceBytes: raw,
        imageService: _imageService,
      );
      if (!mounted || cropped == null) return;
      await context.read<ProfileProvider>().saveAvatarBytes(cropped);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to crop profile photo.'),
          backgroundColor: context.appColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  Future<void> _removeAvatar() async {
    setState(() => _pickingAvatar = true);
    try {
      await context.read<ProfileProvider>().removeAvatar();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Profile photo removed. Restored default avatar.'),
          backgroundColor: context.appColors.completion,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Unable to remove profile photo.'),
          backgroundColor: context.appColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final initial =
        _dateOfBirth ?? DateTime(now.year - 25, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1920),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        _dateOfBirth = picked;
        _dirty = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.appColors;
    final profile = context.watch<ProfileProvider>().profile;

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscardIfDirty();
        if (discard && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(
          backgroundColor: c.background,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            icon: Icon(Icons.arrow_back_rounded, color: c.textPrimary),
            onPressed: () async {
              final discard = await _confirmDiscardIfDirty();
              if (discard && context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          title: Text(
            'Edit Profile',
            style: GoogleFonts.plusJakartaSans(
              color: c.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.accent,
                        ),
                      )
                    : Text(
                        'Save',
                        style: GoogleFonts.plusJakartaSans(
                          color: c.accent,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  // Avatar section
                  Center(
                    child: Column(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            UserAvatar(
                              profile: profile,
                              fallbackName: _fullNameCtrl.text.isNotEmpty
                                  ? _fullNameCtrl.text
                                  : (profile?.effectiveName ?? 'User'),
                              size: 92,
                              showEditBadge: true,
                              onTap: _pickingAvatar ? null : _showAvatarOptions,
                            ),
                            if (_pickingAvatar)
                              Container(
                                width: 92,
                                height: 92,
                                decoration: const BoxDecoration(
                                  color: Colors.black45,
                                  shape: BoxShape.circle,
                                ),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: _pickingAvatar ? null : _showAvatarOptions,
                          icon: Icon(Icons.photo_camera_outlined,
                              size: 16, color: c.accent),
                          label: Text(
                            profile?.hasAvatar == true
                                ? 'Change Profile Photo'
                                : 'Upload Profile Photo',
                            style: GoogleFonts.plusJakartaSans(
                              color: c.accent,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  _buildField(
                    label: 'Full Name',
                    controller: _fullNameCtrl,
                    hint: 'e.g. Alex Fernando',
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Please enter your full name.';
                      if (trimmed.length < 2) return 'Name must be at least 2 characters.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _buildField(
                    label: 'Display Name',
                    controller: _displayNameCtrl,
                    hint: 'Shown in greetings (optional)',
                  ),
                  const SizedBox(height: 14),
                  _buildField(
                    label: 'Username',
                    controller: _usernameCtrl,
                    hint: 'e.g. alex_habits',
                    prefixText: '@',
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return null;
                      if (!RegExp(r'^[a-zA-Z0-9_]{3,24}$').hasMatch(trimmed)) {
                        return 'Use 3–24 letters, numbers, or underscores.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _buildField(
                    label: 'Short Bio',
                    controller: _bioCtrl,
                    hint: 'A short note about your routine',
                    maxLines: 3,
                    maxLength: 180,
                  ),
                  const SizedBox(height: 14),
                  _buildField(
                    label: 'Personal Motivation / Goal Statement (Optional)',
                    controller: _motivationCtrl,
                    hint: 'Why your daily habits matter to you',
                    maxLines: 2,
                    maxLength: 160,
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'OPTIONAL & PRIVATE DETAILS',
                    style: GoogleFonts.plusJakartaSans(
                      color: c.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Date of Birth selector
                  InkWell(
                    onTap: _pickBirthDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: _inputDecoration(context, 'Date of Birth'),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _dateOfBirth != null
                                ? '${_dateOfBirth!.year}-${_dateOfBirth!.month.toString().padLeft(2, '0')}-${_dateOfBirth!.day.toString().padLeft(2, '0')}'
                                : 'Not set',
                            style: GoogleFonts.plusJakartaSans(
                              color: _dateOfBirth != null
                                  ? c.textPrimary
                                  : c.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_dateOfBirth != null)
                                IconButton(
                                  tooltip: 'Clear date of birth',
                                  icon: Icon(Icons.clear_rounded,
                                      size: 18, color: c.textMuted),
                                  onPressed: () => setState(() {
                                    _dateOfBirth = null;
                                    _dirty = true;
                                  }),
                                ),
                              Icon(Icons.calendar_today_outlined,
                                  size: 18, color: c.textSecondary),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Gender selector
                  DropdownButtonFormField<String>(
                    initialValue: _genderOptions.contains(_gender) ? _gender : null,
                    decoration: _inputDecoration(context, 'Gender (Optional)'),
                    dropdownColor: c.surfaceElevated,
                    items: _genderOptions
                        .map((g) => DropdownMenuItem(
                              value: g,
                              child: Text(
                                g,
                                style: GoogleFonts.plusJakartaSans(
                                  color: c.textPrimary,
                                  fontSize: 14,
                                ),
                              ),
                            ))
                        .toList(),
                    onChanged: (val) => setState(() {
                      _gender = val;
                      _dirty = true;
                    }),
                  ),
                  const SizedBox(height: 14),

                  _buildField(
                    label: 'Phone Number (Optional)',
                    controller: _phoneCtrl,
                    hint: '+1 555 010 9999',
                    keyboardType: TextInputType.phone,
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return null;
                      if (!RegExp(r'^[+0-9()\-\s]{7,20}$').hasMatch(trimmed)) {
                        return 'Enter a valid phone number.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  _buildField(
                    label: 'Country or Region (Optional)',
                    controller: _countryCtrl,
                    hint: 'e.g. Sri Lanka',
                  ),
                  const SizedBox(height: 24),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving
                              ? null
                              : () async {
                                  final discard = await _confirmDiscardIfDirty();
                                  if (discard && context.mounted) {
                                    Navigator.of(context).pop();
                                  }
                                },
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            side: BorderSide(color: c.border),
                            foregroundColor: c.textPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'Cancel',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: _saving ? null : _save,
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            backgroundColor: c.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  'Save Changes',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(BuildContext context, String label) {
    final c = context.appColors;
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.plusJakartaSans(color: c.textSecondary, fontSize: 13),
      filled: true,
      fillColor: c.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
    );
  }

  Widget _buildField({
    required String label,
    required TextEditingController controller,
    String? hint,
    String? prefixText,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    final c = context.appColors;
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      validator: validator,
      style: GoogleFonts.plusJakartaSans(color: c.textPrimary, fontSize: 14),
      decoration: _inputDecoration(context, label).copyWith(
        hintText: hint,
        hintStyle: GoogleFonts.plusJakartaSans(color: c.textMuted, fontSize: 13),
        prefixText: prefixText,
        prefixStyle: GoogleFonts.plusJakartaSans(color: c.textSecondary),
      ),
    );
  }
}
