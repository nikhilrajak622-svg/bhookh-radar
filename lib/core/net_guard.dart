import 'dart:async';
import 'dart:math';

/// Har server call ke liye sabse lamba intezaar.
const Duration apiTimeout = Duration(seconds: 12);

/// Kisi bhi server call par timeout lagao (app atka nahi rahega).
Future<T> withTimeout<T>(Future<T> future) => future.timeout(apiTimeout);

/// Bahut saare events ko ek hi kaam mein jod deta hai (jaise realtime ki baarish).
class Debouncer {
  Debouncer(this.delay);

  final Duration delay;
  Timer? _timer;

  void run(void Function() action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void dispose() => _timer?.cancel();
}

/// Server baar baar fail ho raha ho to kuch der usse tang mat karo.
/// 3 fail ke baad 20 sec rukta hai, phir 40, 80... (max 5 min). Ek success par reset.
class CircuitBreaker {
  CircuitBreaker({this.failureThreshold = 3});

  final int failureThreshold;
  int _failures = 0;
  Duration _openFor = const Duration(seconds: 20);
  DateTime? _openUntil;

  bool get allowRequest {
    final DateTime? until = _openUntil;
    return until == null || DateTime.now().isAfter(until);
  }

  void recordSuccess() {
    _failures = 0;
    _openUntil = null;
    _openFor = const Duration(seconds: 20);
  }

  void recordFailure() {
    _failures++;
    if (_failures >= failureThreshold) {
      _openUntil = DateTime.now().add(_openFor);
      final int next = _openFor.inSeconds * 2;
      _openFor = Duration(seconds: next > 300 ? 300 : next);
    }
  }
}

/// Random UUID v4: ek hi request dobara bhejne par server duplicate nahi banata.
String newRequestId() {
  final Random r = Random.secure();
  final List<int> b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String h(int i) => b[i].toRadixString(16).padLeft(2, '0');
  return '${h(0)}${h(1)}${h(2)}${h(3)}-${h(4)}${h(5)}-${h(6)}${h(7)}-'
      '${h(8)}${h(9)}-${h(10)}${h(11)}${h(12)}${h(13)}${h(14)}${h(15)}';
}
