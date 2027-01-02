import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_theme.dart';

/// Composants partagés de la V2. Toute page doit s'appuyer dessus
/// plutôt que de redessiner ses cartes, pastilles ou en-têtes.

/// Bouton retour encadré, à la place de la flèche système.
class AppBackButton extends StatelessWidget {
  final Color color;
  const AppBackButton({super.key, this.color = Colors.white});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => Navigator.maybePop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withValues(alpha: 0.18)),
              ),
              child: Icon(Icons.west_rounded, size: 18, color: color),
            ),
          ),
        ),
      );
}

/// Barre de titre des pages secondaires : titre + sous-titre optionnel.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final bool showBack;
  final PreferredSizeWidget? bottom;

  const AppTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    this.showBack = true,
    this.bottom,
  });

  @override
  Widget build(BuildContext context) => AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: showBack ? 56 : 0,
        leading: showBack ? const AppBackButton() : null,
        titleSpacing: showBack ? 8 : 20,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          if (subtitle != null)
            Text(subtitle!,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha: 0.7))),
        ]),
        actions: [...?actions, const SizedBox(width: 8)],
        bottom: bottom,
      );

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + 4 + (bottom?.preferredSize.height ?? 0));
}

/// Petit bouton d'action carré pour les barres de titre.
class AppBarAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  const AppBarAction({super.key, required this.icon, required this.tooltip, this.onPressed});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onPressed,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: Colors.white),
            ),
          ),
        ),
      );
}

/// Les dernières lignes d'un historique, puis un bouton vers la page complète.
class ApercuHistorique extends StatelessWidget {
  final List<Widget> lignes;
  final VoidCallback onVoirTout;
  final int nombre;
  const ApercuHistorique({super.key, required this.lignes, required this.onVoirTout, this.nombre = 5});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in lignes.take(nombre)) Padding(padding: const EdgeInsets.only(bottom: 10), child: l),
        if (lignes.isNotEmpty)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: onVoirTout,
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text('Voir tout l\'historique (${lignes.length})'),
          ),
      ]);
}

/// Libellé de section en petites capitales espacées.
class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(children: [
          Expanded(
            child: Text(text.toUpperCase(),
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                    color: AppColors.textMuted)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Carte blanche à bordure fine, sans ombre portée.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) => Material(
        color: color ?? AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: borderColor ?? AppColors.border.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
}

/// Carte bleu nuit mise en avant (chiffre clé d'une page).
class HeroCard extends StatelessWidget {
  final String label;
  final String value;
  final String? caption;
  final Widget? footer;
  final IconData? icon;

  const HeroCard({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.footer,
    this.icon,
  });

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: const LinearGradient(
            colors: [AppColors.navyDark, AppColors.navy, AppColors.navyLight],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: AppColors.gold, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label.toUpperCase(),
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2)),
            ),
            if (icon != null) Icon(icon, color: AppColors.gold, size: 20),
          ]),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5)),
          ),
          if (caption != null) ...[
            const SizedBox(height: 4),
            Text(caption!,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 13)),
          ],
          if (footer != null) ...[const SizedBox(height: 16), footer!],
        ]),
      );
}

/// Indicateur chiffré compact : icône teintée, valeur, libellé.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.color = AppColors.navy,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBadge(icon: icon, color: color, size: 34),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.text)),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ]),
      );
}

/// Grille de StatTile à colonnes égales.
class StatGrid extends StatelessWidget {
  final List<Widget> children;
  final int columns;
  const StatGrid({super.key, required this.children, this.columns = 2});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      final cells = <Widget>[];
      for (var j = 0; j < columns; j++) {
        if (j > 0) cells.add(const SizedBox(width: 10));
        cells.add(Expanded(
            child: i + j < children.length ? children[i + j] : const SizedBox()));
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
      rows.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells)));
    }
    return Column(children: rows);
  }
}

/// Icône sur fond teinté arrondi (pas de dégradé).
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IconBadge({super.key, required this.icon, this.color = AppColors.navy, this.size = 42});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

/// Avatar à initiales, couleur stable par nom.
class InitialsAvatar extends StatelessWidget {
  final String name;
  final double size;
  final bool muted;
  const InitialsAvatar({super.key, required this.name, this.size = 42, this.muted = false});

  static const _tints = [
    AppColors.navy,
    Color(0xFF1E4A85),
    Color(0xFF1F7A4D),
    Color(0xFF7A5A1F),
    Color(0xFF5B3E8A),
    Color(0xFF0E6E79),
  ];

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final tint = muted
        ? AppColors.textMuted
        : _tints[name.codeUnits.fold<int>(0, (a, b) => a + b) % _tints.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Text(_initials,
          style: TextStyle(
              color: tint, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

/// Pastille de statut (Payé, En retard, Désactivé...).
class StatusPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  const StatusPill({super.key, required this.label, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
          Text(label,
              style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Indicateur discret « ouvrir » pour les lignes cliquables.
class OpenIndicator extends StatelessWidget {
  const OpenIndicator({super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border),
        ),
        child: const Icon(Icons.east_rounded, size: 14, color: AppColors.textMuted),
      );
}

/// Ligne de menu : icône teintée, titre, sous-titre, indicateur.
class ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final VoidCallback? onTap;
  final Widget? trailing;

  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = AppColors.navy,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            IconBadge(icon: icon, color: color, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.text)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ],
              ]),
            ),
            trailing ?? (onTap != null ? const OpenIndicator() : const SizedBox()),
          ]),
        ),
      );
}

/// Groupe de lignes dans une seule carte, séparées par des filets.
class TileGroup extends StatelessWidget {
  final List<Widget> children;
  const TileGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const Divider(indent: 70));
      items.add(children[i]);
    }
    return AppCard(padding: EdgeInsets.zero, child: Column(children: items));
  }
}

/// État vide ou d'erreur centré, avec action optionnelle.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconBadge(icon: icon, color: AppColors.textMuted, size: 64),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.4)),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ]),
        ),
      );
}

/// Ferme le clavier à chaque changement d'écran : sinon, au retour, Flutter rend le curseur
/// au champ qui l'avait et le clavier remonte de lui-même.
class FermeClavierObserver extends NavigatorObserver {
  void _fermer() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _fermer();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _fermer());
}

/// Champ de recherche arrondi, avec un bouton pour l'effacer.
class AppSearchField extends StatefulWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  const AppSearchField({super.key, required this.hint, required this.onChanged, this.controller});

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late final TextEditingController _ctrl = widget.controller ?? TextEditingController();

  @override
  void dispose() {
    if (widget.controller == null) _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
        valueListenable: _ctrl,
        builder: (context, valeur, _) => TextField(
          controller: _ctrl,
          onChanged: widget.onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted),
            suffixIcon: valeur.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Effacer la recherche',
                    icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                    onPressed: () {
                      _ctrl.clear();
                      FocusScope.of(context).unfocus();
                      widget.onChanged('');
                    },
                  ),
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      );
}

/// Feuille modale de formulaire : poignée, titre, contenu, bouton principal.
Future<T?> showFormSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required Widget Function(BuildContext sheetContext) builder,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                      color: AppColors.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 20),
              Text(title,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text)),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle,
                    style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.4)),
              ],
              const SizedBox(height: 20),
              builder(ctx),
            ],
          ),
        ),
      ),
    );

