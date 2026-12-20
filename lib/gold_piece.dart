import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The kinds of gold piece the app draws an icon for.
enum GoldPiece {
  bar,
  coin,
  ring,
  band,
  earrings,
  chain,
  bracelet,
  bangle,
  pendant,
  necklace,
  set,
  other
}

/// The preset names of the add-gold form, Arabic → English.
const goldPiecePresets = <String, String>{
  'سبيكة': 'Bar',
  'جنيه ذهب': 'Gold coin',
  'خاتم': 'Ring',
  'دبلة': 'Wedding band',
  'حلق': 'Earrings',
  'سلسلة': 'Chain',
  'أسورة': 'Bracelet',
  'غويشة': 'Bangle',
  'دلاية': 'Pendant',
  'قلادة': 'Necklace',
  'طقم': 'Set'
};

/// The piece kind a lot's name describes: the preset it starts with or
/// contains (Arabic or English, any case), else [GoldPiece.other].
GoldPiece goldPieceOf(String? name) {
  final s = (name ?? '').toLowerCase().replaceAll('ـ', '').trim();
  if (s.isEmpty) return GoldPiece.other;
  bool has(List<String> words) => words.any(s.contains);
  // Order matters: "earrings" before "ring", "necklace" before "chain".
  if (has(['طقم', 'set'])) return GoldPiece.set;
  if (has(['سبيك', 'سبائك', 'bar', 'ingot', 'bullion'])) return GoldPiece.bar;
  if (has(['جنيه', 'جنية', 'ليرة', 'ليره', 'عملة', 'عمله', 'coin', 'pound', 'sovereign'])) {
    return GoldPiece.coin;
  }
  if (has(['حلق', 'أقراط', 'اقراط', 'قرط', 'earring'])) return GoldPiece.earrings;
  if (has(['دبل', 'wedding', 'band'])) return GoldPiece.band;
  if (has(['خاتم', 'خواتم', 'ring'])) return GoldPiece.ring;
  if (has(['قلادة', 'قلاده', 'عقد', 'كوليه', 'necklace'])) return GoldPiece.necklace;
  if (has(['دلاية', 'دلايه', 'تعليقة', 'pendant', 'charm'])) return GoldPiece.pendant;
  if (has(['غويش', 'bangle'])) return GoldPiece.bangle;
  if (has(['أسور', 'اسور', 'إسور', 'سوار', 'انسيال', 'bracelet'])) {
    return GoldPiece.bracelet;
  }
  if (has(['سلسل', 'chain'])) return GoldPiece.chain;
  return GoldPiece.other;
}

// Shared gold gradient and outline; every icon is drawn on a 48×48 grid.
const _defs = '<defs>'
    '<linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
    '<stop offset="0" stop-color="#FDE68A"/>'
    '<stop offset=".5" stop-color="#E0A526"/>'
    '<stop offset="1" stop-color="#B7791F"/></linearGradient>'
    '<linearGradient id="h" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="#FFF7D6"/>'
    '<stop offset="1" stop-color="#F6C453"/></linearGradient></defs>';
const _line = 'stroke="#8A5A12" stroke-width="1.6" stroke-linejoin="round"';

String _svg(String body) =>
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">$_defs$body</svg>';

