import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/supabase_config.dart';
import '../../utils/currency_formatter.dart';
import '../../utils/privacy_mode.dart';

class HistoryButton extends StatelessWidget {
  final String kind;
  final String id;
  const HistoryButton({super.key, required this.kind, required this.id});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Edit history',
    icon: const Icon(Icons.history_rounded),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ActivityPage(kind: kind, itemId: id),
      ),
    ),
  );
}

class ActivityPage extends StatefulWidget {
  final String? kind;
  final String? itemId;
  const ActivityPage({super.key, this.kind, this.itemId});
  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  static const filters = {
    '': 'All',
    'account': 'Account',
    'transaction': 'Transactions',
    'split': 'Splits',
  };
  final events = <Map<String, dynamic>>[];
  late String filter = widget.kind ?? '';
  bool loading = false, failed = false, more = true;
  int request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    final ticket = ++request;
    setState(() {
      if (refresh) events.clear();
      loading = true;
      failed = false;
    });
    try {
      var query = SupabaseConfig.client.from('activity_events').select();
      if (filter.isNotEmpty) query = query.eq('kind', filter);
      if (widget.itemId != null) query = query.eq('item_id', widget.itemId!);
      if (events.isNotEmpty) query = query.lt('id', events.last['id']);
      final rows = await query.order('id', ascending: false).limit(40);
      if (!mounted || ticket != request) return;
      setState(() {
        events.addAll(rows);
        more = rows.length == 40;
        loading = false;
      });
    } catch (_) {
      if (mounted && ticket == request) {
        setState(() {
          failed = true;
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.itemId != null;
    return Scaffold(
      appBar: AppBar(title: Text(history ? 'Edit history' : 'Activity log')),
      body: Column(
        children: [
          if (!history)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final f in filters.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f.value),
                        selected: filter == f.key,
                        onSelected: (_) {
                          filter = f.key;
                          _load(refresh: true);
                        },
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _load(refresh: true),
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: events.length + 1,
                separatorBuilder: (_, _) => const Divider(height: 16),
                itemBuilder: (context, i) {
                  if (i < events.length) {
                    return ActivityEntry(
                      event: events[i],
                      currentUser: SupabaseConfig.client.auth.currentUser?.id,
                    );
                  }
                  if (loading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (failed || more) {
                    return TextButton(
                      onPressed: () => _load(),
                      child: Text(
                        failed
                            ? 'Couldn’t load activity. Retry'
                            : 'Load older activity',
                      ),
                    );
                  }
                  return Center(
                    child: Text(
                      events.isEmpty
                          ? 'No recorded activity yet'
                          : 'Beginning of recorded activity',
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ActivityEntry extends StatelessWidget {
  final Map<String, dynamic> event;
  final String? currentUser;
  const ActivityEntry({
    super.key,
    required this.event,
    required this.currentUser,
  });
  static const fields = {
    'description': 'Description',
    'amount': 'Amount',
    'total_amount': 'Bill total',
    'category': 'Category',
    'status': 'Status',
    'creator_paid': 'Paid by',
    'transaction_date': 'Date',
    'expense_date': 'Date',
    'payment_method': 'Payment method',
    'type': 'Type',
  };

  String _value(String key, dynamic value) {
    if (value == null || value == '') return '—';
    if (key == 'amount' || key == 'total_amount') {
      return CurrencyFormatter.format((value as num).toDouble());
    }
    if (key.endsWith('_date')) {
      return DateFormat.yMMMd().add_jm().format(
        DateTime.parse(value).toLocal(),
      );
    }
    if (key == 'creator_paid') {
      return value == true ? 'Creator' : 'Other participant';
    }
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    PrivacyMode.watch(context);
    final before = event['before_data'] as Map?;
    final after = event['after_data'] as Map?;
    final actor = event['actor'] == null
        ? 'System'
        : event['actor'] == currentUser
        ? 'You'
        : event['actor_name'] ?? 'Partner';
    final kind = event['kind'];
    final title = kind == 'account'
        ? ''
        : (after ?? before)?['description'] ?? '';
    final time = DateFormat.yMMMd().add_jms().format(
      DateTime.parse(event['happened_at']).toLocal(),
    );
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          child: Icon(
            kind == 'account'
                ? Icons.shield_outlined
                : kind == 'split'
                ? Icons.call_split_rounded
                : Icons.receipt_long_outlined,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$actor ${event['action']}${kind == 'account' ? '' : ' a $kind'}',
                style: theme.textTheme.titleSmall,
              ),
              Text(time, style: theme.textTheme.bodySmall),
              if (title.toString().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(title, style: theme.textTheme.titleMedium),
                ),
              for (final field in fields.entries)
                if (before?[field.key] != after?[field.key] &&
                    (field.key != 'description' ||
                        (before != null && after != null)))
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${field.key == 'amount' && kind == 'split' ? 'Share' : field.value}  ${before == null ? '' : _value(field.key, before[field.key])}${before != null && after != null ? ' → ' : ''}${after == null ? '' : _value(field.key, after[field.key])}',
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
