import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/ekkou_theme.dart';
import 'ekkou_widgets.dart';

/// Lets the athlete confirm/override the always-on API host if needed.
class ApiServerField extends StatefulWidget {
  const ApiServerField({super.key});

  @override
  State<ApiServerField> createState() => _ApiServerFieldState();
}

class _ApiServerFieldState extends State<ApiServerField> {
  late final TextEditingController _controller;
  bool _expanded = false;
  bool _saving = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ApiConfig.baseUrl);
    final host = ApiConfig.baseUrl;
    _expanded = host.contains('127.0.0.1') ||
        host.contains('localhost') ||
        host.contains('192.168.');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _status = null;
    });
    await ApiConfig.setBaseUrl(_controller.text);
    if (!mounted) return;
    setState(() {
      _controller.text = ApiConfig.baseUrl;
      _saving = false;
      _status = 'Saved → ${ApiConfig.baseUrl}';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (kReleaseMode) return const SizedBox.shrink();

    final notPublic = !ApiConfig.baseUrl.startsWith('https://');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  color: notPublic ? EkkoUColors.error : EkkoUColors.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    notPublic
                        ? 'API SERVER · tap to use public host'
                        : 'API SERVER · ${ApiConfig.baseUrl}',
                    style: EkkoUText.labelSm(
                      color: notPublic ? EkkoUColors.error : EkkoUColors.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_expanded) ...[
          const SizedBox(height: 8),
          EkkoUTextField(
            label: 'API BASE URL',
            controller: _controller,
            icon: Icons.dns_outlined,
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: 8),
          Text(
            'Production: ${ApiConfig.publicApiV1} · Dev: ${ApiConfig.devHttpApiV1}',
            style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 8),
          VoltButton(
            label: 'USE PUBLIC SERVER',
            icon: Icons.cloud_outlined,
            enabled: !_saving,
            outlined: true,
            onPressed: _saving
                ? null
                : () async {
                    _controller.text = ApiConfig.publicApiV1;
                    await _save();
                  },
          ),
          const SizedBox(height: 8),
          VoltButton(
            label: 'TEST CONNECTION',
            icon: Icons.wifi_tethering,
            enabled: !_saving,
            outlined: true,
            onPressed: _saving
                ? null
                : () async {
                    setState(() {
                      _saving = true;
                      _status = null;
                    });
                    await ApiConfig.setBaseUrl(_controller.text);
                    final err = await ApiConfig.probeHealth();
                    if (!mounted) return;
                    setState(() {
                      _controller.text = ApiConfig.baseUrl;
                      _saving = false;
                      _status = err == null ? 'OK → ${ApiConfig.healthUrl}' : err;
                    });
                  },
          ),
          const SizedBox(height: 8),
          VoltButton(
            label: _saving ? 'SAVING...' : 'SAVE API URL',
            icon: Icons.save_outlined,
            enabled: !_saving,
            onPressed: _saving ? null : _save,
          ),
          if (_status != null) ...[
            const SizedBox(height: 6),
            Text(_status!, style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
          ],
        ],
      ],
    );
  }
}
