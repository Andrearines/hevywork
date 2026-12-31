import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/colors.dart';
import '../../../app/theme/design_tokens.dart';

/// Unified text field following the design system
class HevyTextField extends StatelessWidget {
  const HevyTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.prefixIcon,
    this.suffixIcon,
    this.maxLines = 1,
    this.minLines,
    this.autofillHints,
    this.initialValue,
    this.focusNode,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final int maxLines;
  final int? minLines;
  final Iterable<String>? autofillHints;
  final String? initialValue;
  final FocusNode? focusNode;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      focusNode: focusNode,
      enabled: enabled,
      readOnly: readOnly,
      maxLines: maxLines,
      minLines: minLines,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      obscureText: obscureText,
      autofillHints: autofillHints,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      validator: validator,
      style: textTheme.bodyLarge?.copyWith(color: DesignTokens.onSurface),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurfaceVariant),
        labelStyle: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurfaceVariant),
        floatingLabelStyle: textTheme.bodyMedium?.copyWith(color: DesignTokens.onSurface),
        prefixIcon: prefixIcon != null
            ? IconTheme(data: IconThemeData(color: DesignTokens.onSurfaceVariant), child: prefixIcon!)
            : null,
        suffixIcon: suffixIcon != null
            ? IconTheme(data: IconThemeData(color: DesignTokens.onSurfaceVariant), child: suffixIcon!)
            : null,
        filled: true,
        fillColor: DesignTokens.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          borderSide: const BorderSide(color: DesignTokens.onSurface, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          borderSide: const BorderSide(color: DesignTokens.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          borderSide: const BorderSide(color: DesignTokens.error, width: 1.5),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          borderSide: BorderSide.none,
        ),
        errorStyle: textTheme.bodySmall?.copyWith(color: DesignTokens.error),
      ),
    );
  }
}

/// Number input with stepper buttons
class HevyNumberInput extends StatefulWidget {
  const HevyNumberInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    this.step = 1,
    this.decimals = 0,
    this.unit,
    this.label,
    this.enabled = true,
    this.width,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double? min;
  final double? max;
  final double step;
  final int decimals;
  final String? unit;
  final String? label;
  final bool enabled;
  final double? width;

  @override
  State<HevyNumberInput> createState() => _HevyNumberInputState();
}

class _HevyNumberInputState extends State<HevyNumberInput> {
  late TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _formatValue(widget.value));
  }

  @override
  void didUpdateWidget(covariant HevyNumberInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _controller.text = _formatValue(widget.value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatValue(double value) {
    if (widget.decimals > 0) {
      return value.toStringAsFixed(widget.decimals);
    }
    return value.toInt().toString();
  }

  void _increment() {
    if (!widget.enabled) return;
    double newValue = widget.value + widget.step;
    if (widget.max != null) newValue = newValue.clamp(-double.infinity, widget.max!);
    if (widget.min != null) newValue = newValue.clamp(widget.min!, double.infinity);
    widget.onChanged(newValue);
  }

  void _decrement() {
    if (!widget.enabled) return;
    double newValue = widget.value - widget.step;
    if (widget.min != null) newValue = newValue.clamp(widget.min!, double.infinity);
    if (widget.max != null) newValue = newValue.clamp(-double.infinity, widget.max!);
    widget.onChanged(newValue);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: textTheme.labelSmall?.copyWith(
              color: DesignTokens.onSurfaceVariant,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 4),
        ],
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Decrement button
            _StepperButton(
              icon: Icons.remove_rounded,
              onPressed: _decrement,
              enabled: widget.enabled && (widget.min == null || widget.value > widget.min!),
            ),
            // Input field
            SizedBox(
              width: widget.width ?? 80,
              height: DesignTokens.inputHeight,
              child: TextField(
                controller: _controller,
                enabled: widget.enabled,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.numberWithOptions(decimal: widget.decimals > 0),
                inputFormatters: widget.decimals > 0
                    ? [DecimalTextInputFormatter(decimalRange: widget.decimals)]
                    : null,
                style: textTheme.titleMedium?.copyWith(
                  color: DesignTokens.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  filled: true,
                  fillColor: DesignTokens.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                    borderSide: const BorderSide(color: DesignTokens.onSurface, width: 1.5),
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (value) {
                  final parsed = double.tryParse(value);
                  if (parsed != null) {
                    double clamped = parsed;
                    if (widget.min != null) clamped = clamped.clamp(widget.min!, double.infinity);
                    if (widget.max != null) clamped = clamped.clamp(-double.infinity, widget.max!);
                    widget.onChanged(clamped);
                  }
                  _controller.text = _formatValue(widget.value);
                },
              ),
            ),
            // Increment button
            _StepperButton(
              icon: Icons.add_rounded,
              onPressed: _increment,
              enabled: widget.enabled && (widget.max == null || widget.value < widget.max!),
            ),
            if (widget.unit != null) ...[
              const SizedBox(width: 8),
              Text(
                widget.unit!,
                style: textTheme.bodySmall?.copyWith(color: DesignTokens.secondary),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.onPressed,
    required this.enabled,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: DesignTokens.stepperSize,
      height: DesignTokens.stepperSize,
      child: IconButton(
        onPressed: enabled ? onPressed : null,
        icon: Icon(icon, size: 20),
        style: IconButton.styleFrom(
          backgroundColor: DesignTokens.surfaceContainerHigh,
          foregroundColor: enabled ? DesignTokens.onSurface : DesignTokens.onSurfaceVariant,
          disabledForegroundColor: DesignTokens.onSurfaceVariant.withValues(alpha: 0.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.roundedSm),
          ),
          side: const BorderSide(color: DesignTokens.surfaceContainerHighest),
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
      ),
    );
  }
}

/// Decimal input formatter
class DecimalTextInputFormatter extends TextInputFormatter {
  const DecimalTextInputFormatter({required this.decimalRange});

  final int decimalRange;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty || text == '-' || text == '.') return newValue;

    final regex = RegExp(r'^-?\d*\.?\d*$');
    if (!regex.hasMatch(text)) return oldValue;

    if (text.contains('.')) {
      final parts = text.split('.');
      if (parts[1].length > decimalRange) return oldValue;
    }

    return newValue;
  }
}