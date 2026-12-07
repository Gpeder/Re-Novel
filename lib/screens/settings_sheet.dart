import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';

Future<void> showReaderSettings(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.25),
    builder: (_) => const _SettingsSheet(),
  );
}

class _SettingsSheet extends StatelessWidget {
  const _SettingsSheet();

  @override
  Widget build(BuildContext context) {
    final app = AppState.I;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final p = app.palette;
        return Container(
          decoration: BoxDecoration(
            color: p.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(top: BorderSide(color: p.border)),
          ),
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.paddingOf(context).bottom),
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: p.border, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 18),
              Text('Ajustes de leitura', style: serif(size: 22, weight: FontWeight.w600, color: p.text)),
              const SizedBox(height: 22),
              _label('Tamanho da fonte', p),
              Row(
                children: [
                  Text('A', style: serif(size: 14, color: p.text)),
                  Expanded(
                    child: _slider(p, const _FontSlider()),
                  ),
                  Text('A', style: serif(size: 22, color: p.text)),
                ],
              ),
              const SizedBox(height: 18),
              _label('Espaçamento entre linhas', p),
              _Segmented(
                p: p,
                options: const ['Junto', 'Normal', 'Solto'],
                selected: _nearest(const [1.4, 1.6, 1.85], app.lineHeight),
                onChanged: (i) => app.setLineHeight(const [1.4, 1.6, 1.85][i]),
              ),
              const SizedBox(height: 18),
              _label('Margem', p),
              _Segmented(
                p: p,
                options: const ['Estreita', 'Média', 'Larga'],
                selected: app.margin,
                onChanged: app.setMargin,
              ),
              const SizedBox(height: 18),
              _label('Alinhamento', p),
              _Segmented(
                p: p,
                options: const ['Justificado', 'À esquerda'],
                selected: app.justify ? 0 : 1,
                onChanged: (i) => app.setJustify(i == 0),
              ),
              const SizedBox(height: 22),
              _label('Tema', p),
              Row(
                children: [
                  for (final t in ReaderTheme.values) ...[
                    if (t != ReaderTheme.claro) const SizedBox(width: 8),
                    Expanded(
                      child: _ThemeChip(
                        theme: t,
                        selected: !app.autoTheme && app.theme == t,
                        onTap: () {
                          app.setAutoTheme(false);
                          app.setTheme(t);
                        },
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(child: _AutoChip(selected: app.autoTheme, onTap: () => app.setAutoTheme(true))),
                ],
              ),
              if (app.autoTheme) ...[
                const SizedBox(height: 8),
                Text('Segue o celular: escuro à noite, claro de dia.',
                    style: sans(size: 13, color: p.muted, height: 1.45)),
              ],
              const SizedBox(height: 18),
              _label('Fonte', p),
              Row(
                children: [
                  Expanded(
                    child: _Choice(
                      p: p,
                      selected: app.serifFont,
                      onTap: () => app.setSerif(true),
                      child: Text('Serifada', style: serif(size: 16, color: p.text)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Choice(
                      p: p,
                      selected: !app.serifFont,
                      onTap: () => app.setSerif(false),
                      child: Text('Sem serifa', style: sans(size: 15, color: p.text)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text('Abrir direto no último livro', style: sans(size: 15, color: p.text)),
                  ),
                  Switch(
                    value: app.autoResume,
                    activeTrackColor: p.accent,
                    onChanged: app.setAutoResume,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _label('Backup', p),
              Text('Guarda o progresso, as coleções e os ajustes num arquivo. '
                  'No celular novo, importe os livros e depois restaure.',
                  style: sans(size: 13, color: p.muted, height: 1.45)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.text,
                        side: BorderSide(color: p.border),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _backup(context, restore: false),
                      child: Text('Salvar backup', style: sans(size: 14, color: p.text)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.text,
                        side: BorderSide(color: p.border),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _backup(context, restore: true),
                      child: Text('Restaurar', style: sans(size: 14, color: p.text)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(color: p.border, height: 1),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text('Progresso salvo neste aparelho', style: sans(size: 13, color: p.muted))),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.text,
                      foregroundColor: p.bg,
                      minimumSize: const Size(88, 44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text('Pronto', style: sans(size: 14, weight: FontWeight.w600, color: p.bg)),
                  ),
                ],
              ),
            ],
          ),
          ),
        );
      },
    );
  }

  static Future<void> _backup(BuildContext context, {required bool restore}) async {
    final messenger = ScaffoldMessenger.of(context);
    String msg;
    try {
      msg = restore ? await AppState.I.restoreBackup() : await AppState.I.saveBackup();
    } catch (_) {
      msg = restore ? 'Não deu pra ler esse arquivo de backup.' : 'Não deu pra salvar o backup.';
    }
    if (msg.isEmpty) return; // cancelou
    messenger.showSnackBar(SnackBar(content: Text(msg)));
  }

  static int _nearest(List<double> opts, double v) {
    var best = 0;
    for (var i = 1; i < opts.length; i++) {
      if ((opts[i] - v).abs() < (opts[best] - v).abs()) best = i;
    }
    return best;
  }

  Widget _slider(Palette p, Widget slider) => SliderTheme(
        data: SliderThemeData(
          activeTrackColor: p.accent,
          inactiveTrackColor: p.track,
          thumbColor: p.accent,
          overlayColor: p.accent.withValues(alpha: 0.12),
          trackHeight: 4,
        ),
        child: slider,
      );

  Widget _label(String t, Palette p) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t.toUpperCase(),
            style: sans(size: 11, weight: FontWeight.w600, color: p.muted, letterSpacing: 0.7)),
      );
}

class _Segmented extends StatelessWidget {
  final Palette p;
  final List<String> options;
  final int selected;
  final ValueChanged<int> onChanged;
  const _Segmented({required this.p, required this.options, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: p.track, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == selected ? p.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: i == selected ? p.border : Colors.transparent),
                  ),
                  child: Text(
                    options[i],
                    style: sans(
                      size: 14,
                      weight: i == selected ? FontWeight.w600 : FontWeight.w400,
                      color: i == selected ? p.text : p.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  final ReaderTheme theme;
  final bool selected;
  final VoidCallback onTap;
  const _ThemeChip({required this.theme, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Palette.of(theme);
    final current = AppState.I.palette;
    final name = switch (theme) {
      ReaderTheme.claro => 'Claro',
      ReaderTheme.sepia => 'Sépia',
      ReaderTheme.escuro => 'Escuro',
    };
    return Material(
      color: t.bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? current.accent : t.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Center(
            child: Text(name,
                style: sans(size: 14, weight: selected ? FontWeight.w600 : FontWeight.w400, color: t.text)),
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  final Palette p;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  const _Choice({required this.p, required this.selected, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? p.accent : p.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(height: 48, child: Center(child: child)),
      ),
    );
  }
}

class _AutoChip extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  const _AutoChip({required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppState.I.palette;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? p.accent : p.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Center(
            child: Text('Auto',
                style: sans(size: 14, weight: selected ? FontWeight.w600 : FontWeight.w400, color: p.text)),
          ),
        ),
      ),
    );
  }
}

/// Fonte: mexe à vontade e só aplica quando você solta o dedo.
/// Assim o livro não é remontado a cada pixel do arrasto.
class _FontSlider extends StatefulWidget {
  const _FontSlider();

  @override
  State<_FontSlider> createState() => _FontSliderState();
}

class _FontSliderState extends State<_FontSlider> {
  late double v = AppState.I.fontSize.clamp(14, 25).toDouble();

  @override
  Widget build(BuildContext context) => Slider(
        min: 14,
        max: 25,
        divisions: 11,
        value: v,
        label: v.round().toString(),
        onChanged: (x) => setState(() => v = x),
        onChangeEnd: AppState.I.setFontSize,
      );
}
