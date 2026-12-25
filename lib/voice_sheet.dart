import 'zero_display.dart';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'app_notice.dart';
import 'engine.dart';
import 'currency_display.dart';
import 'voice_engine.dart';

class VoiceSheet extends StatefulWidget {
  final Wallet wallet;
  final Future<bool> Function(List<Data>, bool) apply;
  final Future<Data?> Function(Data) edit;
  final void Function(String) navigate;
  const VoiceSheet(
      {super.key,
      required this.wallet,
      required this.apply,
      required this.edit,
      required this.navigate});
  @override
  State<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<VoiceSheet> {
  final speech = SpeechToText(), input = TextEditingController();
  static const platform = MethodChannel('mywallet/platform');
  late final engine = VoiceEngine(widget.wallet);
  bool listening = false,
      busy = false,
      initialized = false,
      onlineFallback = false;
  Timer? restart;
  Data result = {};
  String response = '', error = '';
  bool get en => widget.wallet.s['lang'] == 'en';
  Data get prefs => Map<String, dynamic>.from(widget.wallet.s['vc'] ?? {});
  String tr(String ar, String english) => en ? english : ar;
  List<Data> get items => (result['items'] as List? ?? []).cast<Data>();
  List<Data> get commands => (result['commands'] as List? ?? []).cast<Data>();
  @override
  void dispose() {
    restart?.cancel();
    speech.cancel();
    input.dispose();
    platform.invokeMethod<void>('stopSpeaking').catchError((_) {});
    super.dispose();
  }

  /// The recognizer reports codes such as error_no_match.
  String speechError(String code) => switch (code) {
        'error_no_match' ||
        'error_speech_timeout' =>
          tr('لم أسمع كلامًا واضحًا. حاول مرة أخرى.',
              'I did not hear that clearly. Try again.'),
        'error_permission' => tr('اسمح للتطبيق باستخدام الميكروفون من إعدادات الهاتف.',
            'Allow microphone access in the phone settings.'),
        'error_network' ||
        'error_network_timeout' ||
        'error_server' ||
        'error_server_disconnected' =>
          tr('تعذر الاتصال بخدمة التعرف على الكلام. تحقق من الإنترنت.',
              'Could not reach the speech service. Check the connection.'),
        'error_language_not_supported' ||
        'error_language_unavailable' =>
          tr('لغة التعرف المختارة غير متاحة على هذا الهاتف.',
              'The chosen recognition language is not available on this phone.'),
        'error_busy' || 'error_client' => tr('خدمة التعرف مشغولة. حاول بعد لحظة.',
            'The speech service is busy. Try again in a moment.'),
        _ => code
      };

  Future<void> start() async {
    if (busy) return;
    restart?.cancel();
    setState(() {
      error = '';
      response = '';
    });
    try {
      if (!initialized) {
        initialized = await speech.initialize(onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() => listening = false);
          }
        }, onError: (failure) {
          if (!mounted) return;
          setState(() {
            listening = false;
            error = speechError(failure.errorMsg);
          });
          if (prefs['mode'] == 'auto' &&
              !onlineFallback &&
              failure.errorMsg != 'error_permission') {
            onlineFallback = true;
            restart = Timer(const Duration(milliseconds: 400), start);
          }
        });
      }
      if (!initialized) {
        setState(() => error = tr(
            'التعرف على الصوت غير متاح. يمكنك كتابة الأمر أدناه أو تفعيل خدمة التعرف في إعدادات الهاتف.',
            'Speech recognition is unavailable. Type the command below or enable recognition in phone settings.'));
        return;
      }
      setState(() => listening = true);
      await speech.listen(
          listenOptions: SpeechListenOptions(
              localeId: '${prefs['lang'] ?? (en ? 'en-US' : 'ar-EG')}',
              listenFor: const Duration(seconds: 50),
              pauseFor: const Duration(seconds: 3),
              partialResults: true,
              cancelOnError: true,
              onDevice: prefs['mode'] == 'offline' ||
                  (prefs['mode'] != 'online' && !onlineFallback)),
          onResult: (r) {
            if (!mounted) return;
            setState(() => input.text = r.recognizedWords);
            if (r.finalResult && input.text.trim().isNotEmpty) analyze();
          });
    } catch (e) {
      if (mounted) {
        setState(() {
          listening = false;
          error = cleanError(e, english: en);
        });
      }
    }
  }

  Future<void> analyze() async {
    if (busy || input.text.trim().isEmpty) return;
    await speech.stop();
    if (!mounted) return;
    setState(() {
      listening = false;
      result = engine.parse(input.text);
      response = '';
      error = '';
    });
    if (items.isEmpty && commands.isEmpty) {
      final query = result['query'];
      final answer = query is Map
          ? engine.answer(Map<String, dynamic>.from(query))
          : <String, dynamic>{};
      if (answer['to'] != null) {
        Navigator.pop(context);
        widget.navigate('${answer['to']}');
        return;
      }
      setState(() => response =
          '${answer['text'] ?? tr('لم أفهم الطلب. اذكر المبلغ والحساب أو اسأل عن رصيدك.', 'I could not understand. Say an amount and account, or ask about your balance.')}');
      if (prefs['speak'] == 1) {
        await platform.invokeMethod<void>('speak', {
          'text': response,
          'lang': en ? 'en-US' : '${prefs['lang'] ?? 'ar-EG'}'
        }).catchError((_) {});
      }
    } else if (prefs['auto'] == 1 &&
        items.length == 1 &&
        n(items.first['conf']) >= .85 &&
        items.first['type'] != 'tr') {
      await save(false);
    }
  }

  Future<void> save(bool management) async {
    if (busy) return;
    if (management && !await confirmCommands()) return;
    setState(() => busy = true);
    final success =
        await widget.apply(management ? commands : items, management);
    if (!mounted) return;
    setState(() => busy = false);
    if (!success) return;
    if (prefs['cont'] == 1) {
      setState(() {
        result = {};
        input.clear();
        response = tr('تم الحفظ', 'Saved');
      });
      restart = Timer(const Duration(milliseconds: 800), start);
    } else {
      Navigator.pop(context);
    }
  }

  Future<bool> confirmCommands() async =>
      await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  title: DisplayText(tr('تأكيد التعديلات', 'Confirm changes')),
                  content: DisplayText(tr(
                      'سيتم تطبيق الأوامر المعروضة على الحركات المحددة. هل تريد المتابعة؟',
                      'Apply the displayed commands to the selected transactions?')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: DisplayText(tr('إلغاء', 'Cancel'))),
                    FilledButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: DisplayText(tr('تأكيد', 'Confirm')))
                  ])) ??
      false;
  String label(Data x) {
    final account = widget.wallet.account(x['acc']);
    final dest = widget.wallet.account(x['to']);
    return '${VoiceEngine.formatNumber(n(x['amt']))} ${currencySymbol('${x['cur'] ?? account?['cur'] ?? ''}', english: widget.wallet.s['lang'] == 'en')} · ${account?['name'] ?? '—'}${x['type'] == 'tr' ? ' ← ${dest?['name'] ?? '—'}' : ' · ${x['cat'] ?? ''}'}';
  }

  @override
  Widget build(BuildContext context) => SafeArea(
      child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 12),
          child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .78,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DisplayText(tr('الإدخال الصوتي', 'Voice input'),
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    DisplayText(tr(
                        'سجّل حركاتك أو اسأل عن رصيدك ومصروفاتك. يمكنك كتابة الأمر أيضًا.',
                        'Record transactions or ask about balances and spending. You can also type a command.')),
                    const SizedBox(height: 12),
                    TextField(
                        controller: input,
                        minLines: 2,
                        maxLines: 3,
                        onSubmitted: (_) => analyze(),
                        decoration: InputDecoration(
                            hintText: tr(
                                'مثال: صرفت خمسين ريال قهوة من الراجحي',
                                'Example: spent fifty dollars on coffee from my bank'))),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () async {
                                      if (listening) {
                                        await speech.stop();
                                        if (mounted) {
                                          setState(() => listening = false);
                                        }
                                      } else {
                                        onlineFallback = false;
                                        await start();
                                      }
                                    },
                              icon: Icon(listening ? Icons.stop : Icons.mic),
                              label: DisplayText(tr(listening ? 'إيقاف' : 'تحدث',
                                  listening ? 'Stop' : 'Speak')))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: OutlinedButton(
                              onPressed: busy ? null : analyze,
                              child: DisplayText(tr('تحليل', 'Analyze'))))
                    ]),
                    if (error.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.all(8),
                          child: DisplayText(error,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    Expanded(
                        child: ListView(children: [
                      if (response.isNotEmpty)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: SelectableText(response))),
                      for (final item in items)
                        Card(
                            child: CheckboxListTile(
                                value: item['on'] != false,
                                onChanged: busy
                                    ? null
                                    : (v) => setState(() => item['on'] = v),
                                title: DisplayText(label(item)),
                                subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      DisplayText(
                                          '${item['date']} · ${isolateText('${item['note'] ?? ''}')}'),
                                      if (item['dbt'] is Map)
                                        DisplayText(
                                            '${item['dbt']['who'] ?? ''} · ${item['dbt']['kind']}'),
                                      for (final warning
                                          in List.from(item['warn'] ?? []))
                                        DisplayText('$warning',
                                            style: const TextStyle(
                                                color: Colors.orange)),
                                      TextButton(
                                          onPressed: busy
                                              ? null
                                              : () async {
                                                  final updated =
                                                      await widget.edit(item);
                                                  if (updated != null &&
                                                      mounted) {
                                                    setState(() {
                                                      item.addAll(updated);
                                                    });
                                                  }
                                                },
                                          child: DisplayText(tr('تعديل', 'Edit')))
                                    ]))),
                      for (final command in commands)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      DisplayText(command['kind'] == 'del'
                                          ? tr('حذف الحركات',
                                              'Delete transactions')
                                          : tr('تعديل الحركات',
                                              'Edit transactions')),
                                      if (command['ok'] != true)
                                        DisplayText(
                                            '${command['err'] ?? tr('لا توجد حركات مطابقة', 'No matching transactions')}'),
                                      for (final entry in rows(command['list']))
                                        DisplayText(label(Map<String, dynamic>.from(
                                            entry['x']))),
                                      if (command['ch'] is Map)
                                        DisplayText('${command['ch']}')
                                    ]))),
                    ])),
                    if (items.isNotEmpty)
                      FilledButton(
                          onPressed:
                              busy || items.every((x) => x['on'] == false)
                                  ? null
                                  : () => save(false),
                          child: DisplayText(tr('حفظ المحدد', 'Save selected'))),
                    if (commands.any((x) => x['ok'] == true))
                      FilledButton(
                          onPressed: busy ? null : () => save(true),
                          child: DisplayText(tr('مراجعة وتطبيق الأوامر',
                              'Review and apply commands'))),
                  ]))));
}
