// فاکتور A4 پرومکس — هم‌طراحِ فاکتور سایت (promaxmobile.ir/factor)
//
// دو نوع سند می‌سازد:
//   • فاکتور فروش حضوری (با تاریخ و ساعت فروش و کارت جداشدنی «مهلت تست»)
//   • رسید خرید کالا از مشتری (با اقرارنامه‌ی مالکیت فروشنده)
// کد ملی اختیاری است و اگر خالی باشد اصلاً روی برگه نمی‌آید.
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shamsi_date/shamsi_date.dart';

enum InvoiceKind { sale, purchase }

class InvoiceItem {
  final String title;
  final String imei1;
  final String imei2;
  final String registryStatus;
  final bool? hamtaVerified;
  final List<String> tags;
  final int qty;
  final int unitPrice;
  final bool isPhone;

  const InvoiceItem({
    required this.title,
    required this.unitPrice,
    this.imei1 = '',
    this.imei2 = '',
    this.registryStatus = '',
    this.hamtaVerified,
    this.tags = const [],
    this.qty = 1,
    this.isPhone = true,
  });

  int get lineTotal => unitPrice * qty;
}

class InvoiceData {
  final InvoiceKind kind;
  final String number;
  final DateTime issuedAt;
  final String personName;
  final String personPhone;
  final String nationalId;
  final List<InvoiceItem> items;
  final int discount;
  final int? paid;
  final String paymentMethod;
  final String paymentDetails;
  final String creditDue;
  final String adminName;
  final String description;
  final bool testCard;

  const InvoiceData({
    required this.kind,
    required this.number,
    required this.issuedAt,
    required this.items,
    this.personName = '',
    this.personPhone = '',
    this.nationalId = '',
    this.discount = 0,
    this.paid,
    this.paymentMethod = 'نقدی',
    this.paymentDetails = '',
    this.creditDue = '',
    this.adminName = '',
    this.description = '',
    this.testCard = true,
  });

  InvoiceData copyWith({bool? testCard}) => InvoiceData(
        kind: kind,
        number: number,
        issuedAt: issuedAt,
        items: items,
        personName: personName,
        personPhone: personPhone,
        nationalId: nationalId,
        discount: discount,
        paid: paid,
        paymentMethod: paymentMethod,
        paymentDetails: paymentDetails,
        creditDue: creditDue,
        adminName: adminName,
        description: description,
        testCard: testCard ?? this.testCard,
      );

  bool get isSale => kind == InvoiceKind.sale;
  int get subtotal => items.fold(0, (s, i) => s + i.lineTotal);
  int get total => math.max(0, subtotal - discount);
  int get paidAmount => math.min(total, math.max(0, paid ?? total));
  int get remaining => total - paidAmount;
  bool get hasPhone => items.any((i) => i.isPhone);
  bool get showTestCard => isSale && testCard && hasPhone;

  /// اسم فایل PDF هنگام اشتراک‌گذاری
  String get fileName => '${isSale ? 'faktor' : 'resid'}-$number.pdf';
}

// ----------------------------------------------------------------------------
// ابزارهای متنی
// ----------------------------------------------------------------------------
const _faDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
const _monthNames = ['فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور', 'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند'];

/// موتور pdf نیم‌فاصله (ZWNJ) را درست رسم نمی‌کند؛ با فاصله‌ی معمولی جایگزین می‌شود.
String pdfSafe(String s) => s.replaceAll('\u200c', ' ').replaceAll('\u200f', '').replaceAll('\u200e', '');

String faNum(Object? v) {
  final s = pdfSafe((v ?? '').toString());
  final b = StringBuffer();
  for (final c in s.runes) {
    if (c >= 48 && c <= 57) {
      b.write(_faDigits[c - 48]);
    } else {
      b.writeCharCode(c);
    }
  }
  return b.toString();
}

String faMoney(int n) => faNum(n.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},'));

String faDate(DateTime dt) {
  final j = Jalali.fromDateTime(dt);
  return faNum('${j.day} ${_monthNames[j.month - 1]} ${j.year}');
}

String faTime(DateTime dt) => faNum('${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}');

