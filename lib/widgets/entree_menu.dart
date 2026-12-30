import 'package:flutter/material.dart';

/// Un choix d'un menu ⋮ : une icône grise, toujours suivie de son texte.
/// La couleur est fixée ici : dans une barre verte, l'icône serait blanche sur clair.
PopupMenuItem<String> entreeMenu(String valeur, IconData icone, String texte) =>
    PopupMenuItem(
      value: valeur,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 22, color: Colors.black54),
          const SizedBox(width: 12),
          Flexible(child: Text(texte)),
        ],
      ),
    );
