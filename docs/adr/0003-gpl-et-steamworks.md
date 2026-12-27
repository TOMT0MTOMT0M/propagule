# 0003 — GPL v3 et Steamworks

**Statut :** validé par Tom le 27/12/2026 (décision 212 : « Oui à tout »), dans la version allégée décrite ci-dessous. **Un avis juridique reste nécessaire avant toute sortie commerciale** : ce document est une analyse technique, pas un conseil juridique.

## Mise à jour du 27/12/2026 : la version retenue

Tom a décidé que le jeu se vend sur Steam et que le multijoueur sera des parties entre amis hébergées par un joueur (décisions 211 et 212). Il a accordé la dépendance Steam et validé cet ADR.

Depuis la rédaction, le contexte a changé : **aucun code de Thrive ni d'un autre tiers sous GPL n'est repris**, et `CLAUDE.md` l'interdit. L'option E est donc acquise, et la recommandation « B comme architecture » ne se justifie plus.

**Retenu (provisoire sur la voie technique, décision 213 du producteur) : A et E.**

1. **Exception de liaison sur notre propre code** (texte ci-dessous, dans `LICENSE-EXCEPTION.md`), posée avant de lier le SDK et avant toute contribution extérieure.
2. **Steam est lié directement, dans `crates/transport` seule**, par la crate `steamworks` (MIT ou Apache-2.0), derrière l'option de compilation `steam`, **éteinte par défaut**. La version jouable, les tests et la ronde tournent sans Steam et sans compte. Remplace la décision 10 (« aucune crate du jeu ne dépend de Steamworks »).
3. **Le programme séparé (option B) devient le repli**, si l'avis juridique refuse l'exception.
4. **Ce que cette voie ferme** : tout code GPL d'un tiers, dont Thrive. En reprendre un jour demanderait l'accord de ses auteurs, ou le retour à l'option B.

**Vérifié le 27/12** : `git shortlog` ne montre qu'un auteur ; `THIRD_PARTY.md` ne cite aucun code GPL ; les 21 dépendances Cargo sont sous MIT, Apache-2.0, MPL-2.0 ou Unicode-3.0 (`cargo metadata`).

