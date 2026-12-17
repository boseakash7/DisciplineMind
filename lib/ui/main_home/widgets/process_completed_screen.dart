import 'package:flutter/material.dart';

const _ink = Color(0xFF0D093D);
const _body = Color(0xFF373451);
const _purple = Color(0xFF582DF6);
const _gradient = LinearGradient(colors: [Color(0xFF502AF9), Color(0xFF8D3EF3)]);
const _markerGradient = LinearGradient(colors: [Color(0xFF9849FA), Color(0xFF7733F5)]);

// Allow text to reflow naturally when accessibility settings change the type size.
String _wrap(BuildContext context, String text) =>
    MediaQuery.textScalerOf(context).scale(12) == 12 ? text : text.replaceAll('\n', ' ');

class ProcessCompletedScreen extends StatelessWidget {
  const ProcessCompletedScreen({super.key, required this.onGotIt});

  final VoidCallback onGotIt;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      children: [
        const _Header(),
        for (final step in _Step.values) _TimelineRow(step),
        const SizedBox(height: 28),
        const _Note(),
        const SizedBox(height: 33),
        _gotItButton(),
      ],
    );

    // Scale the 369 logical pixel design up to a phone-sized maximum.
    return DefaultTextStyle(
      style: const TextStyle(fontFamily: 'Figtree', color: _ink, letterSpacing: 0),
      child: SingleChildScrollView(
        child: Center(
          child: SizedBox(
            width: 430,
            child: FittedBox(
              fit: BoxFit.fitWidth,
              child: SizedBox(width: 369, child: content),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gotItButton() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: Material(
      borderRadius: BorderRadius.circular(13),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(gradient: _gradient),
        child: InkWell(
          onTap: onGotIt,
          child: Container(
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 40),
            child: const Text(
              'Got It',
              style: TextStyle(
                fontFamily: 'Figtree',
                color: Colors.white,
                letterSpacing: 0,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 144,
          height: 118,
          child: Stack(
            children: [
              Positioned(
                top: -10,
                left: 18,
                child: Image.asset('assets/new_logo_zeno_ai.jpg', width: 108, height: 55),
              ),
              const Positioned.fill(top: 41, child: CustomPaint(painter: _Confetti())),
              const Positioned(
                top: 51,
                left: 44,
                child: DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, gradient: _gradient),
                  child: SizedBox.square(
                    dimension: 57,
                    child: Icon(Icons.check_rounded, size: 36, color: Colors.white),
                  ),
                ),
              ),
            ],
          ),
        ),
        const Text(
          'MCT Process Completed!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 21.7, height: 1.3, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 5),
        const Text(
          'Your Mind Control Trading (MCT) process\nhas been set up successfully.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.1, fontWeight: FontWeight.w500, height: 1.37, color: _body),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Confetti extends CustomPainter {
  const _Confetti();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    void dots(int color, List<Offset> points) {
      paint.color = Color(color);
      for (final point in points) {
        canvas.drawCircle(point, 2.2, paint);
      }
    }

    dots(0xFF5427ED, const [Offset(3, 38), Offset(11, 15), Offset(90, 1)]);
    dots(0xFF70C9B3, const [Offset(39, 3), Offset(121, 15), Offset(113, 44)]);
    dots(0xFF9E42EF, const [Offset(26, 54), Offset(104, 70), Offset(142, 38)]);
    dots(0xFFD0A8F5, const [Offset(33, 33), Offset(55, 71), Offset(136, 54)]);
  }

  @override
  bool shouldRepaint(_Confetti oldDelegate) => false;
}

enum _Step {
  process(
    'MCT Process',
    'Completed successfully',
    Icon(Icons.rocket_launch_outlined, color: _purple, size: 27),
  ),
  verification(
    'KYC Verification',
    'You will receive the KYC completion\nrequest from your subscribed\nResearch Analyst.',
    _IdentityCard(),
  ),
  action(
    'Your Action',
    'The KYC request has been initiated\nby the Research Analyst. Please\ncomplete the KYC to move ahead.',
    Icon(Icons.assignment_turned_in_outlined, color: Color(0xFFAFADBF), size: 27),
  ),
  signals(
    'Receive Trade Signals',
    'Once your KYC is successfully\ncompleted and approved, you will\nstart receiving trade signals from\nyour subscribed Research Analyst.',
    _SignalsIcon(),
  );

  const _Step(this.title, this.description, this.icon);
  final String title;
  final String description;
  final Widget icon;

  bool get locked => this == action || this == signals;
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow(this.step);

  final _Step step;

  @override
  Widget build(BuildContext context) {
    final pending = step == _Step.verification;
    final done = step == _Step.process;
    final locked = step.locked;
    final last = step == _Step.signals;
    final largeText = MediaQuery.textScalerOf(context).scale(12) > 14;
    final status = locked
        ? const SizedBox(
            width: 26,
            child: Icon(Icons.lock_outline_rounded, color: Color(0xFF9996AC), size: 18),
          )
        : _Status(done);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          step.title,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: FontWeight.w700,
            color: locked ? const Color(0xFF747389) : _ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _wrap(context, step.description),
          style: TextStyle(
            fontSize: 10.4,
            fontWeight: FontWeight.w500,
            height: 1.3,
            color: locked ? const Color(0xFF858398) : _body,
          ),
        ),
        if (largeText) status,
      ],
    );
    final card = Container(
      margin: EdgeInsets.fromLTRB(
        57.5,
        0,
        12,
        last
            ? 0
            : done
            ? 12.5
            : 10,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: last
            ? 9.25
            : done
            ? 8.5
            : 8.25,
      ),
      decoration: BoxDecoration(
        color: pending ? Colors.white : const Color(0xFFFAFAFC),
        border: Border.all(
          color: pending ? const Color(0xFFBE9BF6) : const Color(0xFFECECF1),
          width: .75,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            margin: EdgeInsets.only(top: done ? 0 : 2),
            decoration: BoxDecoration(
              color: locked ? const Color(0xFFF7F7FA) : const Color(0xFFF5F2FE),
              borderRadius: BorderRadius.circular(9),
            ),
            child: step.icon,
          ),
          const SizedBox(width: 13),
          Expanded(child: details),
          if (!largeText)
            Padding(
              padding: EdgeInsets.only(left: 2, top: locked ? 11 : 6),
              child: status,
            ),
        ],
      ),
    );

    const track = Color(0xFFD2D0E0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 33.5,
          width: 2,
          top: done || step == _Step.action ? 23 : 0,
          bottom: last
              ? null
              : pending
              ? -23
              : 0,
          height: last ? 23 : null,
          child: ColoredBox(color: locked ? track : const Color(0xFF9556EF)),
        ),
        Positioned(
          left: 21.5,
          top: 10,
          child: Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: locked ? null : _markerGradient,
              color: locked ? track : null,
            ),
            child: done
                ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                : Text(
                    '${step.index + 1}',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
          ),
        ),
        card,
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.done);
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: done ? const Color(0xFFE5F6F2) : const Color(0xFFFFF5EB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (done) ...[
            const Icon(Icons.check_rounded, color: _ink, size: 11),
            const SizedBox(width: 2),
          ],
          Text(
            done ? 'Completed' : 'Pending',
            style: TextStyle(
              fontSize: 10.5,
              height: 1.3,
              fontWeight: FontWeight.bold,
              color: done ? const Color(0xFF00884B) : const Color(0xFFBF5100),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 11),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F5FE),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(gradient: _markerGradient, shape: BoxShape.circle),
            child: SizedBox.square(
              dimension: 17,
              child: Center(
                child: Text(
                  'i',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Note',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.bold,
                    color: _purple,
                  ),
                ),
                Text(
                  _wrap(
                    context,
                    'You will start receiving trade signals only after your\nKYC is successfully completed and approved by the\nResearch Analyst.',
                  ),
                  style: const TextStyle(fontSize: 10.9, height: 1.28, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 24,
        height: 20,
        decoration: BoxDecoration(
          border: Border.all(color: _purple, width: 1.9),
          borderRadius: BorderRadius.circular(3),
        ),
        child: const Row(
          children: [
            Icon(Icons.person_outline_rounded, color: _purple, size: 15),
            SizedBox(width: 4, height: 1.5, child: ColoredBox(color: Color(0xFFAF89FD))),
          ],
        ),
      ),
    );
  }
}

class _SignalsIcon extends StatelessWidget {
  const _SignalsIcon();

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFA9A7B9);
    return const Stack(
      alignment: Alignment.center,
      children: [
        Icon(Icons.signal_cellular_alt_rounded, size: 26, color: color),
        Positioned(
          top: 12,
          left: 8,
          child: Icon(Icons.trending_up_rounded, size: 13, color: color),
        ),
        Positioned(top: 9, right: 10, child: Icon(Icons.circle, size: 6, color: color)),
      ],
    );
  }
}