String faWords(int n) {
  if (n == 0) return 'صفر';
  const ones = ['', 'یک', 'دو', 'سه', 'چهار', 'پنج', 'شش', 'هفت', 'هشت', 'نه'];
  const teens = ['ده', 'یازده', 'دوازده', 'سیزده', 'چهارده', 'پانزده', 'شانزده', 'هفده', 'هجده', 'نوزده'];
  const tens = ['', '', 'بیست', 'سی', 'چهل', 'پنجاه', 'شصت', 'هفتاد', 'هشتاد', 'نود'];
  const hundreds = ['', 'یکصد', 'دویست', 'سیصد', 'چهارصد', 'پانصد', 'ششصد', 'هفتصد', 'هشتصد', 'نهصد'];
  const scales = ['', 'هزار', 'میلیون', 'میلیارد', 'هزار میلیارد'];
  String three(int x) {
    final parts = <String>[];
    if (x >= 100) parts.add(hundreds[x ~/ 100]);
    final r = x % 100;
    if (r >= 10 && r < 20) {
      parts.add(teens[r - 10]);
    } else {
      if (r >= 20) parts.add(tens[r ~/ 10]);
      if (r % 10 > 0) parts.add(ones[r % 10]);
    }
    return parts.join(' و ');
  }

  final groups = <String>[];
  var i = 0;
  var x = n.abs();
  while (x > 0 && i < scales.length) {
    final g = x % 1000;
    if (g > 0) groups.insert(0, scales[i].isEmpty ? three(g) : '${three(g)} ${scales[i]}');
    x ~/= 1000;
    i++;
  }
  return groups.join(' و ');
}

// ----------------------------------------------------------------------------
// رنگ ها و آیکون ها (همان پالت فاکتور سایت)
// ----------------------------------------------------------------------------
class _C {
  static final navy = PdfColor.fromHex('#0B1B3F');
  static final navy2 = PdfColor.fromHex('#123A7A');
  static final blue = PdfColor.fromHex('#1D6FF2');
  static final blueDeep = PdfColor.fromHex('#0B4FD6');
  static final ink = PdfColor.fromHex('#0F172A');
  static final muted = PdfColor.fromHex('#64748B');
  static final faint = PdfColor.fromHex('#94A3B8');
  static final dash = PdfColor.fromHex('#CBD5E1');
  static final line = PdfColor.fromHex('#E2E8F0');
  static final soft = PdfColor.fromHex('#F5F7FB');
  static final head = PdfColor.fromHex('#EEF3FB');
  static final green = PdfColor.fromHex('#16A34A');
  static final greenBg = PdfColor.fromHex('#E8F7EE');
  static final amber = PdfColor.fromHex('#B45309');
  static final amberBg = PdfColor.fromHex('#FEF3E2');
  static final red = PdfColor.fromHex('#DC2626');
  static final blueBg = PdfColor.fromHex('#E8F0FE');
  static final violet = PdfColor.fromHex('#7C3AED');
  static final violetBg = PdfColor.fromHex('#F1EAFE');
  static final orange = PdfColor.fromHex('#EA580C');
  static final orangeBg = PdfColor.fromHex('#FFF1E7');
}

const _icShield = '<path d="M12 2.5l7.5 3v5.6c0 4.6-3.2 8.6-7.5 10.4-4.3-1.8-7.5-5.8-7.5-10.4V5.5z"/><path d="M8.6 12.2l2.4 2.4 4.4-4.6"/>';
const _icClock = '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>';
const _icHeadset = '<path d="M4 15v-3a8 8 0 0 1 16 0v3"/><rect x="3" y="14" width="4" height="6" rx="1.5"/><rect x="17" y="14" width="4" height="6" rx="1.5"/>';
const _icCard = '<rect x="3" y="5.5" width="18" height="13" rx="2.5"/><path d="M3 10h18"/><path d="M7 15h4"/>';
const _icPhone = '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2"/>';
const _icInsta = '<rect x="3" y="3" width="18" height="18" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.5" cy="6.5" r="0.6"/>';
const _icSend = '<path d="M21 3L3 10.5l7 2.5 2.5 7z"/><path d="M21 3l-11 10"/>';
const _icGlobe = '<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3"/>';
const _icScissors = '<circle cx="6" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><path d="M20 4L8.1 15.9"/><path d="M14.5 14.5L20 20"/><path d="M8.1 8.1L12 12"/>';
const _icHand = '<path d="M7 11V6a1.5 1.5 0 0 1 3 0v5"/><path d="M10 10V4.5a1.5 1.5 0 0 1 3 0V10"/><path d="M13 10V5.5a1.5 1.5 0 0 1 3 0V12"/><path d="M16 9a1.5 1.5 0 0 1 3 0v5a7 7 0 0 1-7 7h-1a6 6 0 0 1-5-2.7L3.5 14a1.5 1.5 0 0 1 2.5-1.6L7 14"/>';

pw.Widget _icon(String body, PdfColor color, double size) {
  final hex = '#${color.toHex().substring(1, 7)}';
  return pw.SizedBox(
    width: size,
    height: size,
    child: pw.SvgImage(
      svg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" '
          'stroke-linecap="round" stroke-linejoin="round">$body</svg>',
    ),
  );
}

