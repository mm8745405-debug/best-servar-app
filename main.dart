import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';

void main() => runApp(const BestServerApp());

class BestServerApp extends StatelessWidget {
  const BestServerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'أفضل خادم للواي فاي',
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF1E1E2E),
      ),
      home: const ServerTestPage(),
    );
  }
}

class ServerInfo {
  final String name;
  final String host;
  final int port;
  final String? speedUrl;

  ServerInfo({required this.name, required this.host, this.port = 443, this.speedUrl});
}

class ServerResult {
  final ServerInfo server;
  final double? ping;
  final double? jitter;
  final double? speed;
  final double score;

  ServerResult(this.server, this.ping, this.jitter, this.speed, this.score);
}

class ServerTestPage extends StatefulWidget {
  const ServerTestPage({super.key});

  @override
  State<ServerTestPage> createState() => _ServerTestPageState();
}

class _ServerTestPageState extends State<ServerTestPage> {
  final List<ServerInfo> servers = [
    ServerInfo(
      name: "Cloudflare (1.1.1.1)",
      host: "1.1.1.1",
      speedUrl: "https://speed.cloudflare.com/__down?bytes=3000000",
    ),
    ServerInfo(name: "Google DNS (8.8.8.8)", host: "8.8.8.8"),
    ServerInfo(name: "Quad9 (9.9.9.9)", host: "9.9.9.9"),
    ServerInfo(name: "OpenDNS (208.67.222.222)", host: "208.67.222.222"),
    ServerInfo(name: "Cloudflare Secondary (1.0.0.1)", host: "1.0.0.1"),
    ServerInfo(name: "Steam Store", host: "store.steampowered.com"),
    ServerInfo(name: "Riot Games", host: "www.riotgames.com"),
    ServerInfo(name: "AWS Frankfurt", host: "ec2.eu-central-1.amazonaws.com"),
  ];

  List<ServerResult> results = [];
  bool isTesting = false;
  String status = "جاهز للفحص";
  String wifiIp = "جاري معرفة IP...";
  String bestServerText = "أفضل خادم: --";

  @override
  void initState() {
    super.initState();
    detectWifiIp();
  }

  Future<void> detectWifiIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      String ip = "غير متصل";
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (addr.address.startsWith("192.168.") ||
              addr.address.startsWith("10.") ||
              addr.address.startsWith("172.")) {
            ip = "${addr.address} (${iface.name})";
          }
        }
      }
      setState(() => wifiIp = "IP الواي فاي: $ip");
    } catch (_) {
      setState(() => wifiIp = "تعذر قراءة الشبكة");
    }
  }

  Future<List<double?>> tcpPing(String host, int port) async {
    List<double> times = [];
    for (int i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      try {
        final socket = await Socket.connect(
          host,
          port,
          timeout: const Duration(milliseconds: 1800),
        );
        sw.stop();
        socket.destroy();
        times.add(sw.elapsedMicroseconds / 1000.0);
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (times.isEmpty) return [null, null];
    final avg = times.reduce((a, b) => a + b) / times.length;
    double jitter = 0;
    if (times.length > 1) {
      double sumDiff = 0;
      for (int i = 1; i < times.length; i++) {
        sumDiff += (times[i] - times[i - 1]).abs();
      }
      jitter = sumDiff / (times.length - 1);
    }
    return [avg, jitter];
  }

  Future<double?> measureSpeed(String? url) async {
    if (url == null || url.isEmpty) return null;
    final sw = Stopwatch()..start();
    try {
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close();
      int bytes = 0;
      await for (final chunk in resp) {
        bytes += chunk.length;
        if (sw.elapsedMilliseconds > 8000) break;
      }
      sw.stop();
      client.close();
      if (sw.elapsedMilliseconds > 0 && bytes > 0) {
        return (bytes * 8) / (sw.elapsedMilliseconds * 1000.0);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> startTest() async {
    setState(() {
      isTesting = true;
      results.clear();
      bestServerText = "جاري الفحص...";
    });

    for (final s in servers) {
      setState(() => status = "جاري فحص: ${s.name}");
      final pingRes = await tcpPing(s.host, s.port);
      final ping = pingRes[0];
      final jitter = pingRes[1];
      final speed = await measureSpeed(s.speedUrl);

      double score = -1;
      if (ping != null) {
        final sp = speed ?? 0;
        final jit = jitter ?? 0;
        score = (sp * 15) + (1000 / (ping + 10)) - (jit * 0.5);
      }

      results.add(ServerResult(s, ping, jitter, speed, score));
      results.sort((a, b) => b.score.compareTo(a.score));
      setState(() {});
    }

    if (results.isNotEmpty && results.first.ping != null) {
      final best = results.first;
      setState(() {
        bestServerText =
            "أفضل خادم: ${best.server.name} (${best.ping!.toStringAsFixed(1)} ms)";
      });
    } else {
      setState(() => bestServerText = "تأكد من اتصالك بالواي فاي");
    }

    setState(() {
      isTesting = false;
      status = "اكتمل الفحص";
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("أفضل خادم لشبكة الواي فاي")),
        body: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              Text(wifiIp, style: const TextStyle(color: Color(0xFFA6E3A1))),
              const SizedBox(height: 6),
              Text(status, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 8),
              Text(
                bestServerText,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFF9E2AF),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton.icon(
                onPressed: isTesting ? null : startTest,
                icon: const Icon(Icons.network_check),
                label: Text(isTesting ? "جاري الفحص..." : "ابدأ الفحص"),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text("الخادم")),
                      DataColumn(label: Text("Host")),
                      DataColumn(label: Text("Ping")),
                      DataColumn(label: Text("Jitter")),
                      DataColumn(label: Text("Speed")),
                      DataColumn(label: Text("التقييم")),
                    ],
                    rows: results.map((r) {
                      return DataRow(cells: [
                        DataCell(Text(r.server.name)),
                        DataCell(Text(r.server.host)),
                        DataCell(Text(r.ping != null ? "${r.ping!.toStringAsFixed(1)} ms" : "فشل")),
                        DataCell(Text(r.jitter != null ? "${r.jitter!.toStringAsFixed(1)} ms" : "-")),
                        DataCell(Text(r.speed != null ? "${r.speed!.toStringAsFixed(1)} Mbps" : "-")),
                        DataCell(Text(r.score.toStringAsFixed(1))),
                      ]);
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
