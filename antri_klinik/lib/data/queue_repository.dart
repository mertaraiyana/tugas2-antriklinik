import '../models/queue_status.dart';
import 'api_client.dart';
import 'location_service.dart';

abstract class QueueRepository {
  Future<QueueTicket> takeQueueTicket(String patientName, int currentServing);
}

class _CachedWeather {
  const _CachedWeather(this.weather, this.fetchedAt);

  final WeatherInfo weather;
  final DateTime fetchedAt;

  bool isFresh(Duration ttl) => DateTime.now().difference(fetchedAt) < ttl;
}

class RemoteQueueRepository implements QueueRepository {
  RemoteQueueRepository(
    this._api,
    this._locationService, {
    this.weatherCacheTtl = const Duration(minutes: 10),
  });

  final ApiClient _api;
  final LocationService _locationService;
  final Duration weatherCacheTtl;

  final Map<String, _CachedWeather> _weatherCache = {};
  String? lastLocationWarning;

  String _cacheKey(double lat, double lon) =>
      '${lat.toStringAsFixed(2)},${lon.toStringAsFixed(2)}';

  Future<WeatherInfo> _getWeatherWithCache(double lat, double lon) async {
    final key = _cacheKey(lat, lon);
    final cached = _weatherCache[key];
    if (cached != null && cached.isFresh(weatherCacheTtl)) {
      return cached.weather;
    }

    final weatherHost = ['api', 'open-meteo', 'com'].join('.');
    final weatherUri = Uri.https(weatherHost, '/v1/forecast', {
      'latitude': '$lat',
      'longitude': '$lon',
      'current': 'temperature_2m,weather_code',
    });
    final weatherJson = await _api.getJson(weatherUri);
    final weather = WeatherInfo.fromOpenMeteoJson(weatherJson);
    _weatherCache[key] = _CachedWeather(weather, DateTime.now());
    return weather;
  }

  @override
  Future<QueueTicket> takeQueueTicket(
    String patientName,
    int currentServing,
  ) async {
    final loc = await _locationService.getCurrentLocationOrFallback();
    lastLocationWarning = loc.permissionMessage;

    final weather = await _getWeatherWithCache(loc.latitude, loc.longitude);

    final ticketHost = ['jsonplaceholder', 'typicode', 'com'].join('.');
    final ticketUri = Uri.https(ticketHost, '/posts');
    final ticketJson = await _api.postJson(ticketUri, {
      'title': patientName,
      'body':
          'Lat:${loc.latitude}, Lon:${loc.longitude}, Cuaca:${weather.description}',
      'userId': 1,
    });

    final simulatedTicket = currentServing + 4;
    return QueueTicket.fromApiJson(
      {...ticketJson, 'id': simulatedTicket},
      currentServing: currentServing,
      distanceKm: loc.distanceToClinicKm,
      weather: weather,
    );
  }
}
