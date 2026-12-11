import 'package:material_ui/material_ui.dart';

import '../../../../core/services/emergency_contact_service.dart';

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
      setState(() {
        _validationError =
            'Ingresa un número de teléfono válido (ej. 0991234567 o +593991234567).';
      });
      return;
    }

    Navigator.of(context).pop(
      EmergencyContactDialogResult(contact: candidate),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Icon(Icons.contact_phone_outlined, color: colorScheme.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('Contacto de Emergencia')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Si detectamos una caída y no respondes, enviaremos un SMS automático a este contacto (incluso sin internet) y abriremos el 911 en tu teléfono.',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('pick_emergency_contact_button'),
              onPressed: _isPickingContact ? null : _pickFromDevice,
              icon: _isPickingContact
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.contacts_outlined),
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
              const SizedBox(height: 8),
              Text(
                _validationError!,
                style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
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
              Navigator.of(context).pop(
                const EmergencyContactDialogResult(removed: true),
              );
            },
            style: TextButton.styleFrom(foregroundColor: colorScheme.error),
            child: const Text('Eliminar'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const Key('save_emergency_contact_button'),
          onPressed: _submit,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}
