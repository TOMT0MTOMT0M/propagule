---
name: emprunt
description: Reprend du code, un shader ou un asset tiers dans PROPAGULE en respectant les licences. Utiliser avant d'écrire un système qui existe peut-être déjà, et avant d'ajouter toute dépendance, tout fichier ou tout asset venu d'ailleurs.
argument-hint: <ce dont on a besoin>
---

Règle du projet : copier d'abord, écrire ensuite. Mais un emprunt mal licencié coûte plus cher qu'une réécriture.

## 1. Chercher

Regarde l'annexe de `MASTER_PROMPT.md`, puis le web. Préfère un projet maintenu, à la licence claire, qui annonce Godot 4.7.

## 2. Vérifier la licence, dans le dépôt lui-même

| Licence | Décision |
|---|---|
| MIT, BSD, Apache-2.0, MPL-2.0, CC0 | Reprenable |
| CC-BY | Reprenable avec crédit (assets) |
| GPL v3 d'un tiers, dont Thrive | **Pas sans décision de Tom** : voir `docs/adr/0003-gpl-et-steamworks.md`. Du code dérivé d'un tiers sous GPL bloquerait une sortie Steam sans l'accord de ses auteurs. S'inspirer de l'idée reste permis. |
| CC BY-SA, non commercial, « recherche », propriétaire, aucune licence | Interdit |

Vérifie aussi les fichiers joints : un dépôt MIT peut contenir un asset aux droits restrictifs (scan, texture, son). Ne reprends rien d'un jeu propriétaire.

## 3. Reprendre

- Dépendance Cargo : version exacte (`=x.y.z`).
- Fichiers copiés : garde l'en-tête de licence d'origine, n'en retire rien.
- Note l'emprunt dans `THIRD_PARTY.md` : nom, URL, licence, commit ou version, fichiers repris, emplacement dans PROPAGULE.
- N'exécute aucun script ni binaire d'un dépôt cloné pour lecture.

## 4. Garder l'identité du jeu

Copier du code n'est pas copier un jeu. Les noms, créatures, organites, écrans, textes, niveaux et sons de PROPAGULE sont originaux : un emprunt n'apporte que de la technique.

## 5. Dire ce qui n'est pas vérifié

Si la licence d'un fichier n'a pas pu être lue, écris-le et ne reprends pas ce fichier.
