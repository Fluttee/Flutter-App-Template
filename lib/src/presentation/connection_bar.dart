import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/network/connection_service.dart';
import 'l10n.dart';

/// A "No connection" bar above every screen while the device has no
/// network.
class ConnectionBar extends StatefulWidget {
  const ConnectionBar({
    required this.connection,
    required this.child,
    super.key,
  });

  final ConnectionService connection;
  final Widget child;

  @override
  State<ConnectionBar> createState() => _ConnectionBarState();
}

class _ConnectionBarState extends State<ConnectionBar> {
  StreamSubscription<bool>? _changes;
  bool _online = true;

  @override
  void initState() {
    super.initState();
    _changes = widget.connection.online.listen((online) {
      if (mounted && online != _online) {
        setState(() => _online = online);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark =
        ThemeData.estimateBrightnessForColor(scheme.inverseSurface) ==
        Brightness.dark;
    return Column(
      children: [
        if (!_online)
          // The bar sits under the status bar: its icons follow the bar.
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            child: Material(
              color: scheme.inverseSurface,
              child: SafeArea(
                bottom: false,
                child: Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.wifi_off,
                          size: 16,
                          color: scheme.onInverseSurface,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            context.l10n.offline,
                            style: TextStyle(color: scheme.onInverseSurface),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: !_online,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
