import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

class DiscoveryService {
  static const serviceType = '_kododrop._tcp';
  static const transferPort = 4040;
  static const _udpPort = 4041;

  final String _deviceId = const Uuid().v4();
  final _devices = StreamController<Map<String, dynamic>>.broadcast();
  final Map<String, Map<String, dynamic>> _activeSources = {};
  final Map<String, DateTime> _lastUdpAnnouncement = {};

  BonsoirBroadcast? _broadcast;
  BonsoirDiscovery? _discovery;
  StreamSubscription<BonsoirDiscoveryEvent>? _discoverySubscription;
  RawDatagramSocket? _udpSocket;
  Timer? _announcementTimer;
  Timer? _cleanupTimer;

  Stream<Map<String, dynamic>> get devices => _devices.stream;

  Future<void> start() async {
    await stop();

    if (!Platform.isIOS) await _startUdpDiscovery();
    try {
      await _startBonjourDiscovery();
    } on PlatformException catch (error) {
      stderr.writeln('Bonjour discovery unavailable: ${error.message}');
      if (Platform.isIOS) rethrow;
    }
  }

  Future<void> _startBonjourDiscovery() async {
    final broadcast = BonsoirBroadcast(
      service: BonsoirService(
        name: 'Kodo Drop ${Platform.localHostname}',
        type: serviceType,
        port: transferPort,
        attributes: {
          'id': _deviceId,
          'name': Platform.localHostname,
          'os': _platformName,
        },
      ),
    );
    _broadcast = broadcast;
    await broadcast.initialize();
    await broadcast.start();

    final discovery = BonsoirDiscovery(type: serviceType);
    _discovery = discovery;
    await discovery.initialize();
    _discoverySubscription = discovery.eventStream?.listen(
      _handleDiscoveryEvent,
      onError: (Object error, StackTrace stackTrace) {
        stderr.writeln('Device discovery failed: $error');
      },
    );
    await discovery.start();
  }

  Future<void> _startUdpDiscovery() async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _udpPort,
        reuseAddress: true,
      );
      _udpSocket = socket;
      socket.broadcastEnabled = true;
      socket.listen(_handleUdpEvent);
      _announcementTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => _announceUdp(),
      );
      _cleanupTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _removeStaleUdpDevices(),
      );
      _announceUdp();
    } on SocketException catch (error) {
      stderr.writeln('UDP discovery unavailable: $error');
    }
  }

  String get _platformName => switch (Platform.operatingSystem) {
        'android' => 'Android',
        'ios' => 'iOS',
        'macos' => 'macOS',
        'windows' => 'Windows',
        'linux' => 'Linux',
        _ => Platform.operatingSystem,
      };

  void _handleDiscoveryEvent(BonsoirDiscoveryEvent event) {
    switch (event) {
      case BonsoirDiscoveryServiceFoundEvent():
        unawaited(event.service.resolve(_discovery!.serviceResolver));
      case BonsoirDiscoveryServiceResolvedEvent():
      case BonsoirDiscoveryServiceUpdatedEvent():
        final service = event.service;
        if (service != null) _publishDevice(service);
      case BonsoirDiscoveryServiceLostEvent():
        _removeSource('bonjour:${event.service.name}');
      default:
        break;
    }
  }

  void _publishDevice(BonsoirService service) {
    if (service.attributes['id'] == _deviceId) return;

    String? address;
    for (final hostAddress in service.hostAddresses) {
      final parsedAddress = InternetAddress.tryParse(hostAddress);
      if (parsedAddress != null &&
          parsedAddress.type == InternetAddressType.IPv4 &&
          !parsedAddress.isLoopback) {
        address = parsedAddress.address;
        break;
      }
    }
    if (address == null) return;

    _updateSource('bonjour:${service.name}', {
      'deviceId': service.attributes['id'] ?? service.name,
      'name': service.attributes['name'] ?? service.name,
      'platform': service.attributes['os'] ?? 'Unknown',
      'address': address,
      'port': service.port,
      'active': true,
    });
  }

  void _handleUdpEvent(RawSocketEvent event) {
    if (event != RawSocketEvent.read) return;
    final datagram = _udpSocket?.receive();
    if (datagram == null) return;

    try {
      final data = jsonDecode(utf8.decode(datagram.data));
      if (data is! Map<String, dynamic> || data['service'] != 'kodo-drop') {
        return;
      }
      final deviceId = data['deviceId']?.toString();
      if (deviceId == null || deviceId == _deviceId) return;
      final address = datagram.address.address;
      final source = 'udp:$deviceId:$address';
      _lastUdpAnnouncement[source] = DateTime.now();
      _updateSource(source, {
        ...data,
        'address': address,
        'active': true,
      });
    } on FormatException catch (error) {
      stderr.writeln('Ignoring invalid device announcement: $error');
    }
  }

  void _announceUdp() {
    final message = utf8.encode(jsonEncode({
      'service': 'kodo-drop',
      'name': Platform.localHostname,
      'platform': _platformName,
      'port': transferPort,
      'deviceId': _deviceId,
    }));
    _udpSocket?.send(message, InternetAddress('255.255.255.255'), _udpPort);
  }

  void _removeStaleUdpDevices() {
    final now = DateTime.now();
    final staleSources = _lastUdpAnnouncement.entries
        .where((entry) =>
            now.difference(entry.value) > const Duration(seconds: 15))
        .map((entry) => entry.key)
        .toList();
    for (final source in staleSources) {
      _lastUdpAnnouncement.remove(source);
      _removeSource(source);
    }
  }

  void _updateSource(String source, Map<String, dynamic> device) {
    final previous = _activeSources[source];
    if (previous != null && previous['address'] != device['address']) {
      _removeSource(source);
    }
    _activeSources[source] = device;
    _devices.add(device);
  }

  void _removeSource(String source) {
    final removed = _activeSources.remove(source);
    if (removed == null) return;

    final address = removed['address'];
    for (final device in _activeSources.values) {
      if (device['address'] == address) {
        _devices.add(device);
        return;
      }
    }
    _devices.add({'address': address, 'active': false});
  }

  Future<void> stop() async {
    _announcementTimer?.cancel();
    _announcementTimer = null;
    _cleanupTimer?.cancel();
    _cleanupTimer = null;
    _udpSocket?.close();
    _udpSocket = null;
    await _discoverySubscription?.cancel();
    _discoverySubscription = null;
    final discovery = _discovery;
    _discovery = null;
    if (discovery != null) await discovery.stop();
    final broadcast = _broadcast;
    _broadcast = null;
    if (broadcast != null) await broadcast.stop();
    final addresses =
        _activeSources.values.map((device) => device['address']).toSet();
    for (final address in addresses) {
      _devices.add({'address': address, 'active': false});
    }
    _activeSources.clear();
    _lastUdpAnnouncement.clear();
  }

  Future<void> dispose() async {
    await stop();
    await _devices.close();
  }
}
