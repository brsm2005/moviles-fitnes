import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/emergency_contact_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Resultado del diálogo de configuración de contacto de emergencia.
class EmergencyContactDialogResult {
  final EmergencyContact? contact;
  final bool removed;

  const EmergencyContactDialogResult({
    this.contact,
    this.removed = false,
  });
}

/// Abre un diálogo para seleccionar (desde la agenda o manualmente) y guardar
/// el contacto de emergencia que recibirá el SMS automático ante caídas.
Future<EmergencyContactDialogResult?> showEmergencyContactDialog(
  BuildContext context, {
  required EmergencyContactService service,
  EmergencyContact? initialContact,
}) {
  return showDialog<EmergencyContactDialogResult>(
    context: context,
    barrierColor: AppColors.evergreenDeep.withValues(alpha: 0.55),
    builder: (BuildContext dialogContext) {
      return _EmergencyContactDialog(
        service: service,
        initialContact: initialContact,
      );
    },
  );
}

class _EmergencyContactDialog extends StatefulWidget {
  final EmergencyContactService service;
  final EmergencyContact? initialContact;

  const _EmergencyContactDialog({
    required this.service,
    this.initialContact,
  });

  @override
  State<_EmergencyContactDialog> createState() =>
      _EmergencyContactDialogState();
}

class _EmergencyContactDialogState extends State<_EmergencyContactDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  String? _validationError;
  bool _isPickingContact = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.initialContact?.name ?? '',
    );
    _phoneController = TextEditingController(
      text: widget.initialContact?.phone ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickFromDevice() async {
    if (_isPickingContact) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _isPickingContact = true;
      _validationError = null;
    });

    final EmergencyContact? picked =
        await widget.service.pickContactFromDevice();

    if (!mounted) return;
    setState(() {
      _isPickingContact = false;
      if (picked != null) {
        _nameController.text = picked.name;
        _phoneController.text = picked.phone;
      }
    });
  }

  void _submit() {
    final String name = _nameController.text.trim();
    final String phone = _phoneController.text.trim();
    final EmergencyContact candidate = EmergencyContact(
      name: name.isEmpty ? 'Contacto de emergencia' : name,
      phone: phone,
    );

    if (!candidate.isValid) {
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _validationError =
            'Ingresa un número de teléfono válido (ej. 0991234567 o +593991234567).';
      });
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    Navigator.of(context).pop(
      EmergencyContactDialogResult(contact: candidate),
    );
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      backgroundColor: AppColors.ivory,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.outline),
      ),
      title: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.evergreenTint,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: AppColors.evergreenBorder),
            ),
            child: const Icon(
              Icons.contact_phone_outlined,
              color: AppColors.evergreen,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Contacto de Emergencia',
              style: textTheme.titleLarge?.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.evergreen,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.outline),
              ),
              child: Text(
                'Si detectamos una caída y no respondes, enviaremos un SMS automático a este contacto (incluso sin internet) y abriremos el 911 en tu teléfono.',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.evergreenMuted,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('pick_emergency_contact_button'),
              onPressed: _isPickingContact ? null : _pickFromDevice,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.evergreen,
                backgroundColor: AppColors.pureWhite,
                side: const BorderSide(color: AppColors.evergreenBorder),
                minimumSize: const Size.fromHeight(46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _isPickingContact
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.evergreen,
                      ),
                    )
                  : const Icon(Icons.contacts_outlined, size: 19),
              label: const Text('Elegir de mis contactos'),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('emergency_contact_name_field'),
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre del contacto',
                hintText: 'Ej. Mamá / Juan Pérez',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('emergency_contact_phone_field'),
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Número de teléfono (SMS)',
                hintText: 'Ej. 0991234567 o +593991234567',
                border: OutlineInputBorder(),
              ),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.flareTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.flareBorder),
                ),
                child: Text(
                  _validationError!,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.flareDeep,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.initialContact != null)
          TextButton(
            key: const Key('remove_emergency_contact_button'),
            onPressed: () {
              unawaited(HapticFeedback.mediumImpact());
              Navigator.of(context).pop(
                const EmergencyContactDialogResult(removed: true),
              );
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.flare),
            child: const Text('Eliminar'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: AppColors.evergreenMuted),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_emergency_contact_button'),
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.evergreen,
            foregroundColor: AppColors.ivory,
          ),
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
