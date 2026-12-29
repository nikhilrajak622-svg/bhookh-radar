import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';
import '../core/i18n/lang_controller.dart';
import '../core/security/privacy_guard.dart';
import '../core/spot_rules.dart';
import '../models/spot_model.dart';
import '../services/location_service.dart';
import '../ui/glass.dart';

class AddSpotScreen extends StatefulWidget {
  final List<DateTime>? recentSpotCreationTimes;
  final void Function(SpotModel newSpot, DateTime createdAt)? onSpotCreated;

  const AddSpotScreen({
    super.key,
    this.recentSpotCreationTimes,
    this.onSpotCreated,
  });

  @override
  State<AddSpotScreen> createState() => _AddSpotScreenState();
}

class _AddSpotScreenState extends State<AddSpotScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final LocationService _locationService = LocationService();

  SpotCategory _selectedCategory = SpotCategory.chaiSnacks;
  SpotStatus _selectedStatus = SpotStatus.open;
  SpotAlert _selectedAlert = SpotAlert.none;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  bool _isValidCoordinate(double lat, double lng) {
    if (lat.isNaN || lng.isNaN || lat.isInfinite || lng.isInfinite) {
      return false;
    }
    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) {
      return false;
    }
    if (lat == 0.0 && lng == 0.0) {
      return false;
    }
    return true;
  }

  /// Business ke text ki safai: nayi lines rehti hain, control characters hatte hain, 300 akshar tak.
  String _cleanDescription(String input) {
    String t = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    t = t.replaceAll(RegExp(r'[\x00-\x09\x0B-\x1F\x7F]'), '');
    t = t.replaceAll(RegExp(r'[ \t]+'), ' ');
    t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    t = t.trim();
    return t.length <= 300 ? t : t.substring(0, 300).trim();
  }

  Future<void> _handleSaveSpot() async {
    if (_isSaving) return;
    final LangController lang = LangScope.read(context);

    // 1. Check rolling 24-hour spot creation quota
    final ActionLimitResult quotaCheck = PrivacyGuard.canAddNewSpot(
      recentSpotCreationTimes:
          widget.recentSpotCreationTimes ?? const <DateTime>[],
    );
    if (!quotaCheck.allowed) {
      if (!mounted) return;
      setState(() {
        _errorMessage = quotaCheck.message;
      });
      return;
    }

    // 2. Validate form input
    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) {
      return;
    }

    final String cleanName = PrivacyGuard.sanitizeSpotName(
      _nameController.text,
    );
    final String? nameError = PrivacyGuard.validateSpotName(cleanName);
    if (nameError != null) {
      if (!mounted) return;
      setState(() => _errorMessage = nameError);
      return;
    }

    if (_nameController.text != cleanName) {
      _nameController.value = TextEditingValue(
        text: cleanName,
        selection: TextSelection.collapsed(offset: cleanName.length),
      );
    }
    final String cleanDescription = _cleanDescription(_descController.text);

    if (!mounted) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    // 3. Fetch live GPS location so spot is pinned accurately where user stands
    final LocationResult locResult =
        await _locationService.getCurrentLocation();
    if (!mounted) return;

    final Position? pos = locResult.position;
    if (!locResult.isSuccess ||
        pos == null ||
        !_isValidCoordinate(pos.latitude, pos.longitude)) {
      setState(() {
        _isSaving = false;
        _errorMessage = locResult.message ?? lang.t('add.gpsError');
      });
      return;
    }

    final DateTime nowUtc = DateTime.now().toUtc();
    final String uniqueId = 'spot_${nowUtc.microsecondsSinceEpoch}';
    final SpotModel createdSpot = SpotModel(
      id: uniqueId,
      name: cleanName,
      category: _selectedCategory,
      latitude: pos.latitude,
      longitude: pos.longitude,
      currentStatus: _selectedStatus,
      confidenceScore: 1,
      activeAlert: _selectedAlert,
      lastVerifiedAt: nowUtc,
      expiresAt: nowUtc.add(spotLifetime),
      distanceMeters: 0.0,
      description: cleanDescription,
    );

    setState(() => _isSaving = false);

    widget.onSpotCreated?.call(createdSpot, nowUtc);

    if (!mounted) return;
    Navigator.of(context).pop(createdSpot);
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: color),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white54),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.10),
      counterStyle: const TextStyle(color: Colors.white54),
      errorStyle: const TextStyle(color: Color(0xFFFFB4AB)),
      border: border(Colors.white24),
      enabledBorder: border(Colors.white24),
      focusedBorder: border(Colors.white70),
      errorBorder: border(const Color(0xFFFFB4AB)),
      focusedErrorBorder: border(const Color(0xFFFFB4AB)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);

    return GlassPage(
      title: lang.t('add.title'),
      children: <Widget>[
        Form(
          key: _formKey,
          child: Glass(
            radius: 26,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _label(lang.t('add.name')),
                TextFormField(
                  controller: _nameController,
                  enabled: !_isSaving,
                  maxLength: 50,
                  style: const TextStyle(color: Colors.white),
                  cursorColor: Colors.white,
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDecoration(lang.t('add.nameHint')),
                  validator: (String? value) {
                    return PrivacyGuard.validateSpotName(value ?? '');
                  },
                ),
                _label(lang.t('add.category')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SpotCategory.values.map((SpotCategory cat) {
                    return GlassChip(
                      label: lang.categoryLabel(cat),
                      selected: _selectedCategory == cat,
                      onTap: _isSaving
                          ? null
                          : () {
                              if (!mounted) return;
                              setState(() => _selectedCategory = cat);
                            },
                    );
                  }).toList(),
                ),
                _label(lang.t('add.business')),
                TextFormField(
                  controller: _descController,
                  enabled: !_isSaving,
                  maxLength: 300,
                  minLines: 3,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(color: Colors.white),
                  cursorColor: Colors.white,
                  decoration: _fieldDecoration(lang.t('add.businessHint')),
                ),
                _label(lang.t('add.status')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <SpotStatus>[
                    SpotStatus.open,
                    SpotStatus.closingSoon,
                    SpotStatus.closed,
                  ].map((SpotStatus st) {
                    return GlassChip(
                      label: lang.statusLabel(st),
                      selected: _selectedStatus == st,
                      onTap: _isSaving
                          ? null
                          : () {
                              if (!mounted) return;
                              setState(() => _selectedStatus = st);
                            },
                    );
                  }).toList(),
                ),
                _label(lang.t('add.alert')),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SpotAlert.values.map((SpotAlert alert) {
                    return GlassChip(
                      label: lang.alertChip(alert),
                      selected: _selectedAlert == alert,
                      onTap: _isSaving
                          ? null
                          : () {
                              if (!mounted) return;
                              setState(() => _selectedAlert = alert);
                            },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                Text(
                  lang.t('add.note', <String, String>{
                    'max': '${AppConstants.maxNewSpotsPerDay}',
                  }),
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  child: _errorMessage == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: Colors.red.withValues(alpha: 0.22),
                              border: Border.all(
                                color: const Color(0xFFFFB4AB),
                              ),
                            ),
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: GlassButton(
                    label:
                        _isSaving ? lang.t('add.saving') : lang.t('add.save'),
                    icon: Icons.check,
                    selected: true,
                    busy: _isSaving,
                    onPressed: _isSaving ? null : _handleSaveSpot,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
