// صفحه‌ی پیش‌نمایش، چاپ و اشتراک فاکتور + تبدیل رکوردهای انبار به فاکتور
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'colors.dart';
import 'invoice.dart';

int _int(dynamic v) => int.tryParse('${v ?? ''}'.replaceAll(',', '').split('.').first) ?? 0;
String _str(dynamic v) => (v == null || '$v' == 'null') ? '' : '$v'.trim();

/// زمان معامله از رکورد سرور: اول sale_date/purchase_date میلادی، بعد متن «H:mm - y/m/d» شمسی.
DateTime parseDealTime(dynamic gregorian, dynamic shamsiText) {
  final g = DateTime.tryParse(_str(gregorian).replaceFirst(' ', 'T'));
  if (g != null) return g;
  final m = RegExp(r'(\d{1,2}):(\d{2})\s*-\s*(\d{4})/(\d{1,2})/(\d{1,2})').firstMatch(_str(shamsiText));
  if (m != null) {
    try {
      final d = Jalali(int.parse(m[3]!), int.parse(m[4]!), int.parse(m[5]!)).toDateTime();
      return DateTime(d.year, d.month, d.day, int.parse(m[1]!), int.parse(m[2]!));
    } catch (_) {}
  }
  return DateTime.now();
}

String phoneTitle(dynamic brand, dynamic model) {
  final t = '${_str(brand)} ${_str(model)}'.trim();
  return t.isEmpty ? 'گوشی موبایل' : t;
}

bool? _hamta(dynamic v) {
  final s = _str(v);
  if (s.isEmpty) return null;
  return s == '1' || s == 'true';
}

/// فاکتور فروش از روی ردیف جدول phones (برای چاپ دوباره از انبار)
InvoiceData saleInvoiceFromRow(Map<String, dynamic> r) {
  final total = _int(r['sale_price']);
  final remaining = _int(r['remaining_amount']);
  return InvoiceData(
    kind: InvoiceKind.sale,
    number: 'PS-${_str(r['id'])}',
    issuedAt: parseDealTime(r['sale_date'], r['sale_time']),
    personName: _str(r['buyer_name']),
    personPhone: _str(r['buyer_phone']),
    nationalId: _str(r['buyer_national_id']),
    items: [
      InvoiceItem(
        title: phoneTitle(r['brand'], r['model']),
        imei1: _str(r['imei']),
        imei2: _str(r['imei2']),
        registryStatus: _str(r['registry_status']),
        hamtaVerified: _hamta(r['hamta_verified']),
        unitPrice: total,
      ),
    ],
    paid: r['paid_amount'] != null ? _int(r['paid_amount']) : total - remaining,
    paymentMethod: _str(r['payment_method']).isEmpty ? 'نقدی' : _str(r['payment_method']),
    paymentDetails: _str(r['payment_details']),
    creditDue: remaining > 0 ? _str(r['credit_due_shamsi']) : '',
    adminName: _str(r['sold_by_admin']),
    description: _str(r['description']),
  );
}

/// رسید خرید از روی ردیف جدول phones
InvoiceData purchaseInvoiceFromRow(Map<String, dynamic> r) => InvoiceData(
      kind: InvoiceKind.purchase,
      number: 'PB-${_str(r['id'])}',
      issuedAt: parseDealTime(r['purchase_date'] ?? r['created_at'], r['entry_time']),
      personName: _str(r['seller_name']),
      personPhone: _str(r['seller_phone']),
      nationalId: _str(r['seller_nid']),
      items: [
        InvoiceItem(
          title: phoneTitle(r['brand'], r['model']),
          imei1: _str(r['imei']),
          imei2: _str(r['imei2']),
          registryStatus: _str(r['registry_status']),
          hamtaVerified: _hamta(r['hamta_verified']),
          unitPrice: _int(r['purchase_price']),
        ),
      ],
      adminName: _str(r['created_by_admin']),
      description: r['status'] == 'SOLD' ? '' : _str(r['description']),
    );