// ----------------------------------------------------------------------------
// اطلاعات فروشگاه
// ----------------------------------------------------------------------------
class StoreInfo {
  static const name = 'موبایل پرومکس';
  static const address = 'آذربایجان غربی، پیرانشهر، آزادی شرقی، نبش کوچه آزادی شرقی ۶';
  static const phoneDisplay = '0901 254 5424';
  static const site = 'promaxmobile.ir';
  static const instagram = '@promax_mobilee';
  static const telegram = '@mobile_pro_max';
  static const testDays = 10;
}

// ----------------------------------------------------------------------------
// سازنده PDF
// ----------------------------------------------------------------------------
class InvoiceHelper {
  static pw.Font? _regular, _medium, _bold, _black;
  static pw.MemoryImage? _logo;

  static Future<void> _loadAssets() async {
    _regular ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
    _medium ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Medium.ttf'));
    _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
    _black ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-ExtraBold.ttf'));
    if (_logo == null) {
      try {
        final bytes = await rootBundle.load('assets/images/promax_logo.png');
        _logo = pw.MemoryImage(bytes.buffer.asUint8List());
      } catch (_) {/* بدون لوگو هم فاکتور ساخته می شود */}
    }
  }

  /// فاکتور/رسید را به صورت PDF یک صفحه ای A4 می سازد.
  static Future<Uint8List> build(InvoiceData d) async {
    await _loadAssets();
    final doc = pw.Document(
      title: d.isSale ? 'فاکتور فروش ${d.number}' : 'رسید خرید ${d.number}',
      author: StoreInfo.name,
    );
    final b = _Builder(d, _medium!, _black!);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: _regular!, bold: _bold!),
        build: (ctx) => b.page(_logo),
      ),
    );
    return doc.save();
  }
}

class _Builder {
  final InvoiceData d;
  final pw.Font medium;
  final pw.Font black;
  _Builder(this.d, this.medium, this.black);

  static const double gx = 22; // حاشیه افقی صفحه

