import 'package:flutter/services.dart';

/// Capitalizes the first letter of each whitespace-separated word.
String storyTitleCase(String input) {
  if (input.isEmpty) return input;
  return input.replaceAllMapped(RegExp(r'(^|[^\S\r\n])(\S)'), (match) {
    return '${match[1]}${match[2]!.toUpperCase()}';
  });
}

class StoryTitleCaseFormatter extends TextInputFormatter {
  const StoryTitleCaseFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = storyTitleCase(newValue.text);
    if (formatted == newValue.text) return newValue;
    return TextEditingValue(
      text: formatted,
      selection: newValue.selection,
      composing: TextRange.empty,
    );
  }
}
