import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../data/printed_mushaf_store.dart';
import '../data/riwaya_store.dart';
import 'mushaf_home_screen.dart' show DefaultMushaf, defaultMushafProvider;
import 'printed_mushaf_reader.dart';

/// اختيار المصحف حسب الرواية: نص التطبيق، أو طبعة مصوّرة تُفتح صفحةً صفحة
/// أو تُنزَّل كاملة. النجمة تجعل المصحف هو الافتراضي.
class MushafChooserScreen extends ConsumerWidget {
  const MushafChooserScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editions = ref.watch(printedMushafsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('اختر المصحف', 'Choose a mushaf'))),
      body: editions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                context.tr(
                  'اضغط النجمة ليصبح المصحف هو الافتراضي ويُفتح مباشرة. صفحات الطبعات المصوّرة تأتي من الإنترنت وتُحفظ على جهازك، أو نزّل الطبعة كاملة.',
                  'Tap the star to make a mushaf your default so it opens directly. Scanned pages come from the internet and stay on your device, or download the whole edition.',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            for (final (name, nameEn) in [
              ('حفص عن عاصم', 'Hafs ‘an ‘Asim'),
              for (final r in Riwaya.all) (r.name, r.nameEn),
            ]) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: Text(
                  context.tr(name, nameEn),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.primary),
                ),
              ),
              if (name == 'حفص عن عاصم')
                _TextCard(
                  id: DefaultMushaf.text,
                  route: '/mushaf-text',
                  title: context.tr('مصحف التطبيق', 'App mushaf'),
                  subtitle: context.tr(
                    'نص مكتوب مع البحث والتلاوة والتفسير',
                    'Text with search, recitation and tafsir',
                  ),
                ),
              for (final r in Riwaya.all)
                if (r.name == name)
                  _TextCard(
                    id: r.id,
                    route: '/riwaya/${r.id}',
                    title: context.tr(r.title, r.titleEn),
                    subtitle: context.tr('نص مكتوب', 'Text'),
                  ),
              for (final m in list)
                if (m.riwaya == name) _EditionCard(m),
            ],
          ],
        ),
      ),
    );
  }
}

/// نجمة «الافتراضي».
class _DefaultStar extends ConsumerWidget {
  const _DefaultStar(this.id);
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(defaultMushafProvider) == id;
    return IconButton(
      tooltip: on
          ? context.tr('إلغاء الافتراضي', 'Remove as default')
          : context.tr('اجعله الافتراضي', 'Make default'),
      icon: Icon(on ? Icons.star : Icons.star_border),
      color: on ? Theme.of(context).colorScheme.primary : null,
      onPressed: () {
        // من التبويب نفسه يحلّ المصحف محل هذه الشاشة؛ ومن فوقه نعود إليه.
        final pushed = GoRouterState.of(context).matchedLocation == '/mushafs';
        ref.read(defaultMushafProvider.notifier).toggle(id);
        if (pushed && !on) context.pop();
      },
    );
  }
}

/// مصحف نصّي داخل التطبيق.
class _TextCard extends StatelessWidget {
  const _TextCard({
    required this.id,
    required this.route,
    required this.title,
    required this.subtitle,
  });
  final String id;
  final String route;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      leading: SizedBox(
        width: 64,
        child: Icon(
          Icons.menu_book,
          size: 40,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: _DefaultStar(id),
      onTap: () => context.push(route),
    ),
  );
}

class _EditionCard extends ConsumerWidget {
  const _EditionCard(this.m);
  final PrintedMushaf m;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(printedDownloadsProvider.select((s) => s[m.id]));
    final saved = ref.watch(printedSavedProvider(m)).value ?? 0;
    final running = progress != null && progress >= 0;
    final complete = saved >= m.pages;
    final mb = (m.bytes / (1024 * 1024)).round();
    final downloads = ref.read(printedDownloadsProvider.notifier);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Navigator.of(context, rootNavigator: true).push(
            MaterialPageRoute<void>(
              builder: (_) => PrintedMushafReader(mushaf: m),
            ),
          );
          if (context.mounted) ref.invalidate(printedSavedProvider(m));
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset(m.thumbnail, width: 64, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr(m.name, m.nameEn),
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    if (running) ...[
                      LinearProgressIndicator(value: progress),
                      const SizedBox(height: 4),
                      Text(
                        context.digits('${(progress * 100).floor()}%'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ] else
                      Text(
                        progress != null
                            ? context.tr(
                                'تعذّر التنزيل — تحقّق من الاتصال',
                                'Download failed — check your connection',
                              )
                            : complete
                            ? context.tr(
                                'محفوظ على الجهاز',
                                'Saved on this device',
                              )
                            : context.digits(
                                context.tr(
                                  '${m.pages} صفحة · $mb م.ب',
                                  '${m.pages} pages · $mb MB',
                                ),
                              ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: progress != null
                              ? theme.colorScheme.error
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
              if (running)
                IconButton(
                  tooltip: context.tr('إيقاف', 'Stop'),
                  icon: const Icon(Icons.stop_circle_outlined),
                  onPressed: () => downloads.cancel(m),
                )
              else ...[
                if (!complete)
                  IconButton(
                    tooltip: context.tr('تنزيل', 'Download'),
                    icon: const Icon(Icons.download_outlined),
                    onPressed: () => downloads.start(m),
                  ),
                if (saved > 0)
                  IconButton(
                    tooltip: context.tr('حذف', 'Delete'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _confirmDelete(context, downloads),
                  ),
              ],
              _DefaultStar(DefaultMushaf.printed(m)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    PrintedDownloads downloads,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr(m.name, m.nameEn)),
        content: Text(
          context.tr(
            'حذف صفحات هذه الطبعة من جهازك؟',
            'Delete this edition’s pages from your device?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (yes ?? false) await downloads.delete(m);
  }
}
