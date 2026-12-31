import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../database/app_database.dart';
import '../l10n/app_localizations.dart';
import '../providers/room_provider.dart';
import '../widgets/dialogs/room_form_dialog.dart';
import '../widgets/liquid_glass_widgets.dart';

/// Screen displaying rooms with add/edit/delete functionality.
class RoomsScreen extends StatelessWidget {
  const RoomsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.watch<RoomProvider>();
    final rooms = provider.rooms;

    return Scaffold(
      body: Stack(
        children: [
          rooms.isEmpty
              ? Padding(
                  padding: EdgeInsets.only(
                    top: liquidGlassAppBarHeight(context),
                  ),
                  child: _buildEmptyState(context, l10n),
                )
              : _RoomsList(rooms: rooms),
          Positioned(
            right: 12,
            bottom: MediaQuery.viewPaddingOf(context).bottom + 12,
            child: GlassActionButton(
              key: const Key('right_fab'),
              icon: Icons.add,
              label: l10n.addRoom,
              onTap: () => _addRoom(context),
            ),
          ),
          buildLiquidGlassAppBar(context, title: l10n.rooms),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppLocalizations l10n) {
    return EmptyListHint(
      icon: Icons.meeting_room_outlined,
      message: l10n.noRooms,
    );
  }

  Future<void> _addRoom(BuildContext context) async {
    final provider = context.read<RoomProvider>();

    final result = await RoomFormDialog.show(context);
    if (result == null) return;

    await provider.addRoom(result.name);
  }
}

class _RoomsList extends StatelessWidget {
  final List<Room> rooms;

  const _RoomsList({required this.rooms});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        16,
        liquidGlassAppBarHeight(context) + 12,
        16,
        kBottomNavClearance,
      ),
      itemCount: rooms.length,
      itemBuilder: (context, index) {
        final room = rooms[index];
        return _RoomCard(room: room);
      },
    );
  }
}

class _RoomCard extends StatefulWidget {
  final Room room;

  const _RoomCard({required this.room});

  @override
  State<_RoomCard> createState() => _RoomCardState();
}

class _RoomCardState extends State<_RoomCard> {
  int? _plugCount;

  @override
  void initState() {
    super.initState();
    _loadPlugCount();
  }

  @override
  void didUpdateWidget(covariant _RoomCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id != widget.room.id) {
      _loadPlugCount();
    }
  }

  Future<void> _loadPlugCount() async {
    final provider = context.read<RoomProvider>();
    final count = await provider.getSmartPlugCount(widget.room.id);
    if (mounted) {
      setState(() => _plugCount = count);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return GlassCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => _editRoom(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            children: [
              CategoryIconBadge(
                icon: Icons.meeting_room,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.room.name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _plugCount != null
                          ? l10n.smartPlugCount(_plugCount!)
                          : '...',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onSelected: (value) {
                  if (value == 'edit') {
                    _editRoom(context);
                  } else if (value == 'delete') {
                    _deleteRoom(context);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        const Icon(Icons.edit, size: 20),
                        const SizedBox(width: 8),
                        Text(l10n.edit),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete,
                          color: theme.colorScheme.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          l10n.delete,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editRoom(BuildContext context) async {
    final provider = context.read<RoomProvider>();
    final l10n = AppLocalizations.of(context)!;

    final result = await RoomFormDialog.show(context, room: widget.room);
    if (result == null || !context.mounted) return;

    final success = await provider.updateRoom(widget.room.id, result.name);
    if (!success && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.noData)));
    }
  }

  Future<void> _deleteRoom(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final provider = context.read<RoomProvider>();

    // Check if room has smart plugs
    final plugCount = await provider.getSmartPlugCount(widget.room.id);
    if (!context.mounted) return;

    String content = l10n.deleteRoomConfirm;
    if (plugCount > 0) {
      content =
          '${l10n.deleteRoomConfirm}\n\n${l10n.roomHasSmartPlugs(plugCount)}';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteRoom),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await provider.deleteRoom(widget.room.id);
    }
  }
}
