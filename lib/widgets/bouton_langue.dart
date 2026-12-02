import 'package:flutter/material.dart';

import '../i18n.dart';

/// Bascule arabe / français.
class BoutonLangue extends StatelessWidget {
  const BoutonLangue({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: changerLangue,
      style: TextButton.styleFrom(foregroundColor: Colors.white),
      child: Text(t('langue_autre'), style: const TextStyle(fontSize: 16)),
    );
  }
}