/// Notification en haut d'écran, au-dessus des feuilles, dialogues et du clavier.
/// Une seule à la fois ; [actionLabel] ajoute un bouton (ex. « Annuler »).
void showAppSnack(BuildContext context, String message,
    {bool error = false, String? actionLabel, VoidCallback? onAction}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  if (_toastActif?.mounted ?? false) _toastActif!.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      error: error,
      actionLabel: actionLabel,
      onAction: onAction,
      onDone: () {
        if (_toastActif == entry) _toastActif = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _toastActif = entry;
  overlay.insert(entry);
}

OverlayEntry? _toastActif;

class _Toast extends StatefulWidget {
  final String message;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDone;
  const _Toast(
      {required this.message, required this.error, this.actionLabel, this.onAction, required this.onDone});

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with TickerProviderStateMixin {
  late final AnimationController _entree =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 260))..forward();
  // Sert à la fois de minuteur et de barre de progression ; la fermeture suit sa fin.
  late final AnimationController _vie = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.error || widget.actionLabel != null ? 4500 : 3000));
  bool _ferme = false;

  @override
  void initState() {
    super.initState();
    _vie.forward().whenComplete(_fermer);
  }

  Future<void> _fermer() async {
    if (_ferme || !mounted) return;
    _ferme = true;
    await _entree.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _entree.dispose();
    _vie.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final couleur = widget.error ? AppColors.danger : AppColors.success;
    return Positioned(
      top: MediaQuery.of(context).padding.top + 10,
      left: 14,
      right: 14,
      child: FadeTransition(
        opacity: _entree,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, -0.5), end: Offset.zero)
              .animate(CurvedAnimation(parent: _entree, curve: Curves.easeOutCubic)),
          child: Dismissible(
            key: const ValueKey('toast'),
            direction: DismissDirection.up,
            onDismissed: (_) {
              _ferme = true;
              widget.onDone();
            },
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
                boxShadow: [
                  BoxShadow(color: AppColors.navyDark.withValues(alpha: 0.14), blurRadius: 28, offset: const Offset(0, 12)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: _fermer,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 8, 12),
                      child: Row(children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(color: couleur.withValues(alpha: 0.12), shape: BoxShape.circle),
                          child: Icon(widget.error ? Icons.priority_high_rounded : Icons.check_rounded,
                              color: couleur, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                            Text(widget.error ? 'Opération impossible' : 'C\'est fait',
                                style: const TextStyle(color: AppColors.text, fontSize: 14.5, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(widget.message,
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.35)),
                          ]),
                        ),
                        if (widget.actionLabel != null)
                          TextButton(
                            style: TextButton.styleFrom(
                                foregroundColor: AppColors.navy,
                                textStyle: const TextStyle(fontWeight: FontWeight.w700)),
                            onPressed: () {
                              widget.onAction?.call();
                              _fermer();
                            },
                            child: Text(widget.actionLabel!),
                          )
                        else
                          IconButton(
                            onPressed: _fermer,
                            tooltip: 'Fermer',
                            icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                          ),
                      ]),
                    ),
                    AnimatedBuilder(
                      animation: _vie,
                      builder: (_, _) => LinearProgressIndicator(
                        value: 1 - _vie.value,
                        minHeight: 3,
                        backgroundColor: Colors.transparent,
                        valueColor: AlwaysStoppedAnimation(couleur.withValues(alpha: 0.55)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copie un texte et confirme par un message.
Future<void> copyWithSnack(BuildContext context, String text, String confirmation) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showAppSnack(context, confirmation);
}

/// Entrée de la barre de navigation flottante.
class NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const NavItem(this.icon, this.selectedIcon, this.label);
}

/// Barre de navigation flottante sombre, onglet actif en or.
class FloatingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<NavItem> items;

  const FloatingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: Container(
            height: 68,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: AppColors.navyDark,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Row(children: [
              for (var i = 0; i < items.length; i++)
                Expanded(child: _NavButton(item: items[i], selected: i == currentIndex, onTap: () => onTap(i))),
            ]),
          ),
        ),
      );
}

class _NavButton extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  const _NavButton({required this.item, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.gold : Colors.white.withValues(alpha: 0.55);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? AppColors.gold.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(selected ? item.selectedIcon : item.icon, color: color, size: 22),
        ),
        const SizedBox(height: 4),
        Text(item.label,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
      ]),
    );
  }
}

