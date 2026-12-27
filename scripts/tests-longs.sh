#!/usr/bin/env bash
# Passe les tests Rust marqués `#[ignore]` (trop longs pour la ronde), par morceaux de 5 min au plus, chacun dans la
# file Rust du studio, sur l'arbre de la dernière ronde (out/verif/tree). Une fois par demi-journée (décision 139).
#   bash scripts/tests-longs.sh [--liste] [--mesures] [--rejouer] [--morceaux=<n>] [motif…]
#   --liste : dit ce qui serait joué et l'état de chacun, sans rien jouer (compile s'il le faut).
#   --mesures : joue aussi les mesures et les outils à image. --rejouer : rejoue aussi ce qui a déjà réussi.
#   --morceaux=<n> : s'arrête après n passages dans la file. motif : seulement les tests dont le nom le contient.
# La liste vient des programmes de test eux-mêmes, avec la raison écrite dans `#[ignore = "…"]` : « mesure »,
# « measure » ou « capture » dans cette raison, et le test est listé sans être joué. S'y ajoutent les tests ignorés
# en debug seulement (`cfg_attr(debug_assertions, ignore…)`), que la ronde ne joue pas non plus.
# Ordre : la faune, puis du plus court au plus long d'après la dernière durée relevée.
# Coupures : un morceau à 5 min ; un test qui les dépasse à lui seul est rejoué seul, annoncé, coupé à 15 min.
# Arrêt propre (PARTIAL) dès que Tom joue ou qu'une vérification prend ou attend l'arbre de la ronde.
# Reprise : ce qui a réussi sur le même Rust (crates/, Cargo.toml, Cargo.lock) n'est pas rejoué.
# Journal : out/studio/tests-longs.log, une ligne par test (heure, commit, verdict, durée, programme, test, message) ;
# messages d'échec entiers dans out/studio/tests-longs/. Dernière ligne : « TESTS-LONGS: PASS|FAIL|PARTIAL (…) ».
set -uo pipefail

CHUNK=300  # s, un passage dans la file
LIMIT=900  # s, un test joué seul
UNKNOWN=30 # s, prévues pour un test jamais joué : le morceau est coupé de toute façon à CHUNK

# Pourquoi s'arrêter, dans _stop ; vide sinon. Une vérification s'inscrit dans out/verif/queue avant de prendre
# out/verif/lock, et ne touche à l'arbre qu'avec ce verrou.
blocked() {
  local f pid; _stop=""
  [ -e "$ROOT/out/studio/TOM-JOUE" ] && { _stop="Tom joue"; return 0; }
  for f in "$ROOT"/out/verif/queue/*; do
    [ -e "$f" ] || continue
    kill -0 "${f##*/}" 2>/dev/null && { _stop="une vérification attend l'arbre de la ronde ($(cat "$f" 2>/dev/null))"; return 0; }
  done
  [ -d "$ROOT/out/verif/lock" ] || return 1
  pid=""; read -r pid 2>/dev/null <"$ROOT/out/verif/lock/pid"
  [ "$pid" = "$$" ] && return 1
  if [ -z "$pid" ] || kill -0 "$pid" 2>/dev/null; then _stop="une vérification travaille dans l'arbre de la ronde"; return 0; fi
  return 1
}
# L'arbre est-il encore au commit joué ?
moved() { [ "$(git -C "$TREE" rev-parse --short HEAD 2>/dev/null)" != "$SHA" ]; }

stop_child() {
  [ -n "${CHILD:-}" ] || return 0
  kill "$CHILD" 2>/dev/null; sleep 1; kill -9 "$CHILD" 2>/dev/null
  wait "$CHILD" 2>/dev/null; CHILD=""
}
unlock_tree() {
  [ "$(cat "$ROOT/out/verif/lock/pid" 2>/dev/null)" = "$$" ] && rm -rf "$ROOT/out/verif/lock"
  return 0
}
finish() {
  local code=$?
  stop_child; unlock_tree; rust_token_release
  [ -n "${SAID:-}" ] || verdict "PARTIAL (arrêté avant la fin, code $code ; relancer pour la suite)"
  rm -rf "$WORK" "$STATE/lock"
}
verdict() { SAID=1; echo "TESTS-LONGS: $*" | tee -a "$LOG"; }

