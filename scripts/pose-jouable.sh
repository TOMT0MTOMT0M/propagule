#!/usr/bin/env bash
# Pose rapide de la version jouable de Tom, après chaque entrée (charte du 01/01/2027, décision 349) : dix minutes, pas une ronde.
# Pont construit si du Rust a changé, lecture de tous les scripts (lire-tout.sh), verif-fils.sh, ouverture du monde, gel de out/jouable.
# Usage : bash scripts/pose-jouable.sh [commit, HEAD par défaut]      (session d'essai seule)
# Rend une ligne : « POSE: PASS … », « POSE: FAIL … » (code 1), « POSE: ATTEND … » (code 3, à relancer telle quelle).
# Rien n'atteint Tom avant que les contrôles soient passés. Ce que la pose ne prouve PAS : règles Rust, sauvegardes, parcours,
# nuit : la ronde de nuit (scripts/ronde.sh) les joue. Journal des poses : out/studio/poses.log ; détail : out/pose/.
set -u
cd "$(dirname "$0")/.."
ROOT="$(pwd)"; START=$(date +%s)
GODOT="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
BUILD="$ROOT/out/verif/tree"; TREE="$ROOT/out/ronde/tree"; LOCK="$ROOT/out/verif/lock"; LOGS="$ROOT/out/pose"
FAULT='SCRIPT ERROR|Parse Error|SHADER ERROR' # pas « ERROR: » : le premier import d'un arbre neuf en écrit quatre, de police
mkdir -p "$LOGS" "$ROOT/out/studio"
SHA="$(git rev-parse --short "${1:-HEAD}" 2>/dev/null)" || { echo "POSE: FAIL (commit inconnu : ${1:-HEAD})"; exit 1; }
end() { # $1 : code ; le reste : le verdict
  local code="$1"; shift
  echo "$(date '+%d/%m %H:%M') $SHA POSE: $* ($(($(date +%s) - START)) s)" | tee -a "$ROOT/out/studio/poses.log"; exit "$code"
}
[ -e "$ROOT/out/studio/TOM-JOUE" ] && end 3 "ATTEND (Tom joue)"
round="$(cat "$ROOT/out/studio/ronde.pid" 2>/dev/null)"
[ -n "$round" ] && kill -0 "$round" 2>/dev/null && end 3 "ATTEND (une ronde tourne et tient les mêmes arbres)"
# Même verrou que la vérification : une ronde lancée maintenant attend la fin de la pose.
owner="$(cat "$LOCK/pid" 2>/dev/null)"
[ -n "$owner" ] && ! kill -0 "$owner" 2>/dev/null && rm -rf "$LOCK"
mkdir "$LOCK" 2>/dev/null || end 3 "ATTEND (out/verif/lock tenu par $(cat "$LOCK/owner" 2>/dev/null || echo inconnu))"
echo "$$" > "$LOCK/pid"; echo "pose $SHA" > "$LOCK/owner"; date +%s > "$LOCK/since"; trap 'rm -rf "$LOCK"' EXIT

# 1. Le pont : une DLL déjà construite sur le même Rust, sinon une compilation.
place() { # $1 : arbre
  [ -e "$1/.git" ] || { git worktree prune; git worktree add --detach "$1" "$SHA" >/dev/null 2>&1; }
  git -C "$1" checkout --detach --force "$SHA" >/dev/null 2>&1 && git -C "$1" clean -fdq -e '*.uid' -e '.godot' &&
    [ "$(git -C "$1" rev-parse --short HEAD)" = "$SHA" ]
}
DLL="$ROOT/out/ronde/dll-$SHA.dll"; rust="pont inchangé"
if [ ! -f "$DLL" ]; then
  from=""
  for f in $(ls -t "$ROOT"/out/ronde/dll-*.dll "$ROOT"/out/verif/dll-*.dll 2>/dev/null); do
    p="$(basename "$f" .dll)"; p="${p#dll-}"
    git diff --quiet "$p" "$SHA" -- crates Cargo.toml Cargo.lock 2>/dev/null && { from="$f"; break; }
  done
  if [ -z "$from" ]; then
    rust="pont reconstruit"
    place "$BUILD" || end 1 "FAIL (arbre de compilation impossible à mettre sur $SHA)"
    ( cd "$BUILD" && RUST_FIRST=1 RUST_MINUTES=5 RUST_WHO="dir-technique pose" bash "$ROOT/scripts/rust.sh" build --release --locked -p godot_bridge ) > "$LOGS/cargo.log" 2>&1
    code=$?
    [ "$code" = 75 ] && end 3 "ATTEND (compilation refusée : $(tail -n 1 "$LOGS/cargo.log"))"
    [ "$code" = 0 ] || end 1 "FAIL (le pont ne compile pas : $(grep -m 1 -A 1 '^error' "$LOGS/cargo.log" | tr '\n' ' ') ; out/pose/cargo.log)"
    from="$BUILD/target/release/godot_bridge.dll"
  fi
  cp -f "$from" "$DLL.tmp" && mv -f "$DLL.tmp" "$DLL" || end 1 "FAIL (copie de la DLL)"
  ls -t "$ROOT"/out/ronde/dll-*.dll | tail -n +6 | while read -r old; do rm -f "$old"; done # cinq gardées, comme la ronde
