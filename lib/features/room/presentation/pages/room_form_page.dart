import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../property/presentation/providers/property_providers.dart';
import '../../domain/room.dart';
import '../providers/room_providers.dart';

/// Form page for creating (`/rooms/new`) or editing/deleting (`/rooms/:id`) a room (F2.4).
class RoomFormPage extends ConsumerStatefulWidget {
  final String? roomId;

  const RoomFormPage({super.key, this.roomId});

  bool get isEdit => roomId != null;

  @override
  ConsumerState<RoomFormPage> createState() => _RoomFormPageState();
}

class _RoomFormPageState extends ConsumerState<RoomFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _numberController = TextEditingController();
  final _capacityController = TextEditingController(text: '1');
  final _rateController = TextEditingController();
  final _facilitiesController = TextEditingController();

  String _rateType = 'monthly';
  bool _isUnderMaintenance = false;
  bool _isSubmitting = false;
  bool _isInitialized = false;
  Room? _existingRoom;
  bool _loadFailed = false;
  bool _isLoadingEdit = false;

  @override
  void initState() {
    super.initState();
    if (widget.isEdit) {
      _loadExistingRoom();
    } else {
      _isInitialized = true;
    }
  }

  Future<void> _loadExistingRoom() async {
    final roomId = widget.roomId;
    if (roomId == null) return;

    setState(() {
      _isLoadingEdit = true;
      _loadFailed = false;
    });

    try {
      final result = await ref.read(roomRepositoryProvider).getById(roomId);
      if (!mounted) return;
      if (result == null) {
        setState(() {
          _loadFailed = true;
          _isLoadingEdit = false;
        });
        return;
      }

      final room = result.room;
      _existingRoom = room;
      _numberController.text = room.number;
      _capacityController.text = room.capacity.toString();
      _rateType = room.referenceRateType;
      final rate = room.referenceRate;
      _rateController.text = rate != null ? rate.toString() : '';
      _facilitiesController.text = room.facilities ?? '';
      _isUnderMaintenance = room.isUnderMaintenance;

      setState(() {
        _isInitialized = true;
        _isLoadingEdit = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadFailed = true;
        _isLoadingEdit = false;
      });
    }
  }

  @override
  void dispose() {
    _numberController.dispose();
    _capacityController.dispose();
    _rateController.dispose();
    _facilitiesController.dispose();
    super.dispose();
  }

  String? _validateNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return AppStrings.roomFormNumberRequired;
    }
    return null;
  }

  String? _validateCapacity(String? value) {
    final trimmed = value?.trim() ?? '';
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 1) {
      return AppStrings.roomFormCapacityMin;
    }
    return null;
  }

  String? _validateRate(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return AppStrings.roomFormRateInvalid;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    final selectedPropertyId = ref.read(selectedPropertyIdProvider);
    if (!widget.isEdit && selectedPropertyId == null) {
      AppSnackbar.show(
        context,
        message: AppStrings.roomSelectPropertyFirst,
        type: SnackbarType.info,
      );
      return;
    }

    final number = _numberController.text.trim();
    final capacity = int.parse(_capacityController.text.trim());
    final rateText = _rateController.text.trim();
    final rate = rateText.isEmpty ? null : int.parse(rateText);
    final facilitiesText = _facilitiesController.text.trim();
    final facilities = facilitiesText.isEmpty ? null : facilitiesText;
    final now = DateTime.now().toUtc();

    setState(() => _isSubmitting = true);

    try {
      final repo = ref.read(roomRepositoryProvider);
      final existing = _existingRoom;
      if (widget.isEdit && existing != null) {
        await repo.update(
          Room(
            id: existing.id,
            propertyId: existing.propertyId,
            number: number,
            capacity: capacity,
            referenceRateType: _rateType,
            referenceRate: rate,
            facilities: facilities,
            isUnderMaintenance: _isUnderMaintenance,
            createdAt: existing.createdAt,
            updatedAt: now,
          ),
        );
      } else {
        final propertyId = selectedPropertyId;
        if (propertyId == null) return;
        await repo.create(
          Room(
            id: '',
            propertyId: propertyId,
            number: number,
            capacity: capacity,
            referenceRateType: _rateType,
            referenceRate: rate,
            facilities: facilities,
            isUnderMaintenance: _isUnderMaintenance,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      ref.invalidate(roomListProvider);
      if (!mounted) return;
      AppSnackbar.show(
        context,
        message: AppStrings.roomSnackSaved,
        type: SnackbarType.success,
      );
      Navigator.of(context).pop(true);
    } on RoomException catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, message: e.message, type: SnackbarType.error);
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        message: AppStrings.roomLoadError,
        type: SnackbarType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _confirmAndDelete() async {
    final roomId = widget.roomId;
    if (roomId == null || _isSubmitting) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return _DeleteRoomDialog(
          cancelLabel: AppStrings.roomDeleteConfirmCancel,
          deleteLabel: AppStrings.roomDeleteConfirmDelete,
          deleteColor: colorScheme.error,
          onConfirmDelete: () async {
            try {
              await ref.read(roomRepositoryProvider).softDelete(roomId);
              ref.invalidate(roomListProvider);
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
              if (mounted) {
                AppSnackbar.show(
                  context,
                  message: AppStrings.roomSnackDeleted,
                  type: SnackbarType.success,
                );
                Navigator.of(context).pop(true);
              }
            } on RoomException catch (e) {
              // Keep dialog open and surface error via SnackBar per F2.4 spec.
              if (mounted) {
                AppSnackbar.show(
                  context,
                  message: e.message,
                  type: SnackbarType.error,
                );
              }
            }
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedPropertyId = ref.watch(selectedPropertyIdProvider);
    final isAllProperties = selectedPropertyId == null;
    final canSave = !_isSubmitting && (widget.isEdit || !isAllProperties);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEdit
              ? AppStrings.roomFormEditTitle
              : AppStrings.roomFormCreateTitle,
        ),
        actions: [
          if (widget.isEdit && _isInitialized)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: AppStrings.roomDeleteConfirmDelete,
              onPressed: _isSubmitting || isAllProperties
                  ? null
                  : _confirmAndDelete,
            ),
          TextButton(
            onPressed: canSave ? _submit : null,
            child: const Text(AppStrings.roomFormSave),
          ),
        ],
      ),
      body: _isLoadingEdit
          ? const Center(child: CircularProgressIndicator())
          : _loadFailed
          ? EmptyState(
              icon: Icons.error_outline_rounded,
              title: AppStrings.roomFormEditTitle,
              description: AppStrings.roomLoadError,
              actionLabel: AppStrings.retry,
              onAction: _loadExistingRoom,
            )
          : SafeArea(
              child: Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _numberController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: AppStrings.roomFormNumberLabel,
                        ),
                        validator: _validateNumber,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        controller: _capacityController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: AppStrings.roomFormCapacityLabel,
                        ),
                        validator: _validateCapacity,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        AppStrings.roomFormRateTypeLabel,
                        style: AppTextStyles.label.copyWith(
                          color: context.kosMColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SegmentedButton<String>(
                        segments: const [
                          ButtonSegment<String>(
                            value: 'daily',
                            label: Text('Harian'),
                          ),
                          ButtonSegment<String>(
                            value: 'weekly',
                            label: Text('Mingguan'),
                          ),
                          ButtonSegment<String>(
                            value: 'monthly',
                            label: Text('Bulanan'),
                          ),
                        ],
                        selected: {_rateType},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) {
                          setState(() {
                            _rateType = selection.first;
                          });
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        controller: _rateController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: AppStrings.roomFormRateAmountLabel,
                        ),
                        validator: _validateRate,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextFormField(
                        controller: _facilitiesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: AppStrings.roomFormFacilitiesLabel,
                        ),
                        textInputAction: TextInputAction.done,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(AppStrings.roomFormMaintenanceLabel),
                        value: _isUnderMaintenance,
                        onChanged: (value) {
                          setState(() {
                            _isUnderMaintenance = value;
                          });
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _DeleteRoomDialog extends StatefulWidget {
  final String cancelLabel;
  final String deleteLabel;
  final Color deleteColor;
  final Future<void> Function() onConfirmDelete;

  const _DeleteRoomDialog({
    required this.cancelLabel,
    required this.deleteLabel,
    required this.deleteColor,
    required this.onConfirmDelete,
  });

  @override
  State<_DeleteRoomDialog> createState() => _DeleteRoomDialogState();
}

class _DeleteRoomDialogState extends State<_DeleteRoomDialog> {
  bool _isDeleting = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(AppStrings.roomDeleteConfirmTitle),
      content: const Text(AppStrings.roomDeleteConfirmMessage),
      actions: [
        TextButton(
          onPressed: _isDeleting ? null : () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        TextButton(
          onPressed: _isDeleting
              ? null
              : () async {
                  setState(() => _isDeleting = true);
                  try {
                    await widget.onConfirmDelete();
                  } finally {
                    if (mounted) {
                      setState(() => _isDeleting = false);
                    }
                  }
                },
          style: TextButton.styleFrom(foregroundColor: widget.deleteColor),
          child: Text(widget.deleteLabel),
        ),
      ],
    );
  }
}
