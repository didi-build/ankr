// The server reads the screens share, named once so every screen uses the same cache key
// (src/app/queries.ts on the web).

import '../core/local_time.dart';
import '../core/routines.dart';
import 'api.dart';
import 'data_cache.dart';
import 'models.dart';

/// How far back Days looks, in days.
const daysBack = 28;

/// One day's entries (Today).
Query<DayView> dayQuery(AnkrApi api, String day) => Query(
  key: 'day:$day',
  fetch: () => api.getJson('/api/days/$day'),
  decode: (json) => DayView.fromJson(json! as Json),
);

/// The last [daysBack] days up to [today] (Days).
Query<List<DayView>> recentDaysQuery(AnkrApi api, String today) {
  final from = addDays(today, -(daysBack - 1));
  return Query(
    key: 'days:$from:$today',
    fetch: () => api.getJson('/api/days?from=$from&to=$today'),
    decode: (json) => [
      for (final d in (json! as Json)['days'] as List<dynamic>)
        DayView.fromJson(d as Json),
    ],
  );
}

/// The settings, with the nudge settings (My rhythm).
Query<SettingsView> settingsQuery(AnkrApi api) => Query(
  key: 'settings',
  fetch: () => api.getJson('/api/settings'),
  decode: (json) => SettingsView.fromJson(json! as Json),
);

/// Who is signed in (the person button and the Account sheet).
Query<AccountView> accountQuery(AnkrApi api) => Query(
  key: 'account',
  fetch: () => api.getJson('/api/account'),
  decode: (json) => AccountView.fromJson(json! as Json),
);

/// The wake alarm and commitments (ADR 0031); the defaults until they are set.
Query<Routines> routinesQuery(AnkrApi api) => Query(
  key: 'routines',
  fetch: () => api.getJson('/api/routines'),
  decode: routinesFrom,
);

/// One day's alarm runs (ADR 0031): Today's wake and commitment rows.
Query<List<DayRun>> runsQuery(AnkrApi api, String day) =>
    _runs(api, 'runs:$day', day, day);

/// The last [daysBack] days' alarm runs up to [today] (Looking back).
Query<List<DayRun>> recentRunsQuery(AnkrApi api, String today) {
  final from = addDays(today, -(daysBack - 1));
  return _runs(api, 'runs:$from:$today', from, today);
}

Query<List<DayRun>> _runs(AnkrApi api, String key, String from, String to) =>
    Query(
      key: key,
      fetch: () => api.getJson('/api/runs?from=$from&to=$to'),
      decode: (json) => [
        for (final r in ((json! as Json)['runs'] as List<dynamic>? ?? const []))
          ?DayRun.fromJson(r),
      ],
    );
