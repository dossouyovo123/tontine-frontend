import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Traits de la signature, en coordonnées du cadre.
class SignatureController extends ChangeNotifier {
  final List<List<Offset>> _traits = [];

  bool get isEmpty => _traits.every((t) => t.isEmpty);
  List<List<Offset>> get traits => List.unmodifiable(_traits);

  void ajouterTrait(List<Offset> points) {
    _traits.add([...points]);
    notifyListeners();
  }

  void _commencer(Offset p) {
    _traits.add([p]);
    notifyListeners();
  }

  void _prolonger(Offset p) {
    if (_traits.isEmpty) return;
    _traits.last.add(p);
    notifyListeners();
  }

  void clear() {
    _traits.clear();
    notifyListeners();
  }

  /// PNG sur fond blanc, en data URL ; null si rien n'est dessiné.
  Future<String?> versPng(Size taille) async {
    if (isEmpty) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & taille, Paint()..color = Colors.white);
    _peindre(canvas, _traits);
    final image = await recorder.endRecording().toImage(taille.width.ceil(), taille.height.ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return 'data:image/png;base64,${base64Encode(data.buffer.asUint8List())}';
  }
}

void _peindre(Canvas canvas, List<List<Offset>> traits) {
  final stylo = Paint()
    ..color = AppColors.navyDark
    ..strokeWidth = 2.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final t in traits) {
    if (t.length == 1) {
      canvas.drawCircle(t.first, 1.4, stylo..style = PaintingStyle.fill);
      stylo.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(t.first.dx, t.first.dy);
    for (final p in t.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, stylo);
  }
}

/// Cadre où le membre signe avec le doigt.
/// Prend le doigt dès qu'il touche la zone : sinon la page qui défile autour gagne les traits verticaux.
class _TraitImmediat extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class SignaturePad extends StatelessWidget {
  final SignatureController controller;
  const SignaturePad({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border, width: 1.5),
          ),
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            gestures: {
              _TraitImmediat: GestureRecognizerFactoryWithHandlers<_TraitImmediat>(
                _TraitImmediat.new,
                (r) => r
                  ..onStart = ((d) => controller._commencer(d.localPosition))
                  ..onUpdate = ((d) => controller._prolonger(d.localPosition)),
              ),
            },
            child: ListenableBuilder(
              listenable: controller,
              builder: (_, __) => CustomPaint(
                painter: _SignaturePainter(controller.traits),
                child: controller.isEmpty
                    ? const Center(
                        child: Text('Signez ici',
                            style: TextStyle(color: AppColors.textMuted, fontSize: 14)),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> traits;
  _SignaturePainter(this.traits);

  @override
  void paint(Canvas canvas, Size size) => _peindre(canvas, traits);

  @override
  bool shouldRepaint(_SignaturePainter old) => true;
}
