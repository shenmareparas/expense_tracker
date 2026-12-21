import 'package:material_ui/material_ui.dart';

/// Deterministic icon and accent color metadata for a category.
@immutable
class CategoryVisual {
  final IconData icon;
  final Color color;

  const CategoryVisual(this.icon, this.color);
}

/// Maps category names to harmonious icons and colors across the app.
abstract final class CategoryIcons {
  static CategoryVisual forCategory(String category, {bool isIncome = false}) {
    final c = category.trim().toLowerCase();

    if (c.contains('food') ||
        c.contains('dining') ||
        c.contains('restaurant') ||
        c.contains('lunch') ||
        c.contains('dinner') ||
        c.contains('breakfast') ||
        c.contains('snack') ||
        c.contains('cafe') ||
        c.contains('coffee') ||
        c.contains('tea')) {
      return const CategoryVisual(Icons.restaurant_rounded, Color(0xFFF97316));
    }
    if (c.contains('grocer') ||
        c.contains('supermarket') ||
        c.contains('mart') ||
        c.contains('vegetable') ||
        c.contains('fruit') ||
        c.contains('milk')) {
      return const CategoryVisual(
        Icons.local_grocery_store_rounded,
        Color(0xFF10B981),
      );
    }
    if (c.contains('transport') ||
        c.contains('travel') ||
        c.contains('commute') ||
        c.contains('cab') ||
        c.contains('uber') ||
        c.contains('ola') ||
        c.contains('auto') ||
        c.contains('bus') ||
        c.contains('train') ||
        c.contains('metro') ||
        c.contains('fuel') ||
        c.contains('petrol') ||
        c.contains('diesel')) {
      return const CategoryVisual(
        Icons.directions_car_rounded,
        Color(0xFF3B82F6),
      );
    }
    if (c.contains('flight') || c.contains('trip') || c.contains('hotel')) {
      return const CategoryVisual(Icons.flight_rounded, Color(0xFF0EA5E9));
    }
    if (c.contains('shop') ||
        c.contains('cloth') ||
        c.contains('fashion') ||
        c.contains('amazon') ||
        c.contains('flipkart')) {
      return const CategoryVisual(
        Icons.shopping_bag_rounded,
        Color(0xFFEC4899),
      );
    }
    if (c.contains('bill') ||
        c.contains('utilit') ||
        c.contains('electric') ||
        c.contains('water') ||
        c.contains('gas') ||
        c.contains('internet') ||
        c.contains('wifi') ||
        c.contains('recharge') ||
        c.contains('phone') ||
        c.contains('mobile')) {
      return const CategoryVisual(Icons.receipt_rounded, Color(0xFFF59E0B));
    }
    if (c.contains('rent') || c.contains('house') || c.contains('home')) {
      return const CategoryVisual(Icons.home_rounded, Color(0xFF8B5CF6));
    }
    if (c.contains('entertain') ||
        c.contains('movie') ||
        c.contains('cinema') ||
        c.contains('game') ||
        c.contains('music') ||
        c.contains('party') ||
        c.contains('fun')) {
      return const CategoryVisual(Icons.movie_rounded, Color(0xFFA855F7));
    }
    if (c.contains('health') ||
        c.contains('med') ||
        c.contains('doctor') ||
        c.contains('hospital') ||
        c.contains('pharmacy') ||
        c.contains('gym') ||
        c.contains('fitness')) {
      return const CategoryVisual(
        Icons.medical_services_rounded,
        Color(0xFFEF4444),
      );
    }
    if (c.contains('edu') ||
        c.contains('study') ||
        c.contains('book') ||
        c.contains('course') ||
        c.contains('tuition') ||
        c.contains('college') ||
        c.contains('school')) {
      return const CategoryVisual(Icons.school_rounded, Color(0xFF6366F1));
    }
    if (c.contains('subscri') ||
        c.contains('netflix') ||
        c.contains('spotify')) {
      return const CategoryVisual(Icons.autorenew_rounded, Color(0xFF14B8A6));
    }
    if (c.contains('personal') ||
        c.contains('groom') ||
        c.contains('hair') ||
        c.contains('salon')) {
      return const CategoryVisual(Icons.spa_rounded, Color(0xFFD946EF));
    }
    if (c.contains('salary') || c.contains('stipend') || c.contains('wage')) {
      return const CategoryVisual(
        Icons.account_balance_rounded,
        Color(0xFF059669),
      );
    }
    if (c.contains('freelance') ||
        c.contains('business') ||
        c.contains('client') ||
        c.contains('work')) {
      return const CategoryVisual(Icons.work_rounded, Color(0xFF0284C7));
    }
    if (c.contains('invest') ||
        c.contains('dividend') ||
        c.contains('stock') ||
        c.contains('mutual') ||
        c.contains('interest')) {
      return const CategoryVisual(Icons.trending_up_rounded, Color(0xFF16A34A));
    }
    if (c.contains('gift') ||
        c.contains('bonus') ||
        c.contains('reward') ||
        c.contains('cashback') ||
        c.contains('refund')) {
      return const CategoryVisual(
        Icons.card_giftcard_rounded,
        Color(0xFFE11D48),
      );
    }
    if (c.contains('settle')) {
      return const CategoryVisual(Icons.handshake_rounded, Color(0xFF0D9488));
    }
    if (c.contains('other') || c.contains('misc') || c.contains('general')) {
      return CategoryVisual(
        Icons.more_horiz_rounded,
        isIncome ? const Color(0xFF10B981) : const Color(0xFF64748B),
      );
    }

    return CategoryVisual(
      isIncome ? Icons.arrow_downward_rounded : Icons.category_rounded,
      isIncome ? const Color(0xFF10B981) : const Color(0xFF6366F1),
    );
  }
}