  pw.TextStyle get _label => pw.TextStyle(fontSize: 7, color: _C.muted);
  pw.TextStyle _strong([double size = 10, PdfColor? color]) =>
      pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold, color: color ?? _C.ink);

  pw.Widget page(pw.MemoryImage? logo) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _header(logo),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(gx, 10, gx, 0),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _personCard(),
              pw.SizedBox(height: 9),
              _itemsTable(),
              pw.SizedBox(height: 9),
              _payAndTotals(),
              pw.SizedBox(height: 9),
              if (d.isSale) _trustRow() else _declaration(),
              pw.SizedBox(height: 9),
              _signatures(),
              pw.SizedBox(height: 7),
              _terms(),
            ],
          ),
        ),
        pw.Spacer(),
        _contactBar(),
        if (d.showTestCard) _testCard() else pw.SizedBox(height: 14),
      ],
    );
  }

  // ------------------------------------------------------------------ header
  pw.Widget _header(pw.MemoryImage? logo) {
    final title = d.isSale ? 'فاکتور فروش' : 'رسید خرید کالا';
    final sub = d.isSale ? 'SALES INVOICE' : 'PURCHASE RECEIPT';
    return pw.SizedBox(
      height: 142,
      child: pw.Stack(
        children: [
          pw.Container(
            height: 112,
            padding: const pw.EdgeInsets.fromLTRB(gx, 20, gx, 0),
            decoration: pw.BoxDecoration(
              gradient: pw.LinearGradient(
                colors: [_C.navy2, _C.navy],
                begin: pw.Alignment.topRight,
                end: pw.Alignment.bottomLeft,
              ),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Container(
                  width: 128,
                  height: 46,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(10)),
                  child: logo != null
                      ? pw.Image(logo, fit: pw.BoxFit.contain)
                      : pw.Center(child: pw.Text('PROMAX', style: pw.TextStyle(font: black, fontSize: 16, color: _C.navy))),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.SizedBox(height: 4),
                      pw.Text(StoreInfo.name, style: pw.TextStyle(font: black, fontSize: 15, color: PdfColors.white)),
                      pw.SizedBox(height: 4),
                      pw.Text(StoreInfo.address, style: pw.TextStyle(fontSize: 7.5, color: PdfColor.fromHex('#C7D5F0'))),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(title, style: pw.TextStyle(font: black, fontSize: 21, color: PdfColors.white)),
                    pw.SizedBox(height: 2),
                    pw.Text(sub, style: pw.TextStyle(fontSize: 7, letterSpacing: 2.2, color: PdfColor.fromHex('#9FB3D9')),
                        textDirection: pw.TextDirection.ltr),
                  ],
                ),
              ],
            ),
          ),
          pw.Positioned(left: gx, right: gx, top: 84, child: _metaCard()),
        ],
      ),
    );
  }

  pw.Widget _metaCell(String label, pw.Widget value, {bool last = false}) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: last ? null : pw.BoxDecoration(border: pw.Border(left: pw.BorderSide(color: _C.line, width: 0.8))),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [pw.Text(label, style: _label), pw.SizedBox(height: 4), value],
          ),
        ),
      );

  pw.Widget _metaCard() {
    final dateValue = pw.RichText(
      text: pw.TextSpan(children: [
        pw.TextSpan(text: faDate(d.issuedAt), style: _strong(10.5)),
        pw.TextSpan(text: '   ساعت ${faTime(d.issuedAt)}', style: pw.TextStyle(fontSize: 8, color: _C.muted)),
      ]),
    );
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _C.line, width: 0.8),
      ),
      child: pw.Row(
        children: [
          _metaCell(d.isSale ? 'شماره فاکتور' : 'شماره رسید', pw.Text('#${faNum(d.number)}', style: _strong(11.5))),
          _metaCell(d.isSale ? 'تاریخ و ساعت فروش' : 'تاریخ و ساعت خرید', dateValue),
          _metaCell(
            d.isSale ? 'نوع فروش' : 'متصدی',
            pw.Text(d.isSale ? 'حضوری در فروشگاه' : (d.adminName.trim().isEmpty ? '—' : pdfSafe(d.adminName.trim())), style: _strong(10.5)),
          ),
          _metaCell('وضعیت پرداخت', _statusChip(), last: true),
        ],
      ),
    );
  }

  pw.Widget _statusChip() {
    final String text;
    final PdfColor color;
    if (!d.isSale) {
      text = 'پرداخت شد';
      color = _C.green;
    } else if (d.remaining <= 0) {
      text = 'تسویه کامل';
      color = _C.green;
    } else if (d.paidAmount == 0) {
      text = d.paymentMethod == 'قرضی' ? 'نسیه' : 'پرداخت نشده';
      color = _C.red;
    } else {
      text = 'مانده دار';
      color = _C.amber;
    }
    return pw.Row(children: [
      pw.Container(width: 6, height: 6, decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle)),
      pw.SizedBox(width: 5),
      pw.Text(text, style: _strong(10.5, color)),
    ]);
  }

  // ------------------------------------------------------------- person card
  pw.Widget _field(String label, String value, {double size = 10}) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [pw.Text(label, style: _label), pw.SizedBox(height: 3), pw.Text(value, style: _strong(size))],
      );

  pw.Widget _sectionTitle(String t) => pw.Row(children: [
        pw.Container(width: 3, height: 11, decoration: pw.BoxDecoration(color: _C.blue, borderRadius: pw.BorderRadius.circular(2))),
        pw.SizedBox(width: 5),
        pw.Text(t, style: _strong(9.5, _C.blue)),
      ]);

  pw.Widget _box({required pw.Widget child, pw.EdgeInsets? padding, PdfColor? color, PdfColor? border}) => pw.Container(
        padding: padding ?? const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: color ?? PdfColors.white,
          borderRadius: pw.BorderRadius.circular(10),
          border: pw.Border.all(color: border ?? _C.line, width: 0.8),
        ),
        child: child,
      );

  pw.Widget _personCard() {
    final name = pdfSafe(d.personName.trim()).isEmpty ? (d.isSale ? 'مشتری حضوری' : 'فروشنده متفرقه') : pdfSafe(d.personName.trim());
    final fields = <pw.Widget>[
      pw.Expanded(flex: 4, child: _field('نام و نام خانوادگی', name, size: 11)),
      pw.Expanded(flex: 3, child: d.personPhone.trim().isEmpty ? pw.SizedBox() : _field('شماره موبایل', faNum(d.personPhone.trim()))),
      // کد ملی اختیاری است: اگر وارد نشده باشد جای خالی هم نمی گذاریم
      pw.Expanded(flex: 3, child: d.nationalId.trim().isEmpty ? pw.SizedBox() : _field('کد ملی', faNum(d.nationalId.trim()))),
    ];
    return _box(
      padding: const pw.EdgeInsets.fromLTRB(14, 10, 14, 11),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _sectionTitle(d.isSale ? 'مشخصات خریدار' : 'مشخصات فروشنده (طرف معامله)'),
          pw.SizedBox(height: 7),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: fields),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- items table
  pw.Widget _tag(String text, PdfColor fg, PdfColor bg) => pw.Container(
        margin: const pw.EdgeInsets.only(left: 4, top: 4),
        padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: pw.BoxDecoration(color: bg, borderRadius: pw.BorderRadius.circular(8)),
        child: pw.Text(pdfSafe(text), style: pw.TextStyle(fontSize: 7, color: fg, font: medium)),
      );

  List<pw.Widget> _tagsFor(InvoiceItem it) {
    final out = <pw.Widget>[];
    final reg = it.registryStatus.trim();
    if (reg.isNotEmpty) {
      final bad = RegExp(r'نشده|ندارد|بدون|خاموش|مشکل|انتظار|ناقص').hasMatch(reg);
      out.add(_tag('رجیستری: $reg', bad ? _C.amber : _C.green, bad ? _C.amberBg : _C.greenBg));
    }
    if (it.hamtaVerified != null) {
      out.add(it.hamtaVerified!
          ? _tag('استعلام همتا: تأیید شد', _C.green, _C.greenBg)
          : _tag('استعلام همتا: در انتظار', _C.amber, _C.amberBg));
    }
    for (final t in it.tags) {
      if (t.trim().isNotEmpty) out.add(_tag(t.trim(), _C.blue, _C.blueBg));
    }
    return out;
  }

  pw.Widget _itemsTable() {
    pw.Widget hcell(String t, {int flex = 2, bool end = false}) => pw.Expanded(
          flex: flex,
          child: pw.Text(t, style: _strong(7.8, _C.muted), textAlign: end ? pw.TextAlign.left : pw.TextAlign.right),
        );
    final rows = <pw.Widget>[
      pw.Container(
        color: _C.head,
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: pw.Row(children: [
          pw.SizedBox(width: 26, child: pw.Text('ردیف', style: _strong(7.8, _C.muted))),
          hcell('شرح کالا', flex: 9),
          hcell('تعداد', flex: 2),
          hcell('قیمت واحد (تومان)', flex: 4, end: true),
          hcell('مبلغ کل (تومان)', flex: 4, end: true),
        ]),
      ),
    ];
    for (var i = 0; i < d.items.length; i++) {
      final it = d.items[i];
      final imeis = [it.imei1.trim(), it.imei2.trim()].where((e) => e.isNotEmpty).toList();
      final tags = _tagsFor(it);
      rows.add(pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: i == 0 ? null : pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _C.line, width: 0.8))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.SizedBox(
            width: 26,
            child: pw.Align(
              alignment: pw.Alignment.topRight,
              child: pw.Container(
                width: 17,
                height: 17,
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(color: _C.navy, borderRadius: pw.BorderRadius.circular(5)),
                child: pw.Text(faNum(i + 1), style: _strong(8, PdfColors.white)),
              ),
            ),
          ),
          pw.Expanded(
            flex: 9,
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(pdfSafe(it.title), style: _strong(9.5)),
              if (tags.isNotEmpty) pw.Wrap(children: tags),
              if (imeis.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 5),
                  child: pw.Row(children: [
                    pw.Text('سریال (IMEI):', style: pw.TextStyle(fontSize: 7, color: _C.muted)),
                    pw.SizedBox(width: 5),
                    pw.Text(imeis.join('  /  '),
                        style: pw.TextStyle(fontSize: 8, font: medium, letterSpacing: 0.4), textDirection: pw.TextDirection.ltr),
                  ]),
                ),
            ]),
          ),
          pw.Expanded(flex: 2, child: pw.Text(faNum(it.qty), style: _strong(9))),
          pw.Expanded(flex: 4, child: pw.Text(faMoney(it.unitPrice), style: _strong(9), textAlign: pw.TextAlign.left)),
          pw.Expanded(flex: 4, child: pw.Text(faMoney(it.lineTotal), style: _strong(9.5), textAlign: pw.TextAlign.left)),
        ]),
      ));
    }
    return pw.Container(
      decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(10), border: pw.Border.all(color: _C.line, width: 0.8)),
      child: pw.ClipRRect(
        horizontalRadius: 10,
        verticalRadius: 10,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: rows),
      ),
    );
  }

  // --------------------------------------------------------- pay and totals
  pw.Widget _payBox(String label, String value, {PdfColor? color}) => pw.Expanded(
        child: pw.Container(
          height: 48,
          padding: const pw.EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: pw.BoxDecoration(color: _C.soft, borderRadius: pw.BorderRadius.circular(9)),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text(label, style: _label),
              pw.SizedBox(height: 4),
              pw.Text(value.trim().isEmpty ? '—' : pdfSafe(value.trim()), style: _strong(9.5, color), maxLines: 1, overflow: pw.TextOverflow.clip),
            ],
          ),
        ),
      );

  pw.Widget _payAndTotals() {
    final testTo = d.issuedAt.add(const Duration(days: StoreInfo.testDays));
    final List<pw.Widget> boxes;
    if (d.isSale) {
      final second = d.creditDue.trim().isNotEmpty
          ? _payBox('موعد تسویه مانده', faNum(d.creditDue), color: _C.amber)
          : _payBox(d.paymentMethod == 'نقدی' ? 'کارت / کارتخوان' : 'جزئیات پرداخت', faNum(d.paymentDetails));
      boxes = [
        pw.Row(children: [_payBox('روش پرداخت', d.paymentMethod), pw.SizedBox(width: 7), second]),
        pw.SizedBox(height: 7),
        pw.Row(children: [
          _payBox('فروشنده', d.adminName),
          pw.SizedBox(width: 7),
          d.hasPhone ? _payBox('پایان مهلت تست', faDate(testTo), color: _C.green) : _payBox('تحویل', 'حضوری'),
        ]),
      ];
    } else {
      boxes = [
        pw.Row(children: [
          _payBox('روش پرداخت به فروشنده', d.paymentMethod),
          pw.SizedBox(width: 7),
          _payBox('جزئیات واریز', faNum(d.paymentDetails)),
        ]),
        pw.SizedBox(height: 7),
        pw.Row(children: [_payBox('متصدی خرید', d.adminName), pw.SizedBox(width: 7), _payBox('توضیحات', d.description)]),
      ];
    }

    pw.Widget line(String a, String b, {PdfColor? color}) => pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _C.line, width: 0.8))),
          child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Text(a, style: pw.TextStyle(fontSize: 8.5, color: _C.muted)),
            pw.Text(b, style: _strong(9.5, color)),
          ]),
        );

    final totals = pw.Container(
      decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(10), border: pw.Border.all(color: _C.line, width: 0.8)),
      child: pw.ClipRRect(
        horizontalRadius: 10,
        verticalRadius: 10,
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          line('جمع کالاها', '${faMoney(d.subtotal)} تومان'),
          if (d.discount > 0) line('تخفیف', '${faMoney(d.discount)} تومان', color: _C.red),
          if (d.isSale && d.remaining > 0) ...[
            line('دریافتی', '${faMoney(d.paidAmount)} تومان', color: _C.green),
            line('مانده بدهی خریدار', '${faMoney(d.remaining)} تومان', color: _C.red),
          ],
          pw.Container(
            padding: const pw.EdgeInsets.fromLTRB(12, 9, 12, 9),
            decoration: pw.BoxDecoration(
              gradient: pw.LinearGradient(colors: [_C.blue, _C.blueDeep], begin: pw.Alignment.centerRight, end: pw.Alignment.centerLeft),
            ),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
                pw.Text(d.isSale ? 'مبلغ کل فاکتور' : 'مبلغ پرداختی به فروشنده', style: _strong(9.5, PdfColors.white)),
                pw.RichText(
                  text: pw.TextSpan(children: [
                    pw.TextSpan(text: faMoney(d.total), style: pw.TextStyle(font: black, fontSize: 15, color: PdfColors.white)),
                    pw.TextSpan(text: ' تومان', style: pw.TextStyle(fontSize: 8, color: PdfColors.white)),
                  ]),
                ),
              ]),
              pw.SizedBox(height: 3),
              pw.Text('به حروف: ${faWords(d.total)} تومان', style: pw.TextStyle(fontSize: 7.2, color: PdfColor.fromHex('#DCE7FF'))),
            ]),
          ),
        ]),
      ),
    );

    return pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Expanded(flex: 10, child: pw.Column(children: boxes)),
      pw.SizedBox(width: 9),
      pw.Expanded(flex: 9, child: totals),
    ]);
  }

  // -------------------------------------------------------------- trust row
  pw.Widget _trust(String ic, PdfColor fg, PdfColor bg, String title, String sub) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(9), border: pw.Border.all(color: _C.line, width: 0.8)),
          child: pw.Row(children: [
            pw.Container(
              width: 22,
              height: 22,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(color: bg, borderRadius: pw.BorderRadius.circular(7)),
              child: _icon(ic, fg, 13),
            ),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(title, style: _strong(8.3), maxLines: 1),
                pw.Text(sub, style: pw.TextStyle(fontSize: 6.5, color: _C.muted), maxLines: 1),
              ]),
            ),
          ]),
        ),
      );

  pw.Widget _trustRow() => pw.Row(children: [
        _trust(_icShield, _C.blue, _C.blueBg, 'ضمانت اصالت', 'سلامت سخت افزار و نرم افزار'),
        pw.SizedBox(width: 6),
        _trust(_icClock, _C.green, _C.greenBg, '${faNum(StoreInfo.testDays)} روز مهلت تست', 'بررسی کامل فنی دستگاه'),
        pw.SizedBox(width: 6),
        _trust(_icHeadset, _C.orange, _C.orangeBg, 'پشتیبانی رایگان', 'مشاوره و راه اندازی'),
        pw.SizedBox(width: 6),
        _trust(_icCard, _C.violet, _C.violetBg, 'خرید اقساطی', 'طرح اقساطی پرومکس'),
      ]);

  // ------------------------------------------------- seller declaration (buy)
  pw.Widget _declaration() {
    final name = pdfSafe(d.personName.trim()).isEmpty ? '........................' : pdfSafe(d.personName.trim());
    final nid = d.nationalId.trim().isEmpty ? '' : ' به کد ملی ${faNum(d.nationalId.trim())}';
    return _box(
      color: _C.amberBg,
      border: PdfColor.fromHex('#F6D9A8'),
      padding: const pw.EdgeInsets.fromLTRB(12, 9, 12, 9),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('اقرارنامه فروشنده', style: _strong(9, _C.amber)),
        pw.SizedBox(height: 4),
        pw.Text(
          'اینجانب $name$nid اقرار می کنم دستگاه فوق متعلق به خودم بوده، منشأ قانونی دارد و مبلغ ذکرشده را به طور کامل دریافت کرده ام. '
          'هرگونه ادعای مالکیت، سرقتی بودن یا مشکل رجیستری مربوط به پیش از تاریخ این معامله بر عهده اینجانب است.',
          style: const pw.TextStyle(fontSize: 7.8, lineSpacing: 2),
        ),
      ]),
    );
  }

  // ------------------------------------------------------------- signatures
  pw.Widget _sign(String title, String sub, {pw.Widget? extra}) => pw.Expanded(
        child: pw.Container(
          height: 58,
          margin: const pw.EdgeInsets.only(left: 8),
          padding: const pw.EdgeInsets.fromLTRB(11, 8, 11, 7),
          decoration: pw.BoxDecoration(
            borderRadius: pw.BorderRadius.circular(9),
            border: pw.Border.all(color: _C.dash, width: 0.9, style: pw.BorderStyle.dashed),
          ),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [pw.Text(title, style: _strong(8.5)), pw.Text(sub, style: pw.TextStyle(fontSize: 6.8, color: _C.muted))],
              ),
            ),
            if (extra != null) extra,
          ]),
        ),
      );

  pw.Widget _signatures() {
    final finger = pw.Container(
      width: 40,
      height: 42,
      decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(6), border: pw.Border.all(color: _C.line, width: 0.8)),
      child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        _icon(_icHand, _C.dash, 14),
        pw.SizedBox(height: 2),
        pw.Text('اثر انگشت', style: pw.TextStyle(fontSize: 5.5, color: _C.muted)),
      ]),
    );
    return pw.Row(children: [
      _sign('مهر و امضای فروشگاه', StoreInfo.name),
      d.isSale
          ? _sign('امضای خریدار', 'کالا را سالم و کامل، حضوری تحویل گرفتم.')
          : _sign('امضا و اثر انگشت فروشنده', 'مبلغ را به طور کامل دریافت کردم.', extra: finger),
      pw.Container(
        width: 62,
        height: 58,
        padding: const pw.EdgeInsets.all(5),
        decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(9), border: pw.Border.all(color: _C.line, width: 0.8)),
        child: pw.Column(children: [
          pw.Expanded(child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: 'https://${StoreInfo.site}/', drawText: false)),
          pw.SizedBox(height: 2),
          pw.Text('فروشگاه آنلاین', style: pw.TextStyle(fontSize: 5.8, color: _C.muted)),
        ]),
      ),
    ]);
  }

  pw.Widget _terms() {
    final String base;
    if (!d.isSale) {
      base = 'این رسید پس از امضای فروشنده معتبر است. مسئولیت صحت اطلاعات هویتی و مالکیت دستگاه با فروشنده است.';
    } else if (d.hasPhone) {
      base = 'مهلت تست ${faNum(StoreInfo.testDays)} روز از زمان تحویل است و دستگاه باید با جعبه و متعلقات کامل و بدون آسیب فیزیکی '
          'بازگردانده شود. این فاکتور به منزله ضمانت نامه فروشگاه است؛ لطفاً آن را نزد خود نگه دارید.';
    } else {
      base = 'کالای فروخته شده با ارائه همین فاکتور و بسته بندی سالم قابل پیگیری است. لطفاً فاکتور را نزد خود نگه دارید.';
    }
    final note = pdfSafe(d.description.trim());
    return pw.RichText(
      text: pw.TextSpan(style: pw.TextStyle(fontSize: 7, color: _C.muted, lineSpacing: 2), children: [
        pw.TextSpan(text: 'شرایط: ', style: _strong(7, _C.ink)),
        pw.TextSpan(text: base),
        if (d.isSale && note.isNotEmpty) ...[
          pw.TextSpan(text: '   توضیحات: ', style: _strong(7, _C.ink)),
          pw.TextSpan(text: note),
        ],
      ]),
    );
  }

  // ------------------------------------------------------------ contact bar
  pw.Widget _contactBar() {
    pw.Widget c(String ic, String t) => pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
          _icon(ic, _C.blue, 10),
          pw.SizedBox(width: 4),
          pw.Text(t, style: _strong(7.8), textDirection: pw.TextDirection.ltr),
        ]);
    return pw.Container(
      color: _C.head,
      padding: const pw.EdgeInsets.symmetric(horizontal: gx, vertical: 7),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        c(_icGlobe, StoreInfo.site),
        c(_icPhone, faNum(StoreInfo.phoneDisplay)),
        c(_icInsta, StoreInfo.instagram),
        c(_icSend, StoreInfo.telegram),
      ]),
    );
  }

  // --------------------------------------------------------------- test card
  pw.Widget _dashLine() => pw.Expanded(
        child: pw.Container(
          height: 1,
          decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _C.faint, width: 0.8, style: pw.BorderStyle.dashed))),
        ),
      );

  pw.Widget _testCard() {
    final phone = d.items.firstWhere((i) => i.isPhone);
    final testTo = d.issuedAt.add(const Duration(days: StoreInfo.testDays));
    final imei = [phone.imei1.trim(), phone.imei2.trim()].where((e) => e.isNotEmpty).join(' / ');
    pw.Widget kv(String k, pw.Widget v) =>
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [pw.Text(k, style: _label), pw.SizedBox(height: 3), v]);

    final cut = pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(gx, 5, gx - 6, 7),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
        _dashLine(),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6),
          child: pw.Text('کارت مهلت تست — نزد خریدار بماند', style: pw.TextStyle(fontSize: 6.5, color: _C.muted)),
        ),
        _dashLine(),
        pw.SizedBox(width: 4),
        _icon(_icScissors, _C.faint, 10),
      ]),
    );

    final card = pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(13, 10, 13, 10),
      decoration: pw.BoxDecoration(borderRadius: pw.BorderRadius.circular(11), border: pw.Border.all(color: _C.navy, width: 1.6)),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: pw.BoxDecoration(color: _C.navy, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text('کارت مهلت تست و ضمانت فروشگاه', style: _strong(7.8, PdfColors.white)),
          ),
          pw.Text('#${faNum(d.number)}', style: _strong(9, _C.blue)),
        ]),
        pw.SizedBox(height: 6),
        pw.Text(pdfSafe(phone.title), style: _strong(10), maxLines: 2),
        pw.SizedBox(height: 6),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(
            flex: 5,
            child: kv(
              'سریال (IMEI)',
              pw.Text(imei.isEmpty ? '—' : imei, style: pw.TextStyle(fontSize: 7.8, font: medium), textDirection: pw.TextDirection.ltr, maxLines: 1),
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(flex: 3, child: kv('تاریخ خرید', pw.Text(faDate(d.issuedAt), style: _strong(9.5)))),
          pw.Expanded(flex: 3, child: kv('مهلت تست تا', pw.Text(faDate(testTo), style: _strong(9.5, _C.green)))),
        ]),
        pw.SizedBox(height: 6),
        pw.Text(
          'در صورت بروز ایراد فنی تا پایان مهلت تست، دستگاه را همراه با جعبه، متعلقات کامل و همین کارت به فروشگاه بیاورید.',
          style: pw.TextStyle(fontSize: 6.8, color: _C.muted),
        ),
      ]),
    );

    final buyer = pdfSafe(d.personName.trim()).isEmpty ? 'مشتری حضوری' : pdfSafe(d.personName.trim());
    final side = pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      _box(
        padding: const pw.EdgeInsets.fromLTRB(10, 7, 10, 7),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('خریدار', style: _label),
          pw.SizedBox(height: 2),
          pw.Text(buyer, style: _strong(9.5), maxLines: 1),
          if (d.personPhone.trim().isNotEmpty) pw.Text(faNum(d.personPhone.trim()), style: pw.TextStyle(fontSize: 8, color: _C.muted)),
        ]),
      ),
      pw.SizedBox(height: 6),
      pw.Container(
        height: 36,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          borderRadius: pw.BorderRadius.circular(9),
          border: pw.Border.all(color: _C.dash, width: 0.9, style: pw.BorderStyle.dashed),
        ),
        child: pw.Text('مهر فروشگاه', style: pw.TextStyle(fontSize: 7, color: _C.faint)),
      ),
      pw.SizedBox(height: 5),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
        pw.Text('پشتیبانی: ', style: pw.TextStyle(fontSize: 7.5, color: _C.muted)),
        pw.Text(faNum(StoreInfo.phoneDisplay), style: _strong(7.5), textDirection: pw.TextDirection.ltr),
      ]),
    ]);

    return pw.Column(children: [
      cut,
      pw.Padding(
        padding: const pw.EdgeInsets.fromLTRB(gx, 0, gx, 16),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(flex: 7, child: card),
          pw.SizedBox(width: 10),
          pw.Expanded(flex: 3, child: side),
        ]),
      ),
    ]);
  }
}
