import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../data/printed_mushaf_store.dart';
import '../data/riwaya_store.dart';
import 'mushaf_chooser_screen.dart';
import 'printed_mushaf_reader.dart';
import 'quran_screen.dart';
import 'riwaya_screen.dart';

/// مصحف المستخدم الافتراضي: [text] أو معرّف رواية ([Riwaya]) أو طبعة مصوّرة.
/// null = لم يختر بعد، فيُسأل كلما فتح المصحف.
class DefaultMushaf extends Notifier<String?> {
  static const text = 'text';
  static String printed(PrintedMushaf m) => 'printed:${m.id}';

  static const _key = 'quran.default_mushaf';

  @override
  String? build() => ref.watch(sharedPreferencesProvider).getString(_key);

  /// يجعله الافتراضي، أو يلغيه إن كان هو الافتراضي.
  void toggle(String id) {
    final prefs = ref.read(sharedPreferencesProvider);
    if (state == id) {
      prefs.remove(_key);
      state = null;
    } else {
      prefs.setString(_key, id);
      state = id;
    }
  }
}

final defaultMushafProvider = NotifierProvider<DefaultMushaf, String?>(
  DefaultMushaf.new,
);

/// تبويب المصحف: يفتح المصحف الافتراضي مباشرة، وإلا شاشة الاختيار.
class MushafHomeScreen extends ConsumerWidget {
  const MushafHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(defaultMushafProvider);
    switch (choice) {
      case null:
        return const MushafChooserScreen();
      case DefaultMushaf.text:
        return const QuranScreen(asTab: true);
    }
    if (Riwaya.byId(choice) case final riwaya?) {
      return RiwayaScreen(riwaya, key: ValueKey(riwaya.id), asTab: true);
    }
    final editions = ref.watch(printedMushafsProvider);
    if (editions.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    for (final m in editions.value ?? const <PrintedMushaf>[]) {
      if (DefaultMushaf.printed(m) == choice) {
        return PrintedMushafReader(key: ValueKey(m.id), mushaf: m, asTab: true);
      }
    }
    // طبعة لم تعد في الفهرس.
    return const MushafChooserScreen();
  }
}

/// زر شريط العنوان للعودة إلى اختيار المصحف.
class ChooseMushafButton extends StatelessWidget {
  const ChooseMushafButton({super.key});

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => context.push('/mushafs'),
    child: Text(context.tr('المصاحف', 'Mushafs')),
  );
}
