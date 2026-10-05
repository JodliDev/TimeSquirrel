/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}