// تست ساخت فاکتور: هر سه نوع سند باید بدون خطا یک PDF یک‌صفحه‌ای بسازند.
// با INVOICE_OUT=/some/dir فایل‌های PDF برای بررسی چشمی ذخیره می‌شوند.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabdar_promax/invoice.dart';
import 'package:hesabdar_promax/invoice_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final at = DateTime(2026, 12, 10, 17, 40);

  final sale = InvoiceData(
    kind: InvoiceKind.sale,
    number: 'PS-1287',
    issuedAt: at,
    personName: 'علی رضایی',
    personPhone: '09120000000',
    items: const [
      InvoiceItem(
        title: 'Apple iPhone 13 Pro Max 256GB',
        imei1: '356789104455221',
        imei2: '356789104455239',
        registryStatus: 'انجام شد (سفید)',
        hamtaVerified: true,
        tags: ['Apple'],
        unitPrice: 47295000,
      ),
    ],
    paid: 40000000,
    paymentMethod: 'قرضی',
    creditDue: '1405/10/05',
    adminName: 'کوخا',
    description: 'گلس هدیه داده شد',
  );

  final purchase = InvoiceData(
    kind: InvoiceKind.purchase,
    number: 'PB-1290',
    issuedAt: at,
    personName: 'محمد احمدی',
    personPhone: '09140000000',
    nationalId: '0012345678',
    items: const [
      InvoiceItem(title: 'Samsung Galaxy S23 Ultra', imei1: '351234567890123', registryStatus: 'نشده', hamtaVerified: false, unitPrice: 38000000),
    ],
    adminName: 'کوخا',
  );

  final out = Platform.environment['INVOICE_OUT'];

  Future<void> check(String name, InvoiceData d) async {
    final bytes = await InvoiceHelper.build(d);
    expect(bytes.length, greaterThan(10000));
    final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(String.fromCharCodes(bytes)).length;
    expect(pages, 1, reason: '$name باید دقیقاً یک صفحه باشد');
    if (out != null) File('$out/$name.pdf').writeAsBytesSync(bytes);
  }

  test('فاکتور فروش با کارت تست و کد ملی خالی', () => check('sale', sale));
  test('فاکتور فروش بدون کارت تست', () => check('sale_nocard', sale.copyWith(testCard: false)));
  test('رسید خرید', () => check('purchase', purchase));

  test('عدد به حروف', () {
    expect(faWords(147745000), 'یکصد و چهل و هفت میلیون و هفتصد و چهل و پنج هزار');
    expect(faWords(12), 'دوازده');
    expect(faMoney(1250000), '۱,۲۵۰,۰۰۰');
  });

  test('چاپ دوباره از ردیف انبار (مقادیر رشته‌ای سرور)', () async {
    final row = <String, dynamic>{
      'id': '77', 'brand': 'Xiaomi', 'model': 'Redmi Note 13', 'imei': '861234567890123', 'imei2': null,
      'sale_price': '12500000', 'paid_amount': '12500000', 'remaining_amount': '0', 'payment_method': 'نقدی',
      'buyer_name': 'رضا', 'buyer_phone': '09130000000', 'buyer_national_id': '', 'sold_by_admin': 'کوخا',
      'sale_date': '2026-12-09 11:05:00', 'sale_time': '11:5 - 1405/9/18', 'registry_status': 'انجام شد (سفید)',
      'hamta_verified': '1', 'status': 'SOLD',
    };
    final d = saleInvoiceFromRow(row);
    expect(d.number, 'PS-77');
    expect(d.total, 12500000);
    expect(d.remaining, 0);
    expect(d.nationalId, '');
    expect(d.issuedAt, DateTime(2026, 12, 9, 11, 5));
    await check('reprint', d);
    // بدون sale_date: از متن شمسی خوانده می‌شود
    expect(parseDealTime(null, '18:46 - 1405/9/14'), DateTime(2026, 12, 5, 18, 46));
  });
}
