#!/usr/bin/env bash
# Fige une version jouable À PART du travail en cours (demande de Tom, 22/12/2026).
# Fige LE COMMIT DEMANDÉ (HEAD par défaut) dans out/jouable (arbre git séparé, détaché), avec
# la DLL et les ressources importées de l'arbre de vérification. Conditions : la vérification
# de ce commit est passée (out/verif/pass-*.txt le couvre) et la DLL de out/verif/tree lui
# correspond (même commit, ou aucun changement de Rust entre les deux). Sinon : FAIL, on ne
# fige jamais un autre commit que celui demandé. Les directions ne touchent jamais out/jouable.
# Usage : bash scripts/verify-commit.sh [rév] && bash scripts/figer-jouable.sh [rév]
# Puis, pour la preuve : (cd out/jouable && bash scripts/tour.sh)
# La sauvegarde du joueur (user://) est commune aux deux arbres : ce script n'y touche pas.
# D'un seul tenant (01/01/2027) : la version neuve se prépare entière dans out/jouable-neuve, puis prend la place de out/jouable par
# deux changements de nom. Un arrêt avant ne touche à rien ; entre les deux, JOUER.cmd prend out/jouable-avant, la version d'avant,
# que l'appel suivant remet en place. Un seul gel à la fois : la pose et la ronde tiennent out/verif/lock.
# FIGER_LIGHT="<raison>", avec FIGER_DLL : gel d'un petit lot sans la vérification de 13 min, quand le
# producteur le demande (25/12/2026). Le jeu figé est essayé à la main tout de suite après.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
tree="$root/out/verif/tree"
play="$root/out/jouable"; new="$root/out/jouable-neuve"; old="$root/out/jouable-avant"
# Coupé entre les deux changements de nom, la dernière fois : la version d'avant reprend sa place.
if [ ! -d "$play" ] && [ -d "$old" ]; then mv "$old" "$play" && git -C "$root" worktree repair "$play" >/dev/null 2>&1; fi
dll="$tree/target/release/godot_bridge.dll"

# FIGER_DLL=<fichier> FIGER_IMPORTED=<dossier .godot> : DLL et ressources importées mises de
# côté pour CE commit par scripts/ronde.sh (l'arbre de vérification peut avoir bougé depuis).
if [ -n "${FIGER_DLL:-}" ]; then
  sha="$(git -C "$root" rev-parse --short "${1:-HEAD}" 2>/dev/null)"
  ok=""
  for f in "$root"/out/verif/pass-*.txt; do
    [ -e "$f" ] || continue
    p="$(basename "$f" .txt)"; p="${p#pass-}"
    git -C "$root" merge-base --is-ancestor "$sha" "$p" 2>/dev/null && { ok=1; break; }
  done
  # Gel léger : la vérification est remplacée par sa raison, écrite dans JOUABLE.txt. Un ancêtre
  # vérifié reste exigé.
  if [ -n "$sha" ] && [ -z "$ok" ] && [ -n "${FIGER_LIGHT:-}" ]; then
    for f in $(ls -t "$root"/out/verif/pass-*.txt); do
      p="$(basename "$f" .txt)"; p="${p#pass-}"
      git -C "$root" merge-base --is-ancestor "$p" "$sha" 2>/dev/null && { ok=1; light="$p"; break; }
    done
  fi
  if [ -z "$sha" ] || [ -z "$ok" ] || [ ! -f "$FIGER_DLL" ]; then
    echo "JOUABLE: FAIL ($sha is not verified, or FIGER_DLL is missing)"; exit 1
  fi
  dll="$FIGER_DLL"; built="$sha"; given=1
elif [ -d "$root/out/verif/lock" ]; then
  echo "JOUABLE: FAIL (a verification is running in out/verif; wait for it)"; exit 1
fi
if [ -z "${given:-}" ]; then
sha="$(git -C "$root" rev-parse --short "${1:-HEAD}" 2>/dev/null)"
if [ -z "$sha" ]; then echo "JOUABLE: FAIL (unknown revision: ${1:-HEAD})"; exit 1; fi
built="$(git -C "$tree" rev-parse --short HEAD 2>/dev/null)"
covered=""
for f in "$root"/out/verif/pass-*.txt; do
  [ -e "$f" ] || continue
  p="$(basename "$f" .txt)"; p="${p#pass-}"
  if git -C "$root" merge-base --is-ancestor "$sha" "$p" 2>/dev/null; then covered="$p"; break; fi
done
if [ -z "$covered" ]; then
  echo "JOUABLE: FAIL ($sha is not verified; run scripts/verify-commit.sh $sha first)"; exit 1
fi
if [ -z "$built" ] || [ ! -f "$dll" ] || [ ! -f "$root/out/verif/pass-$built.txt" ]; then
  echo "JOUABLE: FAIL (no verified build in out/verif/tree; run scripts/verify-commit.sh $sha first)"; exit 1
