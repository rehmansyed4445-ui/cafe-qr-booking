import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'session.dart';
import 'theme.dart';

class RatingPromptCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onSubmitted;

  const RatingPromptCard({
    super.key,
    this.title = 'How was your visit?',
    this.subtitle = 'Share a quick rating before you go.',
    this.onSubmitted,
  });

  @override
  State<RatingPromptCard> createState() => _RatingPromptCardState();
}

class _RatingPromptCardState extends State<RatingPromptCard> {
  int _stars = 5;
  final _comment = TextEditingController();
  bool _submitting = false;
  bool _submitted = false;
  String? _err;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _err = null;
    });

    try {
      await FirebaseFirestore.instance.collection('ratings').add({
        'table': TableSession.table,
        'sessionId': TableSession.sessionId,
        'stars': _stars,
        'comment': _comment.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      setState(() => _submitted = true);
      widget.onSubmitted?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = 'Could not send rating: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_submitted) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.favorite_rounded, color: terracotta, size: 36),
              const SizedBox(height: 8),
              Text(
                'Thanks for rating $cafeName!',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'We appreciate your feedback.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(widget.subtitle, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 1; i <= 5; i++)
                  IconButton(
                    onPressed: () => setState(() => _stars = i),
                    icon: Icon(
                      i <= _stars
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: terracotta,
                      size: 32,
                    ),
                  ),
              ],
            ),
            TextField(
              controller: _comment,
              maxLength: 300,
              decoration: const InputDecoration(
                hintText: 'Optional note for the team…',
              ),
            ),
            if (_err != null) ...[
              const SizedBox(height: 6),
              Text(
                _err!,
                style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Sending…' : 'Submit rating'),
            ),
          ],
        ),
      ),
    );
  }
}
