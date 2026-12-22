import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/category.dart';
import '../../theme/app_tokens.dart';
import '../../utils/category_icons.dart';
import '../../utils/haptics.dart';
import '../../viewmodels/category_viewmodel.dart';
import '../../widgets/app_dialog.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state_view.dart';

class ManageCategoriesPage extends StatefulWidget {
  const ManageCategoriesPage({super.key});

  @override
  State<ManageCategoriesPage> createState() => _ManageCategoriesPageState();
}

class _ManageCategoriesPageState extends State<ManageCategoriesPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final vm = context.read<CategoryViewModel>();
      if (vm.categories.isEmpty) {
        vm.loadCategories();
      }
    });
  }

  Future<void> _showCategoryDialog({
    CategoryModel? category,
    required String initialType,
  }) async {
    final name = await showAppTextInputDialog(
      context: context,
      icon: category == null ? Icons.category_rounded : Icons.edit_rounded,
      title: category == null ? 'Add Category' : 'Edit Category',
      labelText: 'Category Name',
      hintText: 'e.g. Shopping, Travel',
      prefixIcon: Icons.label_outline_rounded,
      confirmLabel: category == null ? 'Add' : 'Save',
      initialValue: category?.name ?? '',
      emptyErrorText: 'Please enter a category name',
      maxLength: 40,
    );
    if (name == null || !mounted) return;

    final viewModel = Provider.of<CategoryViewModel>(context, listen: false);
    if (category == null) {
      await viewModel.addCategory(name: name, type: initialType);
    } else {
      await viewModel.updateCategory(
        id: category.id,
        name: name,
        type: initialType,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        appBar: AppBar(
          title: const Text(
            'Manage Categories',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          bottom: TabBar(
            labelColor: theme.colorScheme.primary,
            unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
            tabs: const [
              Tab(
                text: 'Expenses',
                icon: Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              Tab(
                text: 'Income',
                icon: Icon(Icons.arrow_downward_rounded, size: 18),
              ),
            ],
          ),
        ),
        body: Consumer<CategoryViewModel>(
          builder: (context, viewModel, child) {
            if (viewModel.isLoading && viewModel.categories.isEmpty) {
              return const Center(child: LoadingIndicator());
            }

            final expenses =
                viewModel.categories.where((c) => c.type == 'expense').toList()
                  ..sort(CategoryModel.sortWithOtherLast);
            final income =
                viewModel.categories.where((c) => c.type == 'income').toList()
                  ..sort(CategoryModel.sortWithOtherLast);

            return TabBarView(
              children: [
                _buildCategoryList(expenses, viewModel, 'expense'),
                _buildCategoryList(income, viewModel, 'income'),
              ],
            );
          },
        ),
        floatingActionButton: Builder(
          builder: (ctx) => FloatingActionButton.extended(
            onPressed: () {
              AppHaptics.lightImpact(ctx);
              final tabIndex = DefaultTabController.of(ctx).index;
              _showCategoryDialog(
                initialType: tabIndex == 0 ? 'expense' : 'income',
              );
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Add Category',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryList(
    List<CategoryModel> categories,
    CategoryViewModel viewModel,
    String type,
  ) {
    final theme = Theme.of(context);
    final semantics = AppSemanticColors.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isIncome = type == 'income';

    if (categories.isEmpty) {
      return EmptyStateView(
        icon: isIncome
            ? Icons.account_balance_wallet_outlined
            : Icons.shopping_bag_outlined,
        title: 'No $type categories yet',
        subtitle: 'Load the default set or create your own custom category.',
        actionLabel: 'Add Default Categories',
        actionIcon: Icons.auto_awesome_rounded,
        onAction: () {
          AppHaptics.mediumImpact(context);
          viewModel.seedDefaultCategories();
        },
      );
    }

    return ReorderableListView.builder(
      itemCount: categories.length,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, AppSpacing.fabClearance),
      onReorderItem: (oldIndex, newIndex) {
        AppHaptics.selectionClick(context);
        viewModel.reorderCategories(type, oldIndex, newIndex);
      },
      itemBuilder: (context, index) {
        final category = categories[index];
        final isOther = category.name.toLowerCase() == 'other';
        final visual = CategoryIcons.forCategory(
          category.name,
          isIncome: isIncome,
        );

        return Card(
          key: ValueKey(category.id),
          margin: const EdgeInsets.symmetric(vertical: 4),
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          color: theme.colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: AppRadii.lgBorder,
            side: BorderSide(color: semantics.cardBorder),
          ),
          child: ListTile(
            shape: RoundedRectangleBorder(borderRadius: AppRadii.lgBorder),
            contentPadding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isOther)
                  Icon(
                    Icons.drag_indicator_rounded,
                    color: semantics.mutedText,
                    size: 20,
                  )
                else
                  const SizedBox(width: 20),
                const SizedBox(width: 8),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: visual.color.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: AppRadii.smBorder,
                  ),
                  alignment: Alignment.center,
                  child: Icon(visual.icon, color: visual.color, size: 19),
                ),
              ],
            ),
            title: Text(
              category.name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isOther ? semantics.mutedText : null,
              ),
            ),
            trailing: isOther
                ? Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(
                      'Default',
                      style: TextStyle(
                        fontSize: 12,
                        color: semantics.mutedText,
                      ),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Edit category',
                        onPressed: () {
                          AppHaptics.selectionClick(context);
                          _showCategoryDialog(
                            category: category,
                            initialType: type,
                          );
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: semantics.expense,
                          size: 20,
                        ),
                        tooltip: 'Delete category',
                        onPressed: () async {
                          final confirm = await showAppConfirmDialog(
                            context: context,
                            title: 'Delete "${category.name}"?',
                            message: 'Existing transactions in this category will remain untouched.',
                            icon: Icons.delete_rounded,
                            confirmLabel: 'Delete',
                            isDestructive: true,
                          );
                          if (confirm) {
                            viewModel.deleteCategory(category.id);
                          }
                        },
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
