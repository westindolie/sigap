import 'dart:convert';
import 'dart:io';

import 'package:sigap_app/features/tanya_sigap/domain/check_engine.dart';
import 'package:sigap_app/features/tanya_sigap/domain/knowledge.dart';

KnowledgeBase loadKb() =>
    KnowledgeBase.fromJson(jsonDecode(File('assets/ai/cards.json').readAsStringSync()) as Map<String, dynamic>);

CheckRules loadRules() =>
    CheckRules.fromJson(jsonDecode(File('assets/ai/checks.json').readAsStringSync()) as Map<String, dynamic>, loadKb());