/// پیش‌نمایش فاکتور با دکمه‌های بزرگ چاپ و اشتراک.
/// [justSaved] یعنی همین الان معامله ثبت شده و یک نوار موفقیت بالای صفحه نشان داده می‌شود.
class InvoiceScreen extends StatefulWidget {
  final InvoiceData data;
  final bool justSaved;
  final String doneLabel;
  const InvoiceScreen({super.key, required this.data, this.justSaved = false, this.doneLabel = 'بستن'});

  static Future<void> open(BuildContext context, InvoiceData data, {bool justSaved = false, String doneLabel = 'بستن'}) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => InvoiceScreen(data: data, justSaved: justSaved, doneLabel: doneLabel)),
    );
  }

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  late bool testCard = widget.data.testCard;
  bool busy = false;

  InvoiceData get data => widget.data.copyWith(testCard: testCard);
  Future<Uint8List> _bytes() => InvoiceHelper.build(data);

  Future<void> _run(Future<void> Function() job, String errorText) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$errorText: $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _print() => _run(
        () async => Printing.layoutPdf(name: data.fileName, onLayout: (_) => _bytes()),
        'چاپ انجام نشد',
      );

  Future<void> _share() => _run(
        () async => Printing.sharePdf(bytes: await _bytes(), filename: data.fileName),
        'اشتراک‌گذاری انجام نشد',
      );

  @override
  Widget build(BuildContext context) {
    final d = data;
    final title = d.isSale ? 'فاکتور فروش #${d.number}' : 'رسید خرید #${d.number}';
    return Scaffold(
      backgroundColor: const Color(0xFFE9EEF5),
      appBar: AppBar(title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
      body: Column(
        children: [
          if (widget.justSaved) _successBanner(d),
          if (d.isSale && d.hasPhone)
            Container(
              color: Colors.white,
              child: SwitchListTile(
                dense: true,
                value: testCard,
                activeColor: PromaxColors.greenAction,
                onChanged: (v) => setState(() => testCard = v),
                secondary: const Icon(Icons.content_cut_rounded, color: PromaxColors.textMuted),
                title: const Text('کارت جداشدنی «مهلت تست» پایین برگه', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text('مهلت تست ${faNum(StoreInfo.testDays)} روزه تا ${faDate(d.issuedAt.add(const Duration(days: StoreInfo.testDays)))}',
                    style: const TextStyle(fontSize: 11)),
              ),
            ),
          Expanded(
            child: PdfPreview(
              key: ValueKey(testCard),
              build: (_) => _bytes(),
              useActions: false,
              canChangeOrientation: false,
              canChangePageFormat: false,
              canDebug: false,
              pdfFileName: d.fileName,
              maxPageWidth: 720,
              loadingWidget: const Center(child: CircularProgressIndicator()),
              scrollViewDecoration: const BoxDecoration(color: Color(0xFFE9EEF5)),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -2))],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: PromaxColors.blueAction),
                      onPressed: busy ? null : _print,
                      icon: busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.print_rounded),
                      label: const Text('چاپ A4'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: busy ? null : _share,
                      icon: const Icon(Icons.ios_share_rounded),
                      label: const Text('ارسال PDF'),
                    ),
                  ),
                ],
              ),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(widget.doneLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _successBanner(InvoiceData d) {
    final debt = d.isSale && d.remaining > 0;
    final color = debt ? const Color(0xFFB45309) : PromaxColors.greenAction;
    final text = d.isSale ? 'فروش ثبت شد — ${faMoney(d.total)} تومان' : 'خرید ثبت شد — ${faMoney(d.total)} تومان';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      color: color.withOpacity(0.1),
      child: Row(
        children: [
          Icon(debt ? Icons.info_rounded : Icons.check_circle_rounded, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 13.5)),
                if (debt) Text('مانده‌ی بدهی خریدار: ${faMoney(d.remaining)} تومان', style: TextStyle(color: color, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