fi

# 2. Godot lit tout, dans l'arbre à part. Une lecture neuve à chaque fois : la table des classes est celle de ce commit.
place "$TREE" || end 1 "FAIL (arbre d'essai impossible à mettre sur $SHA)"
mkdir -p "$TREE/godot/addons/propagule/bin"
cp -f "$DLL" "$TREE/godot/addons/propagule/bin/godot_bridge.dll" || end 1 "FAIL (DLL de l'arbre d'essai tenue par un jeu ouvert)"
[ -d "$TREE/godot/.godot" ] || cp -r "$ROOT/godot/.godot" "$TREE/godot/.godot"
# Un programme à part : la place sans fenêtre se rend dès que la lecture est finie.
# lire-tout.sh charge chaque script ; `--import` seul n'avait vu qu'une faute sur 24 plantées (01/01/2027).
LECTURE_WHO="dir-technique pose" bash "$ROOT/scripts/lire-tout.sh" "$TREE" > "$LOGS/lecture.log" 2>&1
code=$?
[ "$code" = 75 ] && end 3 "ATTEND (place sans fenêtre refusée)"
read_all="$(grep -m 1 '^LECTURE:' "$LOGS/lecture.log")"
case "$read_all" in *PASS*) ;; *) end 1 "FAIL (${read_all:-lecture arrêtée} : $(grep -m 1 'res://' "$LOGS/lecture.log" | cut -c1-200) ; out/pose/lecture.log)" ;; esac

# 3. Le monde s'ouvre ; pendant ce temps, les calculs des scripts qui tournent sur un fil (ils ferment le jeu net, l'import ne les voit pas).
( cd "$TREE" && bash scripts/verif-fils.sh ) > "$LOGS/fils.log" 2>&1 & threads=$!
( cd "$TREE" && bash scripts/world-check.sh 20 ) > "$LOGS/monde.log" 2>&1
code=$?
wait "$threads"; wired=$?
[ "$code" = 75 ] && end 3 "ATTEND (fenêtre refusée : $(tail -n 1 "$LOGS/monde.log"))"
world="$(grep -E '^WORLD-CHECK:' "$LOGS/monde.log" | tail -n 1)"
case "$world" in *PASS*) ;; *) end 1 "FAIL (${world:-monde jamais ouvert} ; $(grep -m 1 -E "$FAULT" "$LOGS/monde.log" | cut -c1-200))" ;; esac

[ "$wired" = 75 ] && end 3 "ATTEND (place sans fenêtre refusée à verif-fils)"
grep -q '^FILS: PASS' "$LOGS/fils.log" || end 1 "FAIL ($(grep -A 1 -m 1 '^FILS:' "$LOGS/fils.log" | tr '\n' ' ' | cut -c1-220) ; out/pose/fils.log)"

# Les sauvegardes de Tom, communes à toutes les versions : copiées avant chaque pose (moins de 100 Ko, sans les caches), vingt gardées.
saves="${APPDATA:-}/Godot/app_userdata/PROPAGULE"; kept="$ROOT/out/studio/sauvegardes-tom/$(date +%Y%m%d-%H%M%S)-avant-$SHA"
if [ -d "$saves" ]; then
  mkdir -p "$kept"
  find "$saves" -maxdepth 1 -type f ! -name '*.bin' ! -name '*.tmp' -size -1024k -exec cp -p {} "$kept/" \; || end 1 "FAIL (copie des sauvegardes de Tom)"
  [ -n "$(ls "$kept")" ] || end 1 "FAIL (copie des sauvegardes de Tom vide)"
  ls -d "$ROOT"/out/studio/sauvegardes-tom/*-avant-* | sort -r | tail -n +21 | while read -r gone; do rm -rf "$gone"; done
fi

# 4. Tom : le gel d'abord, le pont de l'arbre principal ensuite. Jeu ouvert : rien n'est touché, on relance plus tard.
frozen="$(FIGER_DLL="$DLL" FIGER_IMPORTED="$TREE/godot/.godot" FIGER_LIGHT="pose rapide : tous les scripts lus, le monde s'ouvre" \
  bash scripts/figer-jouable.sh "$SHA" 2>&1 | head -n 1)"
case "$frozen" in
  *FROZEN*) ;;
  *"game is running"*) end 3 "ATTEND (Tom a la version jouable ouverte ; tout le reste est passé)" ;;
  *) end 1 "FAIL ($frozen)" ;;
esac
bridge="$(bash scripts/install-bridge.sh "$DLL" 2>&1 | tail -n 1)"
end 0 "PASS, jouable posée ; $rust ; $read_all ; ${world#WORLD-CHECK: PASS } ; $(grep -m 1 "^FILS:" "$LOGS/fils.log") ; $bridge"
