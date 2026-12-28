/// Spot last confirmation ke baad itni der tak valid rehta hai, phir khud gayab ho jaata hai.
const Duration spotLifetime = Duration(hours: 1);

/// Freshness: itne minute tak green, uske baad amber, aur recentMinutes ke baad faded.
const int freshMinutes = 10;
const int recentMinutes = 30;