final _art = <GoldPiece, String>{
  GoldPiece.bar: _svg(
      '<path d="M6 34 L13 16 H35 L42 34 Z" fill="url(#g)" $_line/>'
      '<path d="M13 16 L17 24 H31 L35 16" fill="none" $_line/>'
      '<path d="M17 24 L13 34 M31 24 L35 34" fill="none" $_line opacity=".55"/>'
      '<path d="M15 19 H27" stroke="#FFF7D6" stroke-width="2" stroke-linecap="round" opacity=".8"/>'),
  GoldPiece.coin: _svg(
      '<circle cx="24" cy="24" r="17" fill="url(#g)" $_line/>'
      '<circle cx="24" cy="24" r="12" fill="url(#h)" $_line/>'
      '<path d="M24 16 L26.4 21.2 L32 21.6 L27.7 25.2 L29 30.8 L24 27.8 L19 30.8 L20.3 25.2 L16 21.6 L21.6 21.2 Z" fill="#E0A526" $_line stroke-width="1.1"/>'),
  GoldPiece.ring: _svg(
      '<circle cx="24" cy="29" r="12" fill="none" stroke="url(#g)" stroke-width="5"/>'
      '<circle cx="24" cy="29" r="14.5" fill="none" $_line/>'
      '<circle cx="24" cy="29" r="9.5" fill="none" $_line/>'
      '<path d="M18 10 H30 L33 14 L24 22 L15 14 Z" fill="#E6F4FF" $_line/>'
      '<path d="M15 14 H33 M21 10 L19.5 14 L24 22 L28.5 14 L27 10" fill="none" $_line stroke-width="1"/>'),
  GoldPiece.band: _svg(
      '<ellipse cx="24" cy="24" rx="17" ry="17" fill="url(#g)" $_line/>'
      '<ellipse cx="24" cy="24" rx="11" ry="11" fill="#FFFFFF" fill-opacity=".9" $_line/>'
      '<path d="M10 17 A15 15 0 0 1 20 9" stroke="#FFF7D6" stroke-width="2.2" fill="none" stroke-linecap="round"/>'),
  GoldPiece.earrings: _svg(
      '<path d="M14 6 a4 4 0 0 1 4 4 v6" fill="none" $_line/>'
      '<path d="M34 6 a4 4 0 0 0 -4 4 v6" fill="none" $_line/>'
      '<path d="M18 16 C24 24 24 32 18 40 C12 32 12 24 18 16 Z" fill="url(#g)" $_line/>'
      '<path d="M30 16 C36 24 36 32 30 40 C24 32 24 24 30 16 Z" fill="url(#g)" $_line/>'
      '<circle cx="18" cy="29" r="2.2" fill="url(#h)"/><circle cx="30" cy="29" r="2.2" fill="url(#h)"/>'),
  GoldPiece.chain: _svg(
      '<g fill="none" stroke-linecap="round">'
      '<rect x="3" y="18" width="14" height="10" rx="5" stroke="url(#g)" stroke-width="4"/>'
      '<rect x="17" y="20" width="14" height="10" rx="5" stroke="url(#g)" stroke-width="4" transform="rotate(-8 24 25)"/>'
      '<rect x="31" y="18" width="14" height="10" rx="5" stroke="url(#g)" stroke-width="4"/>'
      '<rect x="3" y="18" width="14" height="10" rx="5" stroke="#8A5A12" stroke-width="1"/>'
      '<rect x="17" y="20" width="14" height="10" rx="5" stroke="#8A5A12" stroke-width="1" transform="rotate(-8 24 25)"/>'
      '<rect x="31" y="18" width="14" height="10" rx="5" stroke="#8A5A12" stroke-width="1"/></g>'),
  GoldPiece.bracelet: _svg(
      '<ellipse cx="24" cy="26" rx="18" ry="11" fill="none" stroke="url(#g)" stroke-width="4.5"/>'
      '<ellipse cx="24" cy="26" rx="18" ry="11" fill="none" stroke="#8A5A12" stroke-width="1" stroke-dasharray="3 3"/>'
      '<circle cx="24" cy="15" r="3.2" fill="url(#h)" $_line stroke-width="1.2"/>'
      '<circle cx="9" cy="21" r="2.4" fill="url(#h)" $_line stroke-width="1"/>'
      '<circle cx="39" cy="21" r="2.4" fill="url(#h)" $_line stroke-width="1"/>'),
  GoldPiece.bangle: _svg(
      '<ellipse cx="24" cy="24" rx="18" ry="13" fill="none" stroke="url(#g)" stroke-width="7"/>'
      '<ellipse cx="24" cy="24" rx="21.5" ry="16.5" fill="none" $_line/>'
      '<ellipse cx="24" cy="24" rx="14.5" ry="9.5" fill="none" $_line/>'
      '<path d="M8 20 A17 12 0 0 1 22 11" stroke="#FFF7D6" stroke-width="2" fill="none" stroke-linecap="round"/>'),
  GoldPiece.pendant: _svg(
      '<path d="M4 6 Q24 20 44 6" fill="none" stroke="#C9962E" stroke-width="1.6"/>'
      '<circle cx="24" cy="15" r="3" fill="none" $_line/>'
      '<path d="M24 18 C33 25 33 35 24 43 C15 35 15 25 24 18 Z" fill="url(#g)" $_line/>'
      '<path d="M24 24 C28 28 28 34 24 38 C20 34 20 28 24 24 Z" fill="url(#h)"/>'),
  GoldPiece.necklace: _svg(
      '<path d="M6 6 C8 28 40 28 42 6" fill="none" stroke="url(#g)" stroke-width="3.2"/>'
      '<path d="M6 6 C8 28 40 28 42 6" fill="none" stroke="#8A5A12" stroke-width=".9" stroke-dasharray="2 2.4"/>'
      '<path d="M24 26 L30 33 L24 43 L18 33 Z" fill="url(#g)" $_line/>'
      '<path d="M24 29 L27 33 L24 38 L21 33 Z" fill="url(#h)"/>'),
  GoldPiece.set: _svg(
      '<path d="M5 5 C7 24 31 24 33 5" fill="none" stroke="url(#g)" stroke-width="3"/>'
      '<path d="M19 20 L23 25 L19 31 L15 25 Z" fill="url(#g)" $_line stroke-width="1.2"/>'
      '<circle cx="34" cy="35" r="8" fill="none" stroke="url(#g)" stroke-width="3.6"/>'
      '<circle cx="34" cy="35" r="10" fill="none" $_line stroke-width="1.1"/>'
      '<path d="M31 23 H37 L38.5 25 L34 29 L29.5 25 Z" fill="#E6F4FF" $_line stroke-width="1.1"/>'),
  GoldPiece.other: _svg(
      '<path d="M9 30 C6 22 14 12 24 13 C35 10 44 20 39 30 C36 38 14 40 9 30 Z" fill="url(#g)" $_line/>'
      '<path d="M15 21 C18 17 23 16 27 17" stroke="#FFF7D6" stroke-width="2.4" fill="none" stroke-linecap="round"/>'
      '<circle cx="31" cy="24" r="1.6" fill="#FFF7D6"/>')
};

/// The SVG of a piece kind (for tests and previews).
String goldPieceSvg(GoldPiece kind) => _art[kind]!;

/// A small picture of a gold piece, chosen from its name.
class GoldPieceIcon extends StatelessWidget {
  final String? name;
  final double size;
  const GoldPieceIcon(this.name, {super.key, this.size = 26});
  @override
  Widget build(BuildContext context) => SvgPicture.string(
      _art[goldPieceOf(name)]!,
      width: size,
      height: size,
      excludeFromSemantics: true);
}
