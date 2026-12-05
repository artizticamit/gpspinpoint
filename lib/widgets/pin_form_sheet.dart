import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/category_visuals.dart';
import '../models/pin.dart';
import '../providers.dart';
import '../utils/geo_utils.dart';

Future<Pin?> showPinFormSheet(
  BuildContext context, {
  Pin? initialPin,
  double? initialLatitude,
  double? initialLongitude,
  double? initialAccuracy,
  double? initialAltitude,
}) {
  return showModalBottomSheet<Pin>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => PinFormSheet(
      initialPin: initialPin,
      initialLatitude: initialLatitude,
      initialLongitude: initialLongitude,
      initialAccuracy: initialAccuracy,
      initialAltitude: initialAltitude,
    ),
  );
}

class PinFormSheet extends ConsumerStatefulWidget {
  final Pin? initialPin;
  final double? initialLatitude;
  final double? initialLongitude;
  final double? initialAccuracy;
  final double? initialAltitude;

  const PinFormSheet({
    super.key,
    this.initialPin,
    this.initialLatitude,
    this.initialLongitude,
    this.initialAccuracy,
    this.initialAltitude,
  });

  @override
  ConsumerState<PinFormSheet> createState() => _PinFormSheetState();
}

class _PinFormSheetState extends ConsumerState<PinFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _latController;
  late final TextEditingController _lngController;

  int? _categoryId;
  int? _collectionId;
  bool _isArchived = false;
  bool _saving = false;

  bool get _isEditing => widget.initialPin?.id != null;

  @override
  void initState() {
    super.initState();
    final pin = widget.initialPin;
    _titleController = TextEditingController(text: pin?.title ?? '');
    _descriptionController =
        TextEditingController(text: pin?.description ?? '');
    _latController = TextEditingController(
      text: (pin?.latitude ?? widget.initialLatitude ?? 0.0).toString(),
    );
    _lngController = TextEditingController(
      text: (pin?.longitude ?? widget.initialLongitude ?? 0.0).toString(),
    );
    _categoryId = pin?.categoryId;
    _collectionId = pin?.collectionId;
    _isArchived = pin?.isArchived ?? false;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _latController.dispose();
    _lngController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);

    try {
      final repo = ref.read(pinRepositoryProvider);
      final lat = double.parse(_latController.text.trim());
      final lng = double.parse(_lngController.text.trim());
      final now = DateTime.now();
      final title = _titleController.text.trim();
      final desc = _descriptionController.text.trim();

      if (_isEditing) {
        final updated = widget.initialPin!.copyWith(
          latitude: lat,
          longitude: lng,
          title: title.isEmpty ? null : title,
          clearTitle: title.isEmpty,
          description: desc.isEmpty ? null : desc,
          clearDescription: desc.isEmpty,
          categoryId: _categoryId,
          clearCategoryId: _categoryId == null,
          collectionId: _collectionId,
          clearCollectionId: _collectionId == null,
          isArchived: _isArchived,
          updatedAt: now,
        );
        await repo.update(updated);
        if (mounted) Navigator.of(context).pop(updated);
      } else {
        final created = Pin(
          latitude: lat,
          longitude: lng,
          altitude: widget.initialAltitude,
          accuracy: widget.initialAccuracy ?? 0.0,
          title: title.isEmpty ? null : title,
          description: desc.isEmpty ? null : desc,
          categoryId: _categoryId,
          collectionId: _collectionId,
          createdAt: now,
          updatedAt: now,
          isArchived: _isArchived,
        );
        final id = await repo.addPin(created);
        if (mounted) Navigator.of(context).pop(created.copyWith(id: id));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? [];
    final collections = ref.watch(collectionsStreamProvider).valueOrNull ?? [];

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit Pin' : 'New Pin',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'e.g. Trailhead Parking, Favorite Cafe',
                  prefixIcon: Icon(Icons.title_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descriptionController,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 3,
                minLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes',
                  hintText: 'Optional details or landmarks',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _latController,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Latitude'),
                      validator: (v) {
                        final parsed = double.tryParse((v ?? '').trim());
                        if (parsed == null || !GeoUtils.isValidLatitude(parsed)) {
                          return 'Enter -90 to 90';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _lngController,
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Longitude'),
                      validator: (v) {
                        final parsed = double.tryParse((v ?? '').trim());
                        if (parsed == null ||
                            !GeoUtils.isValidLongitude(parsed)) {
                          return 'Enter -180 to 180';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Category',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    label: const Text('None'),
                    selected: _categoryId == null,
                    onSelected: (_) => setState(() => _categoryId = null),
                  ),
                  ...categories.map((cat) {
                    final color =
                        CategoryVisuals.colorFor(cat.colorValue, context);
                    return ChoiceChip(
                      avatar: Icon(
                        CategoryVisuals.iconFor(cat.icon),
                        size: 16,
                        color: color,
                      ),
                      label: Text(cat.name),
                      selected: _categoryId == cat.id,
                      onSelected: (_) => setState(() => _categoryId = cat.id),
                    );
                  }),
                ],
              ),
              if (collections.isNotEmpty) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<int?>(
                  initialValue: collections.any((c) => c.id == _collectionId)
                      ? _collectionId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Collection',
                    prefixIcon: Icon(Icons.collections_bookmark_rounded),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('No collection'),
                    ),
                    ...collections.map(
                      (col) => DropdownMenuItem<int?>(
                        value: col.id,
                        child: Text(col.name),
                      ),
                    ),
                  ],
                  onChanged: (val) => setState(() => _collectionId = val),
                ),
              ],
              if (_isEditing) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Archive Pin'),
                  subtitle:
                      const Text('Hide from active list without deleting'),
                  value: _isArchived,
                  onChanged: (v) => setState(() => _isArchived = v),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_isEditing ? 'Save Changes' : 'Create Pin'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
