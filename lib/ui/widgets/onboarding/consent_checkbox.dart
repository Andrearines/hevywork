import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hevywork/domain/services/consent_service.dart';

class ConsentCheckbox extends ConsumerStatefulWidget {
  const ConsentCheckbox({
    super.key,
    required this.consentId,
    required this.label,
    this.linkText,
    this.linkContent,
    this.onChanged,
    this.required = true,
    this.initialValue = false,
  });

  final ConsentId consentId;
  final String label;
  final String? linkText;
  final String? linkContent;
  final ValueChanged<bool>? onChanged;
  final bool required;
  final bool initialValue;

  @override
  ConsumerState<ConsentCheckbox> createState() => _ConsentCheckboxState();
}

class _ConsentCheckboxState extends ConsumerState<ConsentCheckbox> {
  late bool _value;

  @override
  void initState() {
    super.initState();
    _value = widget.initialValue;
  }

  void _showLegalDialog() {
    if (widget.linkContent == null) return;
    showDialog<void>(
      context: context,
      builder: (context) => LegalDialog(
        title: widget.linkText ?? 'Documento legal',
        content: widget.linkContent!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _value,
          onChanged: (value) {
            if (value == null) return;
            setState(() => _value = value);
            widget.onChanged?.call(value);
          },
          controlAffinity: ListTileControlAffinity.leading,
          checkboxShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4),
            side: BorderSide(color: colorScheme.outline, width: 1.5),
          ),
          side: BorderSide(color: colorScheme.outline, width: 1.5),
          fillColor: WidgetStateProperty.all<Color>(colorScheme.primary),
          checkColor: colorScheme.onPrimary,
          title: RichText(
            text: TextSpan(
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                height: 1.5,
              ),
              children: [
                TextSpan(
                  text: widget.label,
                ),
                if (widget.required)
                  TextSpan(
                    text: ' *',
                    style: TextStyle(color: colorScheme.error),
                  ),
              ],
            ),
          ),
          subtitle: widget.linkText != null && widget.linkContent != null
              ? Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: InkWell(
                    onTap: _showLegalDialog,
                    child: Text(
                      widget.linkText!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.primary,
                        decoration: TextDecoration.underline,
                        height: 1.5,
                      ),
                    ),
                  ),
                )
              : null,
        ),
        if (widget.required)
          Padding(
            padding: const EdgeInsets.only(left: 32, top: 4),
            child: Text(
              'Obligatorio para continuar',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class LegalDialog extends StatelessWidget {
  const LegalDialog({
    super.key,
    required this.title,
    required this.content,
  });

  final String title;
  final String content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Dialog(
      backgroundColor: colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close, color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: SelectableText(
                  content,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface,
                    height: 1.6,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cerrar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
