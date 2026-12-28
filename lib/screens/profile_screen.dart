import 'package:flutter/material.dart';

import '../core/i18n/lang_controller.dart';
import '../services/supabase_auth_service.dart';
import '../ui/ui_tokens.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.auth});

  final SupabaseAuthService auth;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, int>? _stats;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(_onAuthChanged);
    _loadStats();
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuthChanged);
    super.dispose();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    setState(() {});
    _loadStats();
  }

  Future<void> _loadStats() async {
    final Map<String, int>? stats = await widget.auth.fetchStats();
    if (!mounted) return;
    setState(() => _stats = stats);
  }

  Future<void> _signIn() async {
    if (_busy) return;
    final LangController lang = LangScope.read(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final String? err = await widget.auth.signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err == null
          ? null
          : lang.t('profile.signInError', <String, String>{'error': err});
    });
  }

  Future<void> _signOut() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await widget.auth.signOut();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  Widget _panel(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _stat(String label, String key) {
    final String value = _stats == null ? '-' : '${_stats![key] ?? 0}';
    return _panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Ui.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final LangController lang = LangScope.of(context);
    final SupabaseAuthService auth = widget.auth;
    final bool guest = auth.isGuest;
    final String name = guest
        ? lang.t('profile.guest')
        : (auth.fullName ?? auth.email ?? lang.t('profile.guest'));
    final String initial =
        name.isEmpty ? '?' : name.substring(0, 1).toUpperCase();

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFFE3EEE6), Ui.mist],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, shellInset(context) + 8),
          children: <Widget>[
            Text(
              lang.t('profile.title'),
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: Ui.ink,
              ),
            ),
            const SizedBox(height: 16),
            _panel(
              Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: Ui.accent,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Ui.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Ui.ink,
                          ),
                        ),
                        if (!guest && auth.email != null)
                          Text(
                            auth.email!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(child: _stat(lang.t('profile.spots'), 'spots_added')),
                const SizedBox(width: 12),
                Expanded(
                    child: _stat(lang.t('profile.reports'), 'reports_sent')),
              ],
            ),
            const SizedBox(height: 12),
            _stat(lang.t('profile.updates'), 'updates_made'),
            const SizedBox(height: 12),
            _panel(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    guest
                        ? lang.t('profile.guestNote')
                        : lang.t('profile.signedIn'),
                    style: const TextStyle(color: Colors.black87),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: guest
                        ? FilledButton.icon(
                            onPressed: _busy ? null : _signIn,
                            icon: const Icon(Icons.login),
                            label: Text(lang.t('profile.signInGoogle')),
                          )
                        : OutlinedButton.icon(
                            onPressed: _busy ? null : _signOut,
                            icon: const Icon(Icons.logout),
                            label: Text(lang.t('profile.signOut')),
                          ),
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(color: Colors.red[800], fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              lang.t('profile.about'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }
}
