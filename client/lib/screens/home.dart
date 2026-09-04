import 'package:flutter/material.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import 'home/drawer.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.home),
      ),
      drawer: const CategoriesDrawer(),
      body: const SizedBox.shrink(),
    );
  }
}
