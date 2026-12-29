/// Spot last confirmation ke baad itni der tak valid rehta hai, phir khud gayab ho jaata hai.
const Duration spotLifetime = Duration(hours: 12);

/// Freshness: 10 min tak green, 2 ghante tak recent, uske baad faded.
const int freshMinutes = 10;
const int recentMinutes = 120;
