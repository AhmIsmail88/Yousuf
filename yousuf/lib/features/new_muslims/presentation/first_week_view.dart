import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:yousuf/core/l10n/formatters.dart';
import 'package:yousuf/core/l10n/tr.dart';

import '../../../core/prefs/shared_preferences_provider.dart';
import '../../history/data/library_store.dart';
import '../../history/domain/library_catalog.dart';
import '../../history/presentation/history_screen.dart';
import '../domain/first_week.dart';

/// الأيام التي علّمها القارئ «أتممت التدريب» — بمفتاح المسار ورقم اليوم،
/// فيبقى تقدّمه إن غيّر اللغة أو حُدّث المحتوى.
class FirstWeekProgress extends Notifier<Set<int>> {
  static const _key = 'first_week.done';

  @override
  Set<int> build() => {
    for (final d
        in ref.watch(sharedPreferencesProvider).getStringList(_key) ??
            const <String>[])
      ?int.tryParse(d),
  };

  void toggle(int day) {
    final next = {...state};
    if (!next.remove(day)) next.add(day);
    state = next;
    ref.read(sharedPreferencesProvider).setStringList(_key, [
      for (final d in next.toList()..sort()) '$d',
    ]);
  }
}

final firstWeekProgressProvider = NotifierProvider<FirstWeekProgress, Set<int>>(
  FirstWeekProgress.new,
);

Future<void> openPublisherPage(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// «ابدأ هنا»: مسار أول أسبوع بعد الشهادة بلغة [language] (وإلا الإنجليزية).
/// كل الأيام مفتوحة من البداية؛ الأيام خطة تعلّم لا فترة انتظار.
class FirstWeekView extends ConsumerWidget {
  const FirstWeekView({super.key, required this.language});

  final String? language;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(firstWeekProvider);
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (week) {
        final code = week.tracks.containsKey(language) ? language! : 'en';
        final track = week.tracks[code]!;
        final done = ref.watch(firstWeekProgressProvider);
        final next = track.days
            .where((d) => !done.contains(d.day))
            .map((d) => d.day)
            .firstOrNull;
        final theme = Theme.of(context);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            if (language != null && code != language)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  context.tr(
                    'المسار غير متاح بهذه اللغة بعد، فيُعرض بالإنجليزية.',
                    'This path is not available in this language yet; showing English.',
                  ),
                  style: theme.textTheme.labelSmall,
                ),
              ),
            if (track.underReview)
              Card(
                color: theme.colorScheme.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    context.tr(
                      'نص تعليمي جديد لم تكتمل مراجعته الشرعية واللغوية بعد. الكتب والمرئيات المرتبطة منسوبة إلى ناشريها.',
                      'New teaching text; its scholarly and language review is not finished yet. Linked books and videos belong to their publishers.',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(track.title, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(track.introduction),
                  ],
                ),
              ),
            ),
            for (final day in track.days)
              _DayCard(
                week: week,
                day: day,
                done: done.contains(day.day),
                current: day.day == next,
              ),
          ],
        );
      },
    );
  }
}

class _DayCard extends ConsumerWidget {
  const _DayCard({
    required this.week,
    required this.day,
    required this.done,
    required this.current,
  });

  final FirstWeek week;
  final WeekDay day;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final downloaded =
        ref.watch(downloadedLibraryProvider).value ?? const <String>{};
    final progress = ref.watch(libraryDownloadsProvider);
    return Card(
      margin: const EdgeInsets.only(top: 12),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: current,
        leading: CircleAvatar(
          backgroundColor: done
              ? theme.colorScheme.primary
              : theme.colorScheme.secondaryContainer,
          child: done
              ? Icon(Icons.check, color: theme.colorScheme.onPrimary)
              : Text(context.digits('${day.day}')),
        ),
        title: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(day.title, textAlign: TextAlign.start),
        ),
        subtitle: Text(
          context.tr('اليوم ${context.digits(day.day)}', 'Day ${day.day}'),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(day.summary),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.edit_note,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        day.exercise,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final r in day.resources)
            if (r.book != null)
              if (libraryBook(r.book!) case final book?)
                LibraryBookTile(
                  book: book,
                  downloaded: downloaded.contains(book.slug),
                  progress: progress[book.slug],
                )
              else
                const SizedBox.shrink()
            else if (r.video != null)
              if (week.video(r.video!) case final v?)
                PublisherLinkTile(link: v, icon: Icons.ondemand_video_outlined)
              else
                const SizedBox.shrink()
            else if (r.link != null)
              if (week.link(r.link!) case final l?)
                PublisherLinkTile(link: l, icon: Icons.menu_book_outlined)
              else
                const SizedBox.shrink()
            else if (r.url != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.open_in_new),
                title: Text(r.label ?? r.url!),
                subtitle: Text(Uri.parse(r.url!).host),
                onTap: () => openPublisherPage(r.url!),
              ),
          const SizedBox(height: 4),
          FilledButton.tonalIcon(
            onPressed: () =>
                ref.read(firstWeekProgressProvider.notifier).toggle(day.day),
            icon: Icon(done ? Icons.undo : Icons.check),
            label: Text(
              done
                  ? context.tr('إلغاء «أتممت التدريب»', 'Undo “Practice done”')
                  : context.tr('أتممت التدريب', 'Practice done'),
            ),
          ),
        ],
      ),
    );
  }
}

/// رابط إلى صفحة الناشر يُفتح في المتصفح (لا يُنسخ المحتوى).
class PublisherLinkTile extends StatelessWidget {
  const PublisherLinkTile({super.key, required this.link, required this.icon});

  final PublisherLink link;
  final IconData icon;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icon),
    title: Text(link.title),
    subtitle: Text(
      '${link.credit} · ${Uri.parse(link.url).host}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: const Icon(Icons.open_in_new, size: 18),
    onTap: () => openPublisherPage(link.url),
  );
}
