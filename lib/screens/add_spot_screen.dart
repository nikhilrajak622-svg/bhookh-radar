import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';
import '../core/security/privacy_guard.dart';
import '../models/spot_model.dart';
import '../services/location_service.dart';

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
  final LocationService _locationService = LocationService();

  SpotCategory _selectedCategory = SpotCategory.chaiSnacks;
  SpotStatus _selectedStatus = SpotStatus.open;
  SpotAlert _selectedAlert = SpotAlert.none;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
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

  Future<void> _handleSaveSpot() async {
    if (_isSaving) return;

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
        _errorMessage = locResult.message ??
            'Valid GPS location nahi mil paayi. Location/GPS check karke dobara try karein.';
      });
      return;
    }

    final DateTime nowUtc = DateTime.now().toUtc();
    final DateTime expiryUtc = _selectedStatus == SpotStatus.closed
        ? nowUtc.add(const Duration(hours: 4))
        : nowUtc.add(
            const Duration(hours: AppConstants.spotStatusExpiryHours),
          );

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
      expiresAt: expiryUtc,
      distanceMeters: 0.0,
    );

    setState(() => _isSaving = false);

    widget.onSpotCreated?.call(createdSpot, nowUtc);

    if (!mounted) return;
    Navigator.of(context).pop(createdSpot);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Naya Spot Add Karein')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Spot Ka Naam',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameController,
                enabled: !_isSaving,
                maxLength: 50,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'e.g., Station Gate Chai & Paratha',
                  border: OutlineInputBorder(),
                ),
                validator: (String? value) {
                  return PrivacyGuard.validateSpotName(value ?? '');
                },
              ),
              const SizedBox(height: 16),
              Text(
                'Food / Shop Category',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: SpotCategory.values.map((SpotCategory cat) {
                  return ChoiceChip(
                    label: Text(cat.label),
                    selected: _selectedCategory == cat,
                    onSelected: _isSaving
                        ? null
                        : (bool selected) {
                            if (!selected || !mounted) return;
                            setState(() => _selectedCategory = cat);
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text(
                'Abhi Ka Status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <SpotStatus>[
                  SpotStatus.open,
                  SpotStatus.closingSoon,
                  SpotStatus.closed,
                ].map((SpotStatus st) {
                  return ChoiceChip(
                    label: Text(st.label),
                    selected: _selectedStatus == st,
                    onSelected: _isSaving
                        ? null
                        : (bool selected) {
                            if (!selected || !mounted) return;
                            setState(() => _selectedStatus = st);
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              Text(
                'Alert Tag (Optional)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: SpotAlert.values.map((SpotAlert alert) {
                  final String label = switch (alert) {
                    SpotAlert.none => 'No Alert',
                    SpotAlert.policeRound => 'Police Round',
                    SpotAlert.heavyRush => 'Heavy Rush',
                  };
                  return ChoiceChip(
                    label: Text(label),
                    selected: _selectedAlert == alert,
                    onSelected: _isSaving
                        ? null
                        : (bool selected) {
                            if (!selected || !mounted) return;
                            setState(() => _selectedAlert = alert);
                          },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                'Note: Spot aapki current GPS location par pin hoga aur max ${AppConstants.maxNewSpotsPerDay} spots/24h add kiye ja sakte hain.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (_errorMessage != null) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.red.withValues(alpha: 0.12),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(
                      color: Colors.red[800],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _handleSaveSpot,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save),
                  label: Text(_isSaving ? 'Saving...' : 'Spot Save Karein'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
