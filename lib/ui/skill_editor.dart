import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/skill.dart';
import '../services/skill_parser.dart';
import '../state/app_state.dart';
import 'profile_tab.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

const newSkillTemplate = '''---
id: my_new_skill
name: My New Skill
description: One sentence about what learners will be able to do.
version: 1
author: your-github-name
icon: 🌱
color: "#10B981"
level: beginner
tags: [hobby]
---

# My New Skill

A short intro: why this skill is worth learning.

## The basics

### First lesson

#### Learn
Explain one idea in a few short paragraphs. **Bold** the key point.

#### Quiz
Check the idea with a question.
- [ ] A wrong answer
- [x] The right answer
- [ ] Another wrong answer
> Explain why the right answer is right.

#### Drill: Try it for real {reps: 5}
Describe exactly what to do, so the learner can practise it again later.
''';

/// Markdown editor for creating or editing a skill, with live validation.
class SkillEditorScreen extends ConsumerStatefulWidget {
  final String? initial;

  const SkillEditorScreen({super.key, this.initial});

  @override
  ConsumerState<SkillEditorScreen> createState() => _SkillEditorScreenState();
}

class _SkillEditorScreenState extends ConsumerState<SkillEditorScreen> {
  late final _text =
      TextEditingController(text: widget.initial ?? newSkillTemplate);
  Skill? _skill;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _validate();
    _text.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 350), _validate);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _validate() {
    try {
      final s = const SkillParser().parse(_text.text);
      setState(() {
        _skill = s;
        _error = null;
      });
    } on SkillFormatException catch (e) {
      setState(() {
        _skill = null;
        _error = e.toString();
      });
    }
  }

  Future<void> _save() async {
    final skill = _skill;
    if (skill == null) return;
    final existing = ref.read(appProvider).requireValue.installed;
    final isEdit = widget.initial != null;
    if (!isEdit && existing.containsKey(skill.id)) {
      showToast(context,
          'You already have a skill with id "${skill.id}". Change the id.');
      return;
    }
    await ref.read(appProvider.notifier).installSkill(_text.text);
    if (!mounted) return;
    Navigator.pop(context);
    ref.read(tabProvider.notifier).go(AppTab.learn);
    showToast(context, 'Saved ${skill.name}');
  }

  @override
  Widget build(BuildContext context) {
    final ok = _skill != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initial == null ? 'New skill' : 'Edit skill',
            style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Format guide',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => launchUrl(
              Uri.parse(
                  'https://github.com/leondgarse/human_agent/blob/main/skills/README.md'),
              mode: LaunchMode.externalApplication,
            ),
          ),
          if (ok)
            IconButton(
              tooltip: 'Share to community',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => showShareDialog(context, _skill!),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          color: ok ? C.goodBg : C.badBg,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            Icon(ok ? Icons.check_circle_rounded : Icons.error_rounded,
                color: ok ? C.good : C.bad, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ok
                    ? '${_skill!.icon}  ${_skill!.name}: ${plural(_skill!.units.length, 'unit')} · '
                        '${plural(_skill!.lessons.length, 'lesson')} · ${plural(_skill!.drillCount, 'drill')}'
                        '${_skill!.videoCount > 0 ? ' · ${plural(_skill!.videoCount, 'video')}' : ''}'
                        '${_skill!.routines.isNotEmpty ? ' · ${plural(_skill!.routines.length, 'routine')}' : ''}'
                    : _error!,
                style: TextStyle(
                    color: ok ? shade(C.good, 0.1) : C.bad,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ]),
        ),
        Expanded(
          child: TextField(
            controller: _text,
            expands: true,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(
                fontFamily: 'monospace',
                fontFamilyFallback: monoFallback,
                fontSize: 14,
                height: 1.45),
            decoration: const InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.all(16),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: C.line, width: 2))),
            child: ChunkyButton(
              label: 'Save and learn',
              onPressed: ok ? _save : null,
            ),
          ),
        ),
      ]),
    );
  }
}