**Reste à Tom, et à lui seul** : ouvrir le compte Steamworks (100 $ par jeu ; identité, banque et impôts, jusqu'à 30 jours de vérification) ; accepter en son nom le contrat d'accès au SDK de Valve, que l'usage du SDK suppose ; l'avis juridique avant la vente, avec en premier la question des droits sur le code écrit avec une IA.

Sources et détail : `out/essaim/producteur/multi/steam.md` et `audit.md` (27/12).

## Contexte

PROPAGULE est sous GPL v3 et vise Steam, avec relais réseau, invitations et Workshop. Ces services passent par le SDK Steamworks, qui est propriétaire. La GPL demande que l'ensemble formé par le programme et ce qui lui est lié soit distribuable sous GPL, sources comprises : c'est impossible pour ce SDK.

Il y a deux questions distinctes :

1. **Lier** le SDK à du code GPL.
2. **Distribuer** du code GPL par Steam, même sans SDK. Le contrat d'abonné Steam limite la copie, la modification et l'étude des logiciels « except as otherwise permitted under this Agreement (including any Subscription Terms […]) » (https://store.steampowered.com/subscriber_agreement/), alors que la GPL (section 10) interdit d'ajouter des restrictions.

### Ce que dit Valve

https://partner.steamgames.com/doc/sdk/uploading/distributing_opensource
- Les licences à copyleft posent problème avec le SDK ; la GPL est l'exemple cité.
- Si du code tiers est incompatible avec le SDK, on ne doit pas distribuer l'application par Steam.
- Une application GPL peut être sur Steam si l'auteur du code GPL a donné sa permission.
- Valve ne vérifie pas : c'est à nous de garantir que nous avons les droits.

### Ce que dit la GPL

- **Section 7** : on peut ajouter des permissions « on material, added by you to a covered work, for which you have or can give appropriate copyright permission ». Donc sur notre code, pas sur celui des autres.
- **FAQ de la FSF** (https://www.gnu.org/licenses/gpl-faq.html, `GPLIncompatibleLibs`) : modèle d'exception pour une bibliothèque incompatible, et rappel que seuls les titulaires des droits peuvent l'accorder.
- **Même FAQ** (`MereAggregation`) : tubes et sockets relient normalement deux programmes séparés, sauf si l'échange est si intime (structures internes complexes) que l'ensemble forme un seul programme. C'est la position de la FSF, pas une décision de justice.

### Comment font les autres

| Jeu | Ce qui est constaté | Source |
|---|---|---|
| **Thrive** | N'utilise pas d'exception. La version Steam est distribuée sous une **licence particulière** : leur script dit qu'elle ne peut l'être que par Revolutionary Games Studio, « due to Steam being incompatible with the GPL license ». Possible grâce à un accord de contributeur (CLA) signé avec l'association Revolutionary Games Studio ry. | `Scripts/PackageTool.cs`, `doc/steam_license_readme.txt` (commit `66e906c`) ; https://wiki.revolutionarygamesstudio.com/wiki/CLA |
| **Warfork** (moteur sous GPL v2) | **Processus séparé** : `source/steamshim` relie le jeu à Steam par des tubes, y compris le réseau (`SteamNetworkingSockets`) et la liste de serveurs. | https://github.com/Warfork/warfork-qfusion |
| **steamshim** (zlib) | Le modèle d'origine, fait pour ce cas : « You have a GPL-licensed game and can't link directly against the Steamworks SDK ». Ne couvre que succès et statistiques. | https://github.com/icculus/steamshim |
| **Mindustry** (GPL v3) | Le code importe directement les classes Steamworks. Je n'ai trouvé ni exception dans `LICENSE`, ni explication. À ne pas prendre pour modèle. | https://github.com/Anuken/Mindustry |
| **Endless Sky** (GPL v3) | Présent sur Steam. Une recherche de `steamworks` dans son dépôt ne donne rien : semble ne pas lier le SDK. | https://github.com/endless-sky/endless-sky |
| **OpenTTD** | Note d'un développeur : l'exception doit venir des titulaires des droits ; le recours à un intermédiaire reste discuté. | https://gist.github.com/TrueBrain/bccb44cf813cb556613dcb89889bd357 |

Je n'ai trouvé aucun jeu GPL v3 publiant un texte d'exception propre à Steamworks.

## Le point dur : le code de Thrive n'est pas à nous

L'ADR 0002 prévoit de porter ou de reprendre du code de Thrive.

- **Notre exception ne couvre pas leur code**, ni les portages en Rust qui en dérivent. Seuls ses titulaires peuvent l'accorder.
- **Leur licence ne l'accorde pas.** Sa seule exception vise les mods chargés dans Thrive. Steamworks n'est pas un mod, et PROPAGULE n'est pas Thrive.
- **Leur présence sur Steam ne nous donne aucun droit.** Ils utilisent des droits que le CLA leur donne, à eux.

Concrètement :
1. Dès le premier fichier dérivé de Thrive, un exécutable de PROPAGULE lié à Steamworks ne peut pas être distribué sans leur accord. Développer et tester chez soi n'est pas concerné : la GPL encadre la distribution.
2. La même règle vaut pour tout autre code GPL tiers. Le code MIT, BSD, zlib ou Apache-2.0 ne pose pas ce problème.
3. Bonne nouvelle : le CLA prévoit une sous-licence à plusieurs niveaux et le choix de la licence (texte discuté sur https://forum.revolutionarygamesstudio.com/t/making-a-cla-for-thrive/792). **Un seul interlocuteur pourrait donc nous donner la permission.** Je n'ai pas vérifié que la version signée est identique, ni que tous les anciens contributeurs ont signé.
4. Une contribution extérieure à PROPAGULE crée le même problème chez nous si son auteur n'accepte pas l'exception.

## Options

| Option | Pour | Contre |
|---|---|---|
| **A. Exception de liaison** sur notre code | Simple, prévue par la section 7, gratuite tant que Tom est seul auteur. | Ne couvre ni Thrive ni aucun autre code GPL tiers. Insuffisante seule. |
| **B. Processus Steam séparé** | Aucun code GPL lié au SDK. Précédent en production (Warfork). Même exécutable hors de Steam. | Un programme de plus. Position de la FSF nuancée. Latence, overlay et lancement à prouver. Ne règle pas la question de la distribution. |
| **C. Ne pas utiliser Steamworks** | Aucun problème de liaison. | Pas de relais, d'invitations ni de Workshop : il faudrait héberger des serveurs. La question de la distribution demeure. |
| **D. Permission écrite de Revolutionary Games Studio** | Règle à la fois la liaison et la distribution, pour leur code. | Dépend d'eux ; peut être refusée ou tarder. |
| **E. Ne rien reprendre de Thrive** | Tom garde tous les droits ; A suffit. | On perd les reprises de l'ADR 0002. |

## Décision recommandée

**B comme architecture, A dès maintenant sur notre code, D demandée tôt, E en repli.**

1. **Aucune crate du jeu ne dépend de Steamworks.** `crates/transport` garde le canal mémoire et l'UDP, et gagne un client local vers un programme séparé, `propagule-steam`. Ce programme a son propre dépôt ou espace de travail, une licence permissive (MIT ou zlib), et ne contient aucun code dérivé du jeu ni de Thrive. Il peut utiliser la crate `steamworks` (0.13.1, MIT / Apache-2.0).
2. **Un échange volontairement pauvre** : ouvrir ou rejoindre un salon, envoyer ou recevoir des octets opaques à un pair, déposer ou récupérer un fichier du Workshop, débloquer un succès. Jamais de `Command`, de `Snapshot` ni d'état du jeu décodé par ce programme. Le protocole est public et documenté, et le jeu fonctionne sans lui.
3. **L'exception ci-dessous** est ajoutée à notre code avant la première contribution extérieure, et acceptée par chaque contributeur.
4. **Demande écrite à Revolutionary Games Studio** avant de porter les gros morceaux de Thrive. Elle vise les fichiers repris et leurs dérivés, à un commit donné, pour la liaison à Steamworks **et** la distribution par Steam, avec droit de transmettre cette permission. Tom l'écrit et l'envoie lui-même : leur `CONTRIBUTING.md` refuse les messages rédigés par une IA.
5. **Barrière de sortie.** Pas de publication sur Steam, même gratuite ou en accès anticipé, avec du code dérivé de Thrive sans leur accord écrit, ou sans un avis juridique qui dise que B suffit. À défaut, on retire ces modules (E).

### Pourquoi pas B seule

B répond à la première question, pas à la seconde. Valve parle de la permission de l'auteur, et Thrive lui-même juge Steam incompatible avec la GPL. Pour notre code, nous donnons cette permission ; pour le leur, il faut la demander.

## Proposition de texte d'exception

Rédigée d'après le modèle de la FSF, à relire par un juriste. En anglais, comme la licence. À placer dans `LICENSE-EXCEPTION.md`, avec un renvoi dans l'en-tête de chaque fichier couvert. Ne pas modifier le texte de `LICENSE`.

> **Additional permission under GNU GPL version 3 section 7**
>
> This additional permission applies only to the source files of PROPAGULE that carry a notice referring to it (the "Covered Files"). It is granted by the copyright holders of the Covered Files, for their own material only.
>
> If you modify the Covered Files, or any covered work based on them, by linking or combining them with the Steamworks SDK distributed by Valve Corporation (or a modified version of that SDK), containing parts covered by the terms of the Valve Corporation Steamworks SDK Access Agreement, the copyright holders of the Covered Files grant you additional permission to convey the resulting work, including through the Steam distribution service. The Corresponding Source for a non-source form of such a combination need not include the source code of the Steamworks SDK.
>
> In every other respect the GNU General Public License continues to apply to the Covered Files, including the obligation to provide their Corresponding Source.
>
> This permission does not extend to material whose copyright is held by third parties, including material derived from Thrive (Copyright Revolutionary Games), unless those copyright holders have granted an equivalent permission. If you convey a work that contains such material, you must obtain that permission or comply with the GNU General Public License without this exception.
>
> If you modify the Covered Files, you may extend this permission to your version, but you are not obliged to do so. If you do not wish to do so, delete this notice from your version.

En-tête des fichiers couverts :

> `SPDX-License-Identifier: GPL-3.0-or-later` — Additional permission under GPL v3 section 7: see `LICENSE-EXCEPTION.md`.

Les fichiers dérivés de Thrive ou d'un autre code GPL tiers portent l'en-tête de l'ADR 0002, **sans** ce renvoi.

## Conséquences

- **À changer dans `CLAUDE.md` et le master prompt si Tom valide** : ils placent Steam dans `crates/transport`. Rien n'y est encore écrit, le changement ne coûte donc rien aujourd'hui.
- **Preuve technique à faire** avant le premier test réseau par Steam : latence ajoutée, débit à 12 joueurs, overlay, invitations, arrêt propre si l'un des deux programmes tombe. Rien de tout cela n'est mesuré.
- Le jeu, le serveur dédié et les tests tournent sans Steam et sans compte : utile aussi pour l'intégration continue.
- La fiche Steam et le jeu doivent annoncer la GPL, donner le lien vers les sources exactes de chaque version, et ne pas utiliser de DRM. Des conditions propres au jeu devront dire que la GPL prévaut sur les limites du contrat d'abonné ; leur formulation revient au juriste.
- Règles de contribution à écrire avant d'ouvrir le dépôt : accord explicite sur la licence et sur l'exception.
- Toute dépendance GPL ajoutée plus tard rouvre la question : le `reviewer` la bloque sans mention dans `THIRD_PARTY.md`.

## Questions pour le juriste

1. Le programme séparé suffit-il pour livrer du code dérivé de Thrive à côté du SDK, dans le même dépôt Steam ?
2. La distribution par Steam d'un code GPL tiers, sans accord de son auteur, est-elle compatible avec la section 10 ?
3. L'accord de Revolutionary Games Studio ry suffit-il, au vu de leur CLA ?
4. Quelle est la titularité du code écrit avec l'aide d'une IA, et Tom peut-il accorder l'exception dessus ?

## Révision

Rouvrir à la réponse de Revolutionary Games Studio, après l'avis juridique, si la preuve technique échoue, ou si Valve change ses règles sur l'open source.
