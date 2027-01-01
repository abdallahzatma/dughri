import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../core.dart';
import '../store.dart';
import 'send.dart';

class LogScreen extends StatefulWidget {
  const LogScreen({super.key, required this.store});
  final Store store;
  @override
  State<LogScreen> createState() => _LogScreenState();
}

class _LogScreenState extends State<LogScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  int? _day;

  void _go(int by) => setState(() {
    _month = DateTime(_month.year, _month.month + by);
    _day = null;
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final stats = MonthStats(widget.store.txs, _month);
    final now = DateTime.now();
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    var max = 1.0;
    for (final v in stats.perDay) {
      if (v > max) max = v;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        Row(
          children: [
            TextButton(onPressed: () => _go(-1), child: const Text('السابق')),
            Expanded(
              child: Text(
                '${monthNames[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            TextButton(
              onPressed: _month.isBefore(DateTime(now.year, now.month)) ? () => _go(1) : null,
              child: const Text('التالي'),
            ),
          ],
        ),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('مجموع المحوّل', style: TextStyle(color: t.muted, fontSize: 13)),
              Text(money(stats.total), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800)),
              Text('عدد العمليات الناجحة: ${stats.count}', style: TextStyle(color: t.muted, fontSize: 13)),
              const SizedBox(height: 12),
              SizedBox(
                height: 110,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var d = 0; d < days; d++)
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: 'يوم ${d + 1}: ${money(stats.perDay[d])}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _day = d),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                height: stats.perDay[d] == 0 ? 1 : 4 + 106 * stats.perDay[d] / max,
                                decoration: BoxDecoration(
                                  color: _day == d ? Brand.saffron : (stats.perDay[d] == 0 ? t.line : t.accent),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: Text(
                    _day == null ? 'اكبس على عمود لتشوف يومه' : 'يوم ${_day! + 1}: ${money(stats.perDay[_day!])}',
                    style: TextStyle(color: t.muted, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Heading('حسب المحفظة'),
        Panel(
          child: Column(
            children: [
              for (final w in walletIds)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      SizedBox(width: 92, child: Text(walletNames[w]!, style: const TextStyle(fontSize: 13))),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: stats.total == 0 ? 0 : (stats.perWallet[w] ?? 0) / stats.total,
                          minHeight: 10,
                          borderRadius: BorderRadius.circular(4),
                          backgroundColor: t.surface2,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        money(stats.perWallet[w] ?? 0),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const Heading('العمليات'),
        if (stats.txs.isEmpty)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text('ما في عمليات هالشهر. أول تحويل بيظهر هون.', textAlign: TextAlign.center),
          )
        else
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final x in stats.txs)
                  ListTile(
                    leading: Avatar(x.name),
                    title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${x.date.day} ${monthNames[x.date.month - 1]}، ${walletNames[x.wallet]}${x.merchant ? '، دفع لتاجر' : ''}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(money(x.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text(
                          switch (x.status) {
                            TxStatus.done => 'تمّت',
                            TxStatus.failed => 'ما تمّت',
                            TxStatus.pending => 'بانتظار تأكيدك',
                          },
                          style: TextStyle(
                            fontSize: 12,
                            color: switch (x.status) {
                              TxStatus.done => t.ok,
                              TxStatus.failed => t.bad,
                              TxStatus.pending => t.warn,
                            },
                          ),
                        ),
                      ],
                    ),
                    onTap: x.status == TxStatus.pending
                        ? () async {
                            await askResult(context, widget.store, x);
                            if (mounted) setState(() {});
                          }
                        : null,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