fi
# La DLL de out/verif/tree vaut pour $sha si le Rust est le même aux deux commits.
if [ "$built" != "$sha" ] &&
  ! git -C "$root" diff --quiet "$built" "$sha" -- crates Cargo.toml Cargo.lock; then
  echo "JOUABLE: FAIL (out/verif/tree holds the build of $built, whose Rust differs from $sha; run VERIFY_FORCE=1 scripts/verify-commit.sh $sha)"; exit 1
fi
fi
# Plages connues pour bloquer le jeu alors que la vérification courte passe.
while read -r bad fix why; do
  case "$bad" in "" | "#"*) continue ;; esac
  if git -C "$root" merge-base --is-ancestor "$bad" "$sha" 2>/dev/null &&
    ! git -C "$root" merge-base --is-ancestor "$fix" "$sha" 2>/dev/null; then
    echo "JOUABLE: FAIL ($sha contains $bad without its fix $fix: $why)"; exit 1
  fi
done < <(tr -d '\r' < "$root/scripts/plages-interdites.txt")
if wmic process where "name like 'Godot%'" get CommandLine 2>/dev/null | grep -i -q 'out[\\/]jouable'; then
  echo "JOUABLE: FAIL (the frozen game is running; close it first)"; exit 1
fi

# L'arbre neuf : celui qui a servi la fois d'avant, sinon un arbre tout neuf. out/jouable ne bouge pas d'ici les changements de nom.
if [ ! -d "$new" ] && [ -d "$old" ]; then mv "$old" "$new" || { echo "JOUABLE: FAIL (out/jouable-avant is held by a program)"; exit 1; }; fi
[ -d "$new" ] && git -C "$root" worktree repair "$new" >/dev/null 2>&1
if [ ! -e "$new/.git" ]; then
  git -C "$root" worktree prune
  git -C "$root" worktree add --detach "$new" "$sha" >/dev/null 2>&1 || { echo "JOUABLE: FAIL (git worktree add)"; exit 1; }
else
  git -C "$new" checkout --detach --force "$sha" >/dev/null 2>&1 || { echo "JOUABLE: FAIL (git checkout $sha)"; exit 1; }
  # Retire ce qui a disparu du dépôt ; garde les ressources importées et les .uid.
  git -C "$new" clean -fdq -e '*.uid' -e '.godot'
fi

mkdir -p "$new/godot/addons/propagule/bin"
cp -f "$dll" "$new/godot/addons/propagule/bin/godot_bridge.dll" || { echo "JOUABLE: FAIL (DLL copy)"; exit 1; }
# Ressources importées et table des classes : toujours recopiées, elles doivent être celles du
# commit figé (arbre de vérification, même commit ; à défaut celles de l'arbre de travail).
src="${FIGER_IMPORTED:-$tree/godot/.godot}"; [ -d "$src" ] || src="$root/godot/.godot"
rm -rf "$new/godot/.godot" && cp -r "$src" "$new/godot/.godot" || { echo "JOUABLE: FAIL (.godot copy)"; exit 1; }
# Si l'arbre de vérification est à un autre commit (même Rust), on réimporte ce qui a changé.
if [ "$built" != "$sha" ]; then
  timeout 900 "${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" \
    --headless --path "$new/godot" --import >/dev/null 2>&1
fi
printf '%s\n%s\nDLL: build of %s\n' "$sha" "$(date '+%d/%m/%Y %H:%M')" "$built" > "$new/JOUABLE.txt"
[ -n "${light:-}" ] && printf 'GEL LÉGER, non vérifié en entier (dernier ancêtre vérifié : %s) : %s\n' "$light" "$FIGER_LIGHT" >> "$new/JOUABLE.txt"
# Tout est prêt : les deux changements de nom, et le retour en arrière si le second est refusé.
if [ -d "$play" ]; then
  mv -T "$play" "$old" 2>/dev/null || { echo "JOUABLE: FAIL (the frozen game is running, or a program holds out/jouable; nothing changed)"; exit 1; }
fi
if ! mv -T "$new" "$play" 2>/dev/null; then
  [ -d "$old" ] && mv "$old" "$play"; git -C "$root" worktree repair "$play" "$new" >/dev/null 2>&1
  echo "JOUABLE: FAIL (out/jouable-neuve is held by a program; the previous version is back)"; exit 1
fi
git -C "$root" worktree repair "$play" "$old" >/dev/null 2>&1
echo "JOUABLE: FROZEN at $sha ($(git -C "$play" log -1 --format=%s | cut -c1-70))"
echo "JOUABLE: play with  T:\\tools\\godot\\4.8\\Godot_v4.8-stable_win64.exe --path T:\\propagule\\out\\jouable\\godot"
