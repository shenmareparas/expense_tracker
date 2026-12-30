import '../../../app/supabase_config.dart';

import 'package:material_ui/material_ui.dart';

import '../../../models/profile.dart';
import '../../../theme/app_tokens.dart';
import '../../../utils/avatar_colors.dart';
import '../../../utils/haptics.dart';
import '../../../viewmodels/split_viewmodel.dart';

/// Keyboard-safe multi-select bottom sheet for picking friends to split with.
class SplitPartnerPickerSheet extends StatefulWidget {
  final SplitViewModel splitVM;
  final List<ProfileModel> selectedPartners;
  final ValueChanged<ProfileModel> onTogglePartner;
  final void Function(void Function() onAdded) onAddNewPerson;

  const SplitPartnerPickerSheet({
    super.key,
    required this.splitVM,
    required this.selectedPartners,
    required this.onTogglePartner,
    required this.onAddNewPerson,
  });

  @override
  State<SplitPartnerPickerSheet> createState() =>
      _SplitPartnerPickerSheetState();
}

class _SplitPartnerPickerSheetState extends State<SplitPartnerPickerSheet> {
  String _searchQuery = '';
  final _search = TextEditingController();
  ProfileModel? _match;
  String? _notice;
  bool _loading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _changed(String text) {
    setState(() {
      _searchQuery = text;
      _notice = null;
      _match = null;
      _loading = false;
    });
  }

  Future<void> _lookup() async {
    final query = _searchQuery;
    if (_loading || !query.contains('@')) return;
    setState(() => _loading = true);
    try {
      final rows = await SupabaseConfig.client.rpc(
        'find_split_partner',
        params: {'address': query.trim()},
      ) as List;
      if (!mounted || query != _searchQuery) return;
      setState(() {
        _loading = false;
        _match = rows.isEmpty ? null : ProfileModel.fromJson(rows.first);
        _notice = rows.isEmpty ? 'No verified account found' : null;
      });
    } catch (_) {
      if (mounted && query == _searchQuery) {
        setState(() {
          _loading = false;
          _notice = 'Lookup unavailable. Try again in a minute.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final allProfiles = widget.splitVM.orderedPartnerProfiles
        .where((p) => !widget.splitVM.isFriendHidden(p.id))
        .toList();

    if (_match != null && !allProfiles.contains(_match)) {
      allProfiles.add(_match!);
    }
    final filteredProfiles = _searchQuery.trim().isEmpty
        ? allProfiles
        : allProfiles.where((p) {
            final q = _searchQuery.toLowerCase();
            return p.displayName.toLowerCase().contains(q) ||
                p.email.toLowerCase().contains(q);
          }).toList();

    final selectedCount = widget.selectedPartners.length;
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    final keyboardInset = isCurrentRoute
        ? MediaQuery.viewInsetsOf(context).bottom
        : 0.0;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.84,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0A0A0A) : theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadii.hero),
        ),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(
            alpha: isDark ? 0.15 : 0.08,
          ),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pinned header
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: isDark ? 0.3 : 0.6,
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(AppRadii.hero),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.group_add_rounded,
                          color: theme.colorScheme.primary,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Add Friends to Split',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              selectedCount == 0
                                  ? 'Tap friends to select'
                                  : '$selectedCount friend${selectedCount > 1 ? 's' : ''} selected',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: theme.colorScheme.onSurface,
                      ),
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),

              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search friends or enter full email',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _search.clear();
                              _changed('');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: isDark
                        ? Colors.white.withValues(alpha: 0.05)
                        : theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.4,
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: AppRadii.mdBorder,
                      borderSide: BorderSide.none,
                    ),
                  ),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _lookup(),
                  onChanged: _changed,
                ),
              ),

              if (_searchQuery.contains('@') && _match == null)
                TextButton.icon(
                  onPressed: _loading ? null : _lookup,
                  icon: const Icon(Icons.person_search_outlined),
                  label: Text(
                    _loading ? 'Searching…' : 'Find account by email',
                  ),
                ),
              if (_notice != null) Text(_notice!),
              // Scrollable list (lazy SliverList.separated)
              Flexible(
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 2,
                            ),
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.person_add_alt_1_rounded,
                                color: theme.colorScheme.primary,
                                size: 20,
                              ),
                            ),
                            title: Text(
                              'Add new person',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              'Add someone not registered yet',
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            trailing: Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 14,
                              color: theme.colorScheme.primary,
                            ),
                            onTap: () {
                              widget.onAddNewPerson(() {
                                if (mounted) setState(() {});
                              });
                            },
                          ),
                          Divider(
                            height: 1,
                            color: theme.colorScheme.outline.withValues(
                              alpha: 0.12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (filteredProfiles.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              _searchQuery.isNotEmpty
                                  ? 'No friends found matching "$_searchQuery"'
                                  : 'No friends available. Add someone above!',
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        sliver: SliverList.separated(
                          itemCount: filteredProfiles.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            color: theme.colorScheme.outline.withValues(
                              alpha: 0.08,
                            ),
                          ),
                          itemBuilder: (_, index) {
                            final partner = filteredProfiles[index];
                            final isSelected = widget.selectedPartners.any(
                              (p) => p.id == partner.id,
                            );
                            final colors = AvatarColors.forKey(
                              partner.id,
                              isDark: isDark,
                            );

                            return ListTile(
                              selected: isSelected,
                              selectedTileColor: theme.colorScheme.primary
                                  .withValues(alpha: isDark ? 0.12 : 0.06),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 4,
                              ),
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundColor: colors.background,
                                child: Text(
                                  partner.displayName.isNotEmpty
                                      ? partner.displayName[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    color: colors.foreground,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              title: Text(
                                partner.displayName,
                                style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                              ),
                              subtitle: Text(
                                partner.email,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              trailing: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? theme.colorScheme.primary
                                      : Colors.transparent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isSelected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.outline.withValues(
                                            alpha: 0.4,
                                          ),
                                    width: 2,
                                  ),
                                ),
                                child: isSelected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                              onTap: () {
                                AppHaptics.selectionClick(context);
                                widget.onTogglePartner(partner);
                                setState(() {});
                              },
                            );
                          },
                        ),
                      ),
                    if (keyboardInset > 0)
                      SliverToBoxAdapter(
                        child: SizedBox(height: keyboardInset),
                      ),
                  ],
                ),
              ),

              // Pinned Done bar
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0A0A0A)
                      : theme.colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: theme.colorScheme.outline.withValues(
                        alpha: isDark ? 0.15 : 0.08,
                      ),
                    ),
                  ),
                ),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: () {
                      AppHaptics.lightImpact(context);
                      Navigator.pop(context);
                    },
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadii.mdBorder,
                      ),
                    ),
                    child: Text(
                      selectedCount > 0
                          ? 'Done ($selectedCount Selected)'
                          : 'Done',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