# Compile les programmes de test en release, dans l'arbre de la ronde et avec son verrou : une vérification qui
# arrive attend quelques secondes, le temps que la compilation s'arrête. Coupée à CHUNK, cargo reprend où il en était.
build() {
  local try begin packages code
  packages="$(cd "$TREE" && git grep -lE '#\[(cfg_attr\([^]]*)?ignore' -- 'crates/*.rs' | cut -d/ -f2 | sort -u | sed 's/^/-p /' | tr '\n' ' ')"
  for try in 1 2 3; do
    RUST_MINUTES=5 rust_token_take "dir-technique tests-longs : compilation"
    if blocked || moved || ! mkdir "$ROOT/out/verif/lock" 2>/dev/null; then rust_token_release; _stop="${_stop:-arbre de la ronde pris}"; return 2; fi
    echo "$$" >"$ROOT/out/verif/lock/pid"; echo "tests-longs, compilation" >"$ROOT/out/verif/lock/owner"; date +%s >"$ROOT/out/verif/lock/since"
    begin=$SECONDS; code=""
    # `command cargo` et non la fonction : il faut pouvoir l'arrêter, lui et ses rustc.
    (cd "$TREE" && unset CARGO_TARGET_DIR && exec cargo --config "$_rust_mark" test --release $packages --tests --no-run --message-format=json) \
      >"$WORK/build.json" 2>"$WORK/build.err" &
    CHILD=$!
    while kill -0 "$CHILD" 2>/dev/null; do
      sleep 2
      blocked && { stop_child; unlock_tree; rust_token_release; return 2; }
      [ $((SECONDS - begin)) -ge "$CHUNK" ] && { stop_child; code=cut; break; }
    done
    [ -n "$CHILD" ] && { wait "$CHILD"; code=$?; CHILD=""; }
    unlock_tree; rust_token_release
    echo "compilation : $((SECONDS - begin)) s, code $code"
    [ "$code" = cut ] && continue
    [ "$code" = 0 ] || { tail -n 30 "$WORK/build.err"; _stop="compilation en échec"; return 1; }
    { echo "$SHA"
      grep '"reason":"compiler-artifact"' "$WORK/build.json" | grep '"test":true' | tr -d '\r' |
        sed -n 's/.*"manifest_path":"\([^"]*[^"\\/]\)[\\/]*Cargo\.toml".*"executable":"\([^"]*\)".*/\1\t\2/p' | sed 's#\\\\#/#g'
    } >"$STATE/programs"
    return 0
  done
  _stop="compilation non finie en trois passages"; return 2
}
built() {
  local folder program first=1
  [ "$(head -n 1 "$STATE/programs" 2>/dev/null)" = "$SHA" ] || return 1
  while IFS=$'\t' read -r folder program; do
    [ "$first" = 1 ] && { first=0; continue; }
    [ -x "$program" ] || return 1
  done <"$STATE/programs"
  [ "$(wc -l <"$STATE/programs")" -gt 1 ]
}

