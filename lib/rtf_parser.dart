import 'text_codecs.dart';

/// Groups whose content is metadata or binary data rather than body text.
const Set<String> _hiddenDestinations = <String>{
  'fonttbl',
  'colortbl',
  'stylesheet',
  'info',
  'pict',
  'nonshppict',
  'header',
  'headerl',
  'headerr',
  'headerf',
  'footer',
  'footerl',
  'footerr',
  'footerf',
  'object',
  'fldinst',
  'listtable',
  'listoverridetable',
  'rsidtbl',
  'generator',
  'themedata',
  'colorschememapping',
  'datastore',
  'latentstyles',
  'xmlnstbl',
  'pgptbl',
  'revtbl',
  'bkmkstart',
  'bkmkend',
  'private',
  'falt',
  'panose',
};

const Map<String, String> _specialCharacters = <String, String>{
  'emdash': '\u2014',
  'endash': '\u2013',
  'bullet': '\u2022',
  'lquote': '\u2018',
  'rquote': '\u2019',
  'ldblquote': '\u201C',
  'rdblquote': '\u201D',
  'emspace': '\u2003',
  'enspace': '\u2002',
  'qmspace': '\u2005',
};

class _RtfState {
  _RtfState({this.hidden = false, this.unicodeSkip = 1});

  bool hidden;
  int unicodeSkip;

  _RtfState copy() => _RtfState(hidden: hidden, unicodeSkip: unicodeSkip);
}

bool _isLetter(int unit) =>
    (unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A);

bool _isDigit(int unit) => unit >= 0x30 && unit <= 0x39;

bool _isHex(int unit) =>
    _isDigit(unit) ||
    (unit >= 0x41 && unit <= 0x46) ||
    (unit >= 0x61 && unit <= 0x66);

/// Converts RTF source into plain text.
///
/// Handles nested groups, hidden destinations (font tables, pictures,
/// metadata), `\par`/`\line`/`\tab`, `\uN` Unicode escapes together with their
/// fallback characters, and `\'hh` escapes using the document's `\ansicpg`
/// code page, so Arabic and other non-ASCII documents survive.
String rtfToText(String source) {
  final output = StringBuffer();
  final stack = <_RtfState>[];
  var state = _RtfState();
  var codePage = 1252;
  var pendingSkip = 0;
  var groupJustOpened = false;
  var i = 0;
  final length = source.length;

  void write(String text) {
    if (!state.hidden) output.write(text);
  }

  while (i < length) {
    final unit = source.codeUnitAt(i);

    if (unit == 0x7B) {
      // {
      stack.add(state.copy());
      groupJustOpened = true;
      pendingSkip = 0;
      i++;
      continue;
    }

    if (unit == 0x7D) {
      // }
      if (stack.isNotEmpty) state = stack.removeLast();
      groupJustOpened = false;
      pendingSkip = 0;
      i++;
      continue;
    }

    if (unit != 0x5C) {
      // Plain character. Raw line breaks carry no meaning in RTF.
      groupJustOpened = false;
      i++;
      if (unit == 0x0A || unit == 0x0D) continue;
      if (pendingSkip > 0) {
        pendingSkip--;
        continue;
      }
      if (!state.hidden) output.writeCharCode(unit);
      continue;
    }

    // Backslash: control word or control symbol.
    i++;
    if (i >= length) break;
    final next = source.codeUnitAt(i);

    if (_isLetter(next)) {
      final wordStart = i;
      while (i < length && _isLetter(source.codeUnitAt(i))) {
        i++;
      }
      final word = source.substring(wordStart, i);

      int? parameter;
      var negative = false;
      if (i < length && source.codeUnitAt(i) == 0x2D) {
        negative = true;
        i++;
      }
      final digitsStart = i;
      while (i < length && _isDigit(source.codeUnitAt(i))) {
        i++;
      }
      if (i > digitsStart) {
        parameter = int.parse(source.substring(digitsStart, i));
        if (negative) parameter = -parameter;
      } else if (negative) {
        i--; // A lone '-' belongs to the text that follows.
      }
      if (i < length && source.codeUnitAt(i) == 0x20) i++; // Delimiter.

      pendingSkip = 0;
      if (groupJustOpened && _hiddenDestinations.contains(word)) {
        state.hidden = true;
      }
      groupJustOpened = false;

      switch (word) {
        case 'par':
        case 'sect':
          write('\n\n');
        case 'line':
          write('\n');
        case 'tab':
        case 'cell':
          write('\t');
        case 'row':
          write('\n');
        case 'ansicpg':
          if (parameter != null) codePage = parameter;
        case 'uc':
          if (parameter != null && parameter >= 0) {
            state.unicodeSkip = parameter;
          }
        case 'u':
          if (parameter != null) {
            final code = parameter < 0 ? parameter + 65536 : parameter;
            if (code >= 0 && code <= 0xFFFF) {
              write(String.fromCharCode(code));
            }
            pendingSkip = state.unicodeSkip;
          }
        default:
          final special = _specialCharacters[word];
          if (special != null) write(special);
      }
      continue;
    }

    // Control symbol.
    i++;
    switch (next) {
      case 0x27: // \'hh
        if (i + 1 < length &&
            _isHex(source.codeUnitAt(i)) &&
            _isHex(source.codeUnitAt(i + 1))) {
          final byte = int.parse(source.substring(i, i + 2), radix: 16);
          i += 2;
          if (pendingSkip > 0) {
            pendingSkip--;
          } else {
            write(decodeCodePageByte(byte, codePage));
          }
        }
      case 0x2A: // \*  (ignorable destination)
        if (groupJustOpened) state.hidden = true;
      case 0x5C: // \\
      case 0x7B: // \{
      case 0x7D: // \}
        if (pendingSkip > 0) {
          pendingSkip--;
        } else {
          write(String.fromCharCode(next));
        }
      case 0x7E: // \~ non-breaking space
        write(' ');
      case 0x5F: // \_ non-breaking hyphen
        write('-');
      case 0x0A: // backslash + newline is a paragraph break
      case 0x0D:
        write('\n\n');
      default:
        break; // \- \: \| and unknown symbols carry no text.
    }
    if (next != 0x2A) groupJustOpened = false;
  }

  return output
      .toString()
      .replaceAll(RegExp(r'[ \t]*\n[ \t]*'), '\n')
      .replaceAll(RegExp(r' {2,}'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
