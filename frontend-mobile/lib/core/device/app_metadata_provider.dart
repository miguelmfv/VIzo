import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class AppMetaData{
  const AppMetaData({
    required this.installationId,
    required this.appVersion,
    required this.buildNumber,
    required this.platform,
    required this.osVersion,
    required this.deviceManufacturer,
    required this.deviceModel,
  });

  final String installationId;
  final String appVersion;
  final String buildNumber;
  final String platform;
  final String osVersion;
  final String deviceManufacturer;
  final String deviceModel;

  Map<String, dynamic> toJson() => {
    'installation_id': installationId,
    'app_version': appVersion,
    'build_number': buildNumber,
    'platform': platform,
    'os_version': osVersion,
    'device_manufacturer': deviceManufacturer,
    'device_model': deviceModel,
  };
}


class AppMetadataProvider{
  static const _installationIdKey = 'installation_id';
  AppMetaData? _cached;

  Future<AppMetaData> load() async => _cached ??= await _build();

  Future<AppMetaData> _build() async {
    final prefs = await SharedPreferences.getInstance();
    var installationId = prefs.getString(_installationIdKey);

    if (installationId == null) {
      installationId = const Uuid().v4();
      await prefs.setString(_installationIdKey, installationId);
    }

    final package = await PackageInfo.fromPlatform();
    final deviceInfo = DeviceInfoPlugin();

    final String platform, manufacturer, model, osVersion;

    if (Platform.isAndroid) {
      final info = await deviceInfo.androidInfo;
      platform = 'android';
      manufacturer = info.manufacturer;
      model = info.model;
      osVersion = '${info.version.release} (SDK ${info.version.sdkInt})';
    } else if (Platform.isIOS) {
      final info = await deviceInfo.iosInfo;
      platform = 'ios';
      manufacturer = 'Apple';
      model = info.utsname.machine;
      osVersion = info.systemVersion;
    } else {
      platform = Platform.operatingSystem;
      manufacturer = 'unknown';
      model = 'unknown';
      osVersion = Platform.operatingSystemVersion;
    }

    return AppMetaData(
        installationId: installationId,
        appVersion: package.version,
        buildNumber: package.buildNumber,
        platform: platform,
        osVersion: osVersion,
        deviceManufacturer: manufacturer,
        deviceModel: model
    );
  }
}