# Écrit $WORK/tests : programme court, dossier, programme, test, genre (preuve ou mesure), raison.
find_tests() {
  local folder program short name line kind names
  # Même compilation, même liste : l'interroger prend des minutes quand la machine est chargée.
  [ "$STATE/list" -nt "$STATE/programs" ] && { cp "$STATE/list" "$WORK/tests"; return; }
  # Ignorés en debug seulement : libtest ne les dit pas ignorés en release, leur nom se lit dans la source.
  (cd "$TREE" && git grep -hA3 -E 'cfg_attr\(debug_assertions, *ignore' -- 'crates/*.rs') | tr -d '\r' |
    sed -n 's/^[ ]*fn \([a-z0-9_]*\).*/\1/p' >"$WORK/debug_only"
  : >"$WORK/tests"
  tail -n +2 "$STATE/programs" | while IFS=$'\t' read -r folder program; do
    short="$(basename "$folder")/$(basename "$program" .exe | sed 's/-[0-9a-f]*$//')"
    mapfile -t names < <("$program" --ignored --list </dev/null 2>/dev/null | tr -d '\r' | sed -n 's/: test$//p')
    if [ "${#names[@]}" -gt 0 ]; then
      # Sans --ignored, un test ignoré ne tourne pas : libtest rend sa raison.
      "$program" --exact "${names[@]}" </dev/null 2>/dev/null | tr -d '\r' | sed -n 's/^test \(.*\) \.\.\. ignored\(, \)\{0,1\}/\1\t/p' |
        while IFS=$'\t' read -r name line; do
          case "${line,,}" in *mesure* | *measure* | *capture*) kind=mesure ;; *) kind=preuve ;; esac
          printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$short" "$folder" "$program" "$name" "$kind" "$line"
        done >>"$WORK/tests"
    fi
    # Un seul awk : une boucle lancerait un programme par test, plusieurs minutes quand la machine est chargée.
    "$program" --list </dev/null 2>/dev/null | tr -d '\r' | sed -n 's/: test$//p' |
      awk -v OFS='\t' -v only="$WORK/debug_only" -v head="$short"$'\t'"$folder"$'\t'"$program" '
        BEGIN { while ((getline name < only) > 0) wanted[name] = 1 }
        { name = $0; sub(/.*::/, "", name); if (name in wanted) print head, $0, "preuve", "ignoré en debug seulement" }' >>"$WORK/tests"
  done
  cp "$WORK/tests" "$STATE/list.new" && mv -f "$STATE/list.new" "$STATE/list"
}

# Commits du journal qui ont le même Rust que celui-ci, dans $WORK/same.
same_code() {
  local c
  { echo "$SHA"; cut -f 2 "$LOG"; } | grep -xE '[0-9a-f]{7,40}' | sort -u | while read -r c; do
    git -C "$ROOT" diff --quiet "$c" "$SHA" -- crates Cargo.toml Cargo.lock 2>/dev/null && echo "$c"
  done >"$WORK/same"
}
# État de chaque test, d'après le journal, dans $WORK/state : durée prévue, dernier verdict sur ce Rust (écrit après la
# ligne $FROM du journal, pour --rejouer), puis ses colonnes.
read_state() {
  awk -F '\t' -v OFS='\t' -v same="$WORK/same" -v unknown="$UNKNOWN" -v chunk="$CHUNK" -v limit="$LIMIT" -v from="$FROM" '
    BEGIN { while ((getline c < same) > 0) ok[c] = 1 }
    FILENAME == ARGV[1] {
      if (NF < 6) next
      key = $5 "\t" $6
      if ($3 == "PASS" || $3 == "FAIL") took[key] = $4 + 0
      else if ($3 == "COUPÉ" && 2 * $4 > took[key]) took[key] = 2 * $4
      if (($2 in ok) && FNR > from) { last[key] = $3; if ($3 == "COUPÉ" && $4 >= limit) last[key] = "TROP LONG" }
      next
    }
    { key = $1 "\t" $4; print (key in took ? took[key] : unknown), (key in last ? last[key] : "-"), $0 }
  ' "$LOG" "$WORK/tests" >"$WORK/state"
}

