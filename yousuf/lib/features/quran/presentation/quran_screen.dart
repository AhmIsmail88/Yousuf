import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yousuf/app/theme/app_colors.dart';
import 'package:yousuf/core/utils/arabic_digits.dart';
import 'package:yousuf/l10n/generated/app_localizations.dart';

import 'mushaf_reader_screen.dart';
import 'quran_providers.dart';

/// فهرس المصحف: البحث + قائمة السور + متابعة القراءة (SPEC §7.3).
class QuranScreen extends ConsumerStatefulWidget {
  const QuranScreen({super.key});

  @override
  ConsumerState<QuranScreen> createState() => _QuranScreenState();
}

class _QuranScreenState extends ConsumerState<QuranScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openPage(int page) {
    // rootNavigator: القارئ ملء الشاشة بلا شريط التنقل السفلي
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => MushafReaderScreen(initialPage: page),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final query = ref.watch(searchQueryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tabQuran),
        actions: [
          IconButton(
            tooltip: 'متابعة القراءة',
            icon: const Icon(Icons.bookmark_outline),
            onPressed: () async {
              final page = await ref.read(lastReadPageProvider.future);
              if (mounted) _openPage(page);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'ابحث في القرآن…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          ref.read(searchQueryProvider.notifier).update('');
                        },
                      ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.shadow),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.shadow),
                ),
              ),
              onChanged: (value) =>
                  ref.read(searchQueryProvider.notifier).update(value),
            ),
          ),
          Expanded(
            child: query.trim().length < 2
                ? _SurahList(onOpenPage: _openPage)
                : _SearchResults(onOpenPage: _openPage),
          ),
        ],
      ),
    );
  }
}

class _SurahList extends ConsumerWidget {
  const _SurahList({required this.onOpenPage});

  final void Function(int page) onOpenPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahsAsync = ref.watch(surahsProvider);
    return surahsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('تعذر فتح المصحف: $error')),
      data: (surahs) => ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: surahs.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final surah = surahs[index];
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: _SurahNumberBadge(number: surah.id),
            title: Text(
              surah.nameAr,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontFamily: 'Amiri'),
            ),
            subtitle: Text(
              '${surah.isMakki ? 'مكية' : 'مدنية'} · '
              '${toHindiDigits('${surah.ayahCount}')} آية',
            ),
            trailing: Text(
              'ص ${toHindiDigits('${surah.startPage}')}',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            onTap: () => onOpenPage(surah.startPage),
          );
        },
      ),
    );
  }
}

class _SurahNumberBadge extends StatelessWidget {
  const _SurahNumberBadge({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.shadow.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        toHindiDigits('$number'),
        style: Theme.of(context)
            .textTheme
            .labelMedium
            ?.copyWith(color: AppColors.deepTeal),
      ),
    );
  }
}

class _SearchResults extends ConsumerWidget {
  const _SearchResults({required this.onOpenPage});

  final void Function(int page) onOpenPage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resultsAsync = ref.watch(searchResultsProvider);
    return resultsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(child: Text('تعذر البحث: $error')),
      data: (hits) {
        if (hits.isEmpty) {
          return const Center(child: Text('لا توجد نتائج'));
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: hits.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final hit = hits[index];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                hit.snippet,
                textDirection: TextDirection.rtl,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(fontFamily: 'Amiri', height: 1.8),
              ),
              subtitle: Text(
                '${hit.surahNameAr} · آية '
                '${toHindiDigits('${hit.ayah.number}')}',
              ),
              onTap: () => onOpenPage(hit.ayah.page),
            );
          },
        );
      },
    );
  }
}