/// Demande un motif (3 caractères minimum). Renvoie null si l'utilisateur renonce.
Future<String?> showMotifDialog(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Valider',
  bool danger = false,
}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MotifSheet(
          title: title, message: message, confirmLabel: confirmLabel, danger: danger),
    );

const _motifsPrets = ['Erreur de membre', 'Mauvais montant', 'Doublon'];
const _autre = 'Autre…';

// Le contrôleur vit avec le panneau : le libérer avant la fin de l'animation de fermeture plante.
class _MotifSheet extends StatefulWidget {
  final String title;
  final String? message;
  final String confirmLabel;
  final bool danger;
  const _MotifSheet(
      {required this.title, this.message, required this.confirmLabel, required this.danger});

  @override
  State<_MotifSheet> createState() => _MotifSheetState();
}

class _MotifSheetState extends State<_MotifSheet> {
  final _ctrl = TextEditingController();
  String? _choix;
  String? _erreur;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _valider() {
    final motif = _choix == _autre ? _ctrl.text.trim() : _choix;
    if (motif == null || motif.length < 3) {
      setState(() => _erreur = _choix == null
          ? 'Choisissez un motif.'
          : 'Indiquez un motif d\'au moins 3 caractères.');
      return;
    }
    Navigator.pop(context, motif);
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.danger ? AppColors.danger : AppColors.navy;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 20),
          Row(children: [
            IconBadge(icon: Icons.edit_note_rounded, color: accent, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text(widget.title,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.text)),
            ),
          ]),
          if (widget.message != null) ...[
            const SizedBox(height: 10),
            Text(widget.message!,
                style: const TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.4)),
          ],
          const SizedBox(height: 18),
          const Text('Motif',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in [..._motifsPrets, _autre])
              ChoiceChip(
                label: Text(m),
                selected: _choix == m,
                showCheckmark: false,
                labelStyle: TextStyle(
                    color: _choix == m ? Colors.white : AppColors.text, fontWeight: FontWeight.w600),
                selectedColor: accent,
                backgroundColor: Colors.white,
                side: BorderSide(color: _choix == m ? accent : AppColors.border),
                shape: const StadiumBorder(),
                onSelected: (_) => setState(() {
                  _choix = m;
                  _erreur = null;
                }),
              ),
          ]),
          if (_choix == _autre) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _valider(),
              onChanged: (_) {
                if (_erreur != null) setState(() => _erreur = null);
              },
              decoration: const InputDecoration(hintText: 'Précisez le motif'),
            ),
          ],
          if (_erreur != null) ...[
            const SizedBox(height: 10),
            Text(_erreur!, style: const TextStyle(color: AppColors.danger, fontSize: 12.5)),
          ],
          const SizedBox(height: 22),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: () => Navigator.pop(context),
                child: const Text('Retour'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: accent, minimumSize: const Size(0, 50)),
                onPressed: _valider,
                child: Text(widget.confirmLabel),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Sélecteur d'année : précédente / suivante, borné. Utilisé par les écrans
/// qui se règlent par année de tontine (distributions, etc.).
class YearSelector extends StatelessWidget {
  final int annee;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  const YearSelector({super.key, required this.annee, required this.min, required this.max, required this.onChanged});

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(children: [
          _YearStep(
            icon: Icons.west_rounded,
            tooltip: 'Année précédente',
            onTap: annee > min ? () => onChanged(annee - 1) : null,
          ),
          Expanded(
            child: Column(children: [
              Text('$annee',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppColors.text)),
              Text(annee == max ? 'Année en cours' : 'Année close',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ]),
          ),
          _YearStep(
            icon: Icons.east_rounded,
            tooltip: 'Année suivante',
            onTap: annee < max ? () => onChanged(annee + 1) : null,
          ),
        ]),
      );
}

class _YearStep extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const _YearStep({required this.icon, required this.tooltip, this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon,
              size: 16,
              color: enabled ? AppColors.navy : AppColors.textMuted.withValues(alpha: 0.4)),
        ),
      ),
    );
  }
}