# Une ligne au journal, et la même à l'écran.
note() { # verdict, durée, programme, test, message
  printf '%(%F %T)T\t%s\t%s\t%s\t%s\t%s\t%s\n' -1 "$SHA" "$1" "$2" "$3" "$4" "$5" >>"$LOG"
  echo "  $1 $4 ($3), $2 s${5:+ : $5}"
}
# Résultats rendus depuis le dernier appel, lus dans la sortie du programme en cours. La durée du premier test d'un
# programme comprend ce qu'il prépare pour les suivants (les dix cartes de planet.rs).
harvest() {
  local line name result
  mapfile -t lines < <(grep -aE '^test .* \.\.\. (ok|FAILED)' "$OUT" | tr -d '\r')
  while [ "$seen" -lt "${#lines[@]}" ]; do
    line="${lines[$seen]}"; seen=$((seen + 1))
    result="${line##* ... }"; name="${line#test }"; name="${name%% ... *}"; name="${name% - should panic}"
    if [ "$result" = ok ]; then note PASS $((SECONDS - mark)) "$short" "$name" ""
    else failed+=("$name"$'\t'$((SECONDS - mark))); fi
    mark=$SECONDS
  done
}
# Les échecs s'écrivent à la fin : libtest ne rend leur message qu'une fois le programme fini.
write_failures() {
  local entry name file message
  for entry in ${failed[@]+"${failed[@]}"}; do
    name="${entry%%$'\t'*}"; file="$STATE/$SHA-${name//::/-}.txt"
    sed -n "/^---- $name stdout ----/,/^\(----\|failures:\)/{/^failures:/d;p}" "$OUT" | tr -d '\r' >"$file"
    message="$(grep -a -A2 'panicked at' "$file" | tr '\n\t' '  ' | cut -c 1-300)"
    [ -n "$message" ] || message="message perdu (programme coupé avant la fin) : rejouer ce test seul"
    note FAIL "${entry##*$'\t'}" "$short" "$name" "$message (détail : ${file#"$ROOT"/})"
  done
}
# Joue les tests $4… du programme $3 ; s'arrête à $chunk_end ou si `blocked`. Rend 0, ou 1 quand le morceau doit finir.
play() {
  local short="$1" folder="$2" program="$3" seen=0 mark=$SECONDS cut="" code running failed=() lines; shift 3
  OUT="$WORK/out"; : >"$OUT"
  # Un seul fil de libtest : les tests se suivent, chacun a sa durée, et ils partagent leurs cartes.
  (cd "$folder" && exec "$program" --include-ignored --exact --test-threads=1 "$@") >"$OUT" 2>&1 </dev/null &
  CHILD=$!
  while kill -0 "$CHILD" 2>/dev/null; do
    sleep 1; harvest
    if blocked; then cut=stop; elif [ "$SECONDS" -ge "$chunk_end" ]; then cut=limit; fi
    [ -z "$cut" ] || { stop_child; break; }
  done
  [ -n "$CHILD" ] && { wait "$CHILD"; code=$?; CHILD=""; }
  harvest
  running="$(tail -n 1 "$OUT" | tr -d '\r' | sed -n 's/^test \(.*\) \.\.\. .*/\1/p')"; running="${running% - should panic}"
  write_failures
  case "$cut" in
    limit) [ "$seen" -ge $# ] || note COUPÉ $((SECONDS - mark)) "$short" "${running:-$1}" "coupé à la limite du morceau"; return 1 ;;
    stop) return 1 ;;
  esac
  # Le programme s'est arrêté tout seul sans rendre tous ses verdicts : pile, mémoire, abandon.
  [ "$seen" -ge $# ] || note FAIL $((SECONDS - mark)) "$short" "${running:-$1}" "programme arrêté en cours de test, code $code : $(tail -n 3 "$OUT" | tr '\r\n\t' '   ' | cut -c 1-300)"
  return 0
}

