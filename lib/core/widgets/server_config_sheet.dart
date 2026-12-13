import 'package:flutter/material.dart';

import 'package:find_it/core/services/api_client.dart';
import 'package:find_it/core/widgets/app_snackbar.dart';

Future<bool?> showServerConfigSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => const _ServerConfigSheet(),
  );
}

class _ServerConfigSheet extends StatefulWidget {
  const _ServerConfigSheet();

  @override
  State<_ServerConfigSheet> createState() => _ServerConfigSheetState();
}

class _ServerConfigSheetState extends State<_ServerConfigSheet> {
  late final TextEditingController _controller = TextEditingController(
    text: ApiClient.instance.baseUrl,
  );
  bool _testing = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _testAndSave() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      await ApiClient.instance.setBaseUrl('');
      if (!mounted) return;
      Navigator.pop(context, true);
      AppSnack.show(
        context,
        'Beralih ke mode lokal (SQLite perangkat).',
        type: AppSnackType.info,
      );
      return;
    }

    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      setState(() {
        _isError = true;
        _statusMessage = 'URL harus diawali https:// atau http://';
      });
      return;
    }

    setState(() {
      _testing = true;
      _isError = false;
      _statusMessage = 'Menghubungi server /health...';
    });

    try {
      final health = await ApiClient.instance.checkHealth(overrideBaseUrl: raw);
      await ApiClient.instance.setBaseUrl(raw);
      final db = health['database'] ?? 'mysql-connected';
      final fcm = health['fcmEnabled'] == true ? 'Aktif' : 'Belum dikonfigurasi';
      if (!mounted) return;
      Navigator.pop(context, true);
      AppSnack.show(
        context,
        'Terhubung ke server! DB: $db · FCM: $fcm',
        type: AppSnackType.success,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _isError = true;
        _statusMessage = 'Gagal terhubung: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.cloud_outlined, color: Color(0xFF0A5934)),
              SizedBox(width: 10),
              Text(
                'Pengaturan Server Backend',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Tempel URL Cloudflare Tunnel (https://xxxx.trycloudflare.com) '
            'atau IP lokal laptop agar HP ini sinkron dengan database MySQL '
            'dan HP temanmu. Kosongkan untuk mode offline lokal.',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF475569), height: 1.4),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Alamat Server (API Base URL)',
              hintText: 'https://contoh-tunnel.trycloudflare.com',
              prefixIcon: const Icon(Icons.link),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _controller.clear()),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _statusMessage!,
              style: TextStyle(
                fontSize: 12,
                color: _isError
                    ? const Color(0xFFB91C1C)
                    : const Color(0xFF0A5934),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _testing
                      ? null
                      : () async {
                          await ApiClient.instance.setBaseUrl('');
                          if (!context.mounted) return;
                          Navigator.pop(context, true);
                          AppSnack.show(
                            context,
                            'Mode lokal (offline SQLite) diaktifkan.',
                          );
                        },
                  child: const Text('Mode Lokal'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _testing ? null : _testAndSave,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0A5934),
                  ),
                  icon: _testing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(_testing ? 'Menguji...' : 'Tes & Simpan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
