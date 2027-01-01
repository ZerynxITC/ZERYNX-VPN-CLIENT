import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
class ZvcPreferences extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  Locale locale = const Locale('en');
  ThemeMode themeMode = ThemeMode.dark;
  bool configured = false;
  Future<void> load() async {
    final language = await _storage.read(key: 'zvc.language');
    final theme = await _storage.read(key: 'zvc.theme');
    configured = await _storage.read(key: 'zvc.configured') == 'true';
    if (language != null && const {'fa', 'en', 'ru'}.contains(language)) locale = Locale(language);
    themeMode = theme == 'light' ? ThemeMode.light : ThemeMode.dark;
  }
  Future<void> update({required String language, required ThemeMode theme}) async {
    if (!const {'fa', 'en', 'ru'}.contains(language)) throw ArgumentError.value(language);
    await _storage.write(key: 'zvc.language', value: language);
    await _storage.write(key: 'zvc.theme', value: theme == ThemeMode.light ? 'light' : 'dark');
    await _storage.write(key: 'zvc.configured', value: 'true');
    locale = Locale(language);
    themeMode = theme;
    configured = true;
    notifyListeners();
  }
}
String zvcText(BuildContext context, String source) {
  final language = Localizations.localeOf(context).languageCode;
  return _translations[language]?[source] ?? source;
}
const Map<String, Map<String, String>> _translations = {
  'fa': {
    'Connect': 'اتصال', 'Status': 'وضعیت',
    'Protected': 'اتصال امن برقرار است',
    'Ready when you are': 'آمادهٔ اتصال',
    'Finding your route': 'در حال پیدا کردن مسیر اتصال',
    'VPN connection is active': 'اتصال VPN فعال است',
    'One tap. The best available route.': 'با یک لمس، بهترین مسیر موجود.',
    'TAP TO DISCONNECT': 'برای قطع اتصال لمس کنید',
    'TAP TO CONNECT': 'برای اتصال لمس کنید',
    'PLEASE WAIT': 'لطفاً صبر کنید',
    'Connection details are available in Status': 'جزئیات اتصال در بخش وضعیت',
    'Tunnel running · route verification pending': 'تونل فعال است · بررسی نهایی مسیر باقی مانده',
    'Connection status': 'وضعیت اتصال',
    'SCAN & TEST CONFIGS': 'اسکن و آزمایش کانفیگ‌ها',
    'STOP SCAN · KEEP RESULTS': 'توقف اسکن · حفظ نتایج',
    'SCANNING…': 'در حال اسکن…',
    'BEST AVAILABLE ROUTES': 'بهترین مسیرهای موجود',
    'No results yet. Start a scan.': 'هنوز نتیجه‌ای نیست. اسکن را شروع کنید.',
    'DISCONNECT': 'قطع اتصال',
    'Choose your experience': 'تجربهٔ خود را انتخاب کنید',
    'Language': 'زبان', 'Persian': 'فارسی', 'English': 'انگلیسی', 'Russian': 'روسی',
    'Appearance': 'ظاهر برنامه', 'Dark': 'تیره', 'Light': 'روشن',
    'Continue': 'ادامه', 'Settings': 'تنظیمات', 'Save changes': 'ذخیرهٔ تغییرات',
    'FIND YOUR BEST ROUTE.': 'بهترین مسیر اتصال را پیدا کن.',
    'Collect feeds, deduplicate profiles, probe endpoints through Xray and rank measured candidates for Smart Connect.': 'منابع را جمع‌آوری کن، کانفیگ‌های تکراری را حذف کن و با آزمایش Xray بهترین مسیرها را رتبه‌بندی کن.',
    'SMART CONNECT': 'اتصال هوشمند', 'DISCONNECT VPN TUNNEL': 'قطع اتصال VPN',
    'BEST REACHABLE CANDIDATES': 'بهترین سرورهای قابل اتصال',
    'No results yet. Start discovery to scan public feeds.': 'هنوز نتیجه‌ای وجود ندارد. برای بررسی منابع عمومی، جست‌وجو را شروع کنید.',
    'NETWORK DISCOVERY': 'کشف منابع شبکه', 'SOURCES OK': 'منابع موفق',
    'SOURCES FAILED': 'منابع ناموفق', 'CONFIGS FOUND': 'کانفیگ‌های پیدا‌شده',
    'ENDPOINTS CHECKED': 'سرورهای بررسی‌شده', 'TCP PREFLIGHT ONLY': 'فقط بررسی TCP',
    'XRAY HTTPS PROBE': 'آزمایش HTTPS با Xray',
    'Profiles and subscriptions': 'پروفایل‌ها و اشتراک‌ها',
    'PROFILES & SUBSCRIPTIONS': 'پروفایل‌ها و اشتراک‌ها',
    'Add HTTPS subscription': 'افزودن اشتراک HTTPS', 'Refresh list': 'به‌روزرسانی فهرست',
    'Subscription name': 'نام اشتراک', 'HTTPS URL': 'نشانی HTTPS', 'CANCEL': 'لغو',
    'ADD & SYNC': 'افزودن و همگام‌سازی', 'Import profiles': 'واردکردن پروفایل‌ها',
    'Collection name': 'نام مجموعه', 'Paste links or WireGuard configuration': 'پیوندها یا تنظیمات WireGuard را وارد کنید',
    'PASTE': 'چسباندن', 'IMPORT': 'واردکردن',
    'No saved profiles in this collection.': 'در این مجموعه پروفایلی ذخیره نشده است.',
    'Enable this collection before connecting.': 'پیش از اتصال، این مجموعه را فعال کنید.',
    'Delete collection?': 'حذف مجموعه؟', 'DELETE': 'حذف', 'DISMISS': 'بستن',
    'No collections yet. Import share links, a subscription text, or a standard WireGuard configuration.': 'هنوز مجموعه‌ای ندارید. پیوند اشتراک، متن کانفیگ یا تنظیمات WireGuard را وارد کنید.',
    'Sync now': 'همگام‌سازی', 'Export collection to clipboard': 'کپی مجموعه در کلیپ‌بورد', 'Delete': 'حذف',
  },
  'ru': {
    'Choose your experience': 'Настройте приложение',
    'Language': 'Язык', 'Persian': 'Персидский', 'English': 'Английский', 'Russian': 'Русский',
    'Appearance': 'Оформление', 'Dark': 'Тёмная', 'Light': 'Светлая',
    'Continue': 'Продолжить', 'Settings': 'Настройки', 'Save changes': 'Сохранить изменения',
    'FIND YOUR BEST ROUTE.': 'НАЙДИТЕ ЛУЧШИЙ МАРШРУТ.',
    'Collect feeds, deduplicate profiles, probe endpoints through Xray and rank measured candidates for Smart Connect.': 'Собирайте источники, удаляйте дубликаты, проверяйте узлы через Xray и ранжируйте их для умного подключения.',
    'SMART CONNECT': 'УМНОЕ ПОДКЛЮЧЕНИЕ', 'DISCONNECT VPN TUNNEL': 'ОТКЛЮЧИТЬ VPN',
    'BEST REACHABLE CANDIDATES': 'ЛУЧШИЕ ДОСТУПНЫЕ СЕРВЕРЫ',
    'No results yet. Start discovery to scan public feeds.': 'Пока нет результатов. Запустите поиск по открытым источникам.',
    'NETWORK DISCOVERY': 'ПОИСК ИСТОЧНИКОВ', 'SOURCES OK': 'УСПЕШНЫЕ ИСТОЧНИКИ',
    'SOURCES FAILED': 'ОШИБКИ ИСТОЧНИКОВ', 'CONFIGS FOUND': 'НАЙДЕНО КОНФИГУРАЦИЙ',
    'ENDPOINTS CHECKED': 'ПРОВЕРЕНО УЗЛОВ', 'TCP PREFLIGHT ONLY': 'ТОЛЬКО TCP-ПРОВЕРКА',
    'XRAY HTTPS PROBE': 'HTTPS-ПРОВЕРКА XRAY',
    'Profiles and subscriptions': 'Профили и подписки',
    'PROFILES & SUBSCRIPTIONS': 'ПРОФИЛИ И ПОДПИСКИ',
    'Add HTTPS subscription': 'Добавить HTTPS-подписку', 'Refresh list': 'Обновить список',
    'Subscription name': 'Название подписки', 'HTTPS URL': 'HTTPS-адрес', 'CANCEL': 'ОТМЕНА',
    'ADD & SYNC': 'ДОБАВИТЬ И СИНХРОНИЗИРОВАТЬ', 'Import profiles': 'Импорт профилей',
    'Collection name': 'Название коллекции', 'Paste links or WireGuard configuration': 'Вставьте ссылки или конфигурацию WireGuard',
    'PASTE': 'ВСТАВИТЬ', 'IMPORT': 'ИМПОРТ',
    'No saved profiles in this collection.': 'В этой коллекции нет сохранённых профилей.',
    'Enable this collection before connecting.': 'Включите коллекцию перед подключением.',
    'Delete collection?': 'Удалить коллекцию?', 'DELETE': 'УДАЛИТЬ', 'DISMISS': 'ЗАКРЫТЬ',
    'No collections yet. Import share links, a subscription text, or a standard WireGuard configuration.': 'Коллекций пока нет. Импортируйте ссылки, текст подписки или конфигурацию WireGuard.',
    'Sync now': 'Синхронизировать', 'Export collection to clipboard': 'Скопировать коллекцию', 'Delete': 'Удалить',
  },
};