main() {
  cd "$(dirname "${BASH_SOURCE[0]}")" && ROOT="$(cd "$(git rev-parse --git-common-dir)/.." && pwd)" && cd "$ROOT" || exit 1
  TREE="$ROOT/out/verif/tree"; LOG="$ROOT/out/studio/tests-longs.log"; STATE="$ROOT/out/studio/tests-longs"
  local list=0 measures=0 again=0 most=0 pattern="" arg
  for arg in "$@"; do
    case "$arg" in
      --liste) list=1 ;; --mesures) measures=1 ;; --rejouer) again=1 ;; --morceaux=*) most="${arg#*=}" ;;
      -*) echo "TESTS-LONGS: FAIL (option inconnue : $arg)"; exit 1 ;;
      *) pattern="$pattern${pattern:+|}$arg" ;;
    esac
  done
  mkdir -p "$STATE"; touch "$LOG"
  if ! mkdir "$STATE/lock" 2>/dev/null; then
    kill -0 "$(cat "$STATE/lock/pid" 2>/dev/null)" 2>/dev/null && { echo "TESTS-LONGS: PARTIAL (déjà en cours)"; exit 3; }
  fi
  echo "$$" >"$STATE/lock/pid"
  WORK="$STATE/work"; rm -rf "$WORK"; mkdir -p "$WORK"; : >"$WORK/played"; CHILD=""; SAID=""; _stop=""
  . scripts/rust-token.sh
  export RUST_VERDICT=TESTS-LONGS
  trap finish EXIT; trap 'exit 130' INT TERM

  [ -e "$TREE/.git" ] || { verdict "PARTIAL (aucun arbre de ronde : out/verif/tree)"; exit 3; }
  SHA="$(git -C "$TREE" rev-parse --short HEAD)"
  blocked && { verdict "PARTIAL (rien lancé sur $SHA : $_stop)"; exit 3; }
  [ -z "$(git -C "$TREE" status --porcelain --untracked-files=no -- crates Cargo.toml Cargo.lock)" ] ||
    { verdict "PARTIAL (l'arbre de la ronde a des changements non commités)"; exit 3; }
  echo "tests-longs : commit $SHA ($(git log -1 --format=%s "$SHA"))"
  if ! built; then
    build; arg=$?
    [ "$arg" -eq 0 ] || { [ "$arg" -eq 1 ] && { verdict "FAIL ($_stop, commit $SHA)"; exit 1; }; verdict "PARTIAL ($_stop, commit $SHA)"; exit 3; }
  fi
  find_tests; same_code
  FROM=0; [ "$again" = 1 ] && FROM="$(wc -l <"$LOG")"
  local kind=preuve; [ "$measures" = 1 ] && kind='preuve|mesure'
  # Ce que ce lancement doit prouver.
  awk -F '\t' -v kind="^($kind)$" -v pattern="$pattern" '$5 ~ kind && (pattern == "" || $4 ~ pattern)' "$WORK/tests" >"$WORK/wanted"
  local skipped; skipped="$(awk -F '\t' '$5 == "mesure"' "$WORK/tests" | wc -l)"
  [ -s "$WORK/wanted" ] || { verdict "FAIL (aucun test trouvé sur $SHA)"; exit 1; }
  if [ "$list" = 1 ]; then
    read_state
    sort -t$'\t' -k7,7r -k1,1n "$WORK/state" | awk -F '\t' '{ printf "  %-6s %5s s  %-10s %-24s %s (%s)\n", $7, $1, $2, $3, $6, $8 }'
    SAID=1; echo "TESTS-LONGS: LISTE ($(grep -c . "$WORK/wanted") à prouver, $skipped mesures, commit $SHA)"; exit 0
  fi
  mv "$WORK/wanted" "$WORK/tests"

  local passes=0 est status short folder program name rest sum alone minutes chunk_end picked before picked_names
  while true; do
    read_state
    # Reste à jouer : ni réussi, ni trop long, ni déjà joué (échec) pendant ce lancement. La faune d'abord, puis du plus court au plus long.
    awk -F '\t' -v OFS='\t' -v played="$WORK/played" 'BEGIN { while ((getline k < played) > 0) p[k] = 1 }
      $2 != "PASS" && $2 != "TROP LONG" && !(($3 "\t" $6) in p) { print ($6 == "real_maps_ten_seeds" ? 0 : 1), $0 }' "$WORK/state" |
      sort -t$'\t' -k1,1n -k2,2n -k4,4 -k7,7 | cut -f 2- >"$WORK/todo"
    [ -s "$WORK/todo" ] || break
    [ "$most" -gt 0 ] && [ "$passes" -ge "$most" ] && { _stop="arrêt demandé après $most morceaux"; break; }

    # Un morceau : des tests jusqu'à CHUNK moins une marge, ou un seul s'il est plus long que ça.
    sum=0; alone=0; : >"$WORK/chunk"
    while IFS=$'\t' read -r est status short folder program name rest; do
      if [ "$sum" -eq 0 ] && [ "$est" -gt $((CHUNK * 9 / 10)) ]; then alone=1; fi
      [ "$sum" -gt 0 ] && [ $((sum + est)) -gt $((CHUNK * 8 / 10)) ] && break
      printf '%s\t%s\t%s\t%s\n' "$short" "$folder" "$program" "$name" >>"$WORK/chunk"
      sum=$((sum + (est > 0 ? est : 1)))
      [ "$alone" = 1 ] && break
    done <"$WORK/todo"
    minutes=$(((sum + 59) / 60)); [ "$alone" = 1 ] || minutes=5
    picked="$(head -n 1 "$WORK/chunk" | cut -f 4)"; [ "$(wc -l <"$WORK/chunk")" -gt 1 ] && picked="$picked et $(($(wc -l <"$WORK/chunk") - 1)) autres"
    echo "morceau $((passes + 1)) : $picked, $sum s prévues$([ "$alone" = 1 ] && echo ", seul, coupé à $LIMIT s")"
    RUST_MINUTES="$minutes" rust_token_take "dir-technique tests-longs : $picked"
    passes=$((passes + 1))
    if blocked || moved; then _stop="${_stop:-arbre de la ronde passé à un autre commit}"; rust_token_release; break; fi
    before="$(wc -l <"$LOG")"
    chunk_end=$((SECONDS + (alone == 1 ? LIMIT : CHUNK)))
    while IFS=$'\t' read -r -u 3 short folder program; do
      mapfile -t picked_names < <(awk -F '\t' -v p="$program" '$3 == p { print $4 }' "$WORK/chunk")
      play "$short" "$folder" "$program" "${picked_names[@]}" || break
    done 3< <(cut -f 1-3 "$WORK/chunk" | awk '!seen[$0]++')
    rust_token_release
    # Un échec n'est pas rejoué dans le même lancement ; un test coupé, si.
    tail -n +$((before + 1)) "$LOG" | awk -F '\t' '$3 == "FAIL" { print $5 "\t" $6 }' >>"$WORK/played"
    blocked && break
  done

  read_state
  local total pass fail long left text
  total="$(wc -l <"$WORK/state")"
  pass="$(awk -F '\t' '$2 == "PASS"' "$WORK/state" | wc -l)"
  fail="$(awk -F '\t' '$2 == "FAIL" { printf "%s%s", s, $6; s = ", " }' "$WORK/state")"
  long="$(awk -F '\t' -v c="$CHUNK" '$1 > c { printf "%s%s %s s%s", s, $6, $1, ($2 == "TROP LONG" ? " (coupé)" : ""); s = ", " }' "$WORK/state")"
  left="$(awk -F '\t' '$2 != "PASS" && $2 != "FAIL" { printf "%s%s", s, $6; s = ", " }' "$WORK/state")"
  text="$pass sur $total, commit $SHA, $skipped mesures listées$([ "$measures" = 1 ] && echo " et jouées")${long:+ ; plus de 5 min : $long}${fail:+ ; en échec : $fail}${left:+ ; pas prouvés : $left}${_stop:+ ; arrêt : $_stop}"
  if [ -n "$fail" ]; then verdict "FAIL ($text)"; exit 1; fi
  if [ -n "$left" ]; then verdict "PARTIAL ($text)"; exit 3; fi
  verdict "PASS ($text)"; exit 0
}
main "$@"
