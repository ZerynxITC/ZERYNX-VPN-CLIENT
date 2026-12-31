import 'package:flutter/material.dart';

void main() => runApp(const ZvcApp());

class ZvcApp extends StatelessWidget {
  const ZvcApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ZERYNX VPN CLIENT',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF080B12),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF55E6D0),
            secondary: Color(0xFF8A7CFF),
            surface: Color(0xFF111827),
          ),
          useMaterial3: true,
        ),
        home: const DashboardPage(),
      );
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: const LinearGradient(
                            colors: [Color(0xFF55E6D0), Color(0xFF8277FF)],
                          ),
                        ),
                        child: const Icon(Icons.bolt_rounded,
                            color: Color(0xFF071016), size: 28),
                      ),
                      const SizedBox(width: 14),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('ZERYNX',
                              style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 2.5)),
                          Text('VPN CLIENT  /  ZVC',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF91A0B5),
                                  letterSpacing: 2)),
                        ],
                      ),
                      const Spacer(),
                      const _Pill('FOUNDATION PREVIEW'),
                    ]),
                    const SizedBox(height: 54),
                    const Text('YOUR NETWORK.',
                        style: TextStyle(
                            fontSize: 38,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.2)),
                    const Text('UNDER YOUR CONTROL.',
                        style: TextStyle(
                            fontSize: 38,
                            height: 1.05,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF55E6D0),
                            letterSpacing: 1.2)),
                    const SizedBox(height: 14),
                    const Text(
                      'A smarter way to evaluate connection candidates on your current network.',
                      style: TextStyle(color: Color(0xFF91A0B5), fontSize: 14),
                    ),
                    const SizedBox(height: 34),
                    Expanded(
                      child: LayoutBuilder(builder: (context, constraints) {
                        final wide = constraints.maxWidth > 720;
                        final items = const [
                          _Feature(Icons.travel_explore, 'SOURCE INTELLIGENCE',
                              'Curated public feeds and your own trusted sources.',
                              'IN DEVELOPMENT'),
                          _Feature(Icons.speed, 'LIVE BENCHMARK',
                              'Measure handshake, throughput, packet loss and stability.',
                              'IN DEVELOPMENT'),
                          _Feature(Icons.auto_awesome, 'SMART SELECTOR',
                              'Rank candidates for this network, not a generic global list.',
                              'RANKING CORE STARTED'),
                        ];
                        return GridView.count(
                          crossAxisCount: wide ? 3 : 1,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: wide ? 1.1 : 2.4,
                          children: items,
                        );
                      }),
                    ),
                    const SizedBox(height: 18),
                    const Row(children: [
                      Icon(Icons.shield_outlined,
                          size: 16, color: Color(0xFF55E6D0)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Preview build — no VPN tunnel is active in this version.',
                          style: TextStyle(
                              color: Color(0xFF91A0B5), fontSize: 12),
                        ),
                      ),
                      Text('ZVC 0.1.0',
                          style: TextStyle(
                              color: Color(0xFF66758B), fontSize: 11)),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF55E6D0).withValues(alpha: .08),
          border: Border.all(
              color: const Color(0xFF55E6D0).withValues(alpha: .3)),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(label,
            style: const TextStyle(
                color: Color(0xFF55E6D0),
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2)),
      );
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.title, this.description, this.status);
  final IconData icon;
  final String title;
  final String description;
  final String status;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF111827),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF253246)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: const Color(0xFF55E6D0), size: 26),
          const Spacer(),
          Text(title,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1)),
          const SizedBox(height: 8),
          Text(description,
              style: const TextStyle(
                  color: Color(0xFF91A0B5), fontSize: 12, height: 1.4)),
          const SizedBox(height: 14),
          Text(status,
              style: const TextStyle(
                  color: Color(0xFF8A7CFF),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1)),
        ]),
      );
}
