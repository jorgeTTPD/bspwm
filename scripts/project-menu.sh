#!/bin/bash
# Gestor de proyectos (Super+Q): recuerda el último proyecto, detecta el tipo
# y ofrece acciones de ejecutar / test / build / git.
set -u

ROOT="${PROJECT_ROOT:-$HOME/Proyectos}"
RASI="$HOME/.config/rofi/sysmenu.rasi"
TERM_CMD="${TERM_CMD:-st}"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/project-menu"
STATE="$STATE_DIR/current"
LOG="$STATE_DIR/last.log"

# Iconos Nerd Font (coherentes con la fuente de rofi: JetBrainsMono Nerd Font)
I_TERM=$'\uf120'
I_CODE=$'\uf121'
I_DIR=$'\uf07b'
I_RUN=$'\uf04b'
I_TEST=$'\uf0c3'
I_BUILD=$'\uf1b3'
I_COMPILE=$'\uf085'
I_CLEAN=$'\uf12d'
I_GIT=$'\uf1d3'
I_GH=$'\uf09b'
I_PULL=$'\uf019'
I_SWAP=$'\uf0ec'

pkill -9 -x rofi 2>/dev/null || true
sleep 0.2

[ -d "$ROOT" ] || { notify-send "Project Menu" "No such directory: $ROOT"; exit 1; }
mkdir -p "$STATE_DIR"

pick_project() {
    find "$ROOT" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -printf '%f\n' \
        | sort \
        | rofi -dmenu -i -p "Project" -theme "$RASI" \
            -theme-str 'mainbox {children: ["listview"];}' \
            -theme-str 'listview {lines: 14;}'
}

run_term() { # run_term <título> <comando>
    exec "$TERM_CMD" -t "$1" -e bash -c "$2"
}

project="$(cat "$STATE" 2>/dev/null || true)"
if [ -z "$project" ] || [ ! -d "$ROOT/$project" ]; then
    project="$(pick_project)"
    [ -z "$project" ] && exit 0
    printf '%s\n' "$project" > "$STATE"
fi

while :; do
    DIR="$ROOT/$project"
    options=(
        "$I_TERM  Terminal"
        "$I_CODE  Open in nvim"
        "$I_DIR  Open folder"
    )

    if [ -f "$DIR/pom.xml" ]; then
        options+=(
            "$I_RUN  Run app"
            "$I_TEST  Tests (mvn test)"
            "$I_BUILD  Build (mvn clean package)"
            "$I_COMPILE  Compile (mvn compile)"
            "$I_CLEAN  Clean (mvn clean)"
        )
    elif [ -f "$DIR/Cargo.toml" ]; then
        options+=(
            "$I_RUN  Run (cargo run)"
            "$I_TEST  Tests (cargo test)"
            "$I_BUILD  Build (cargo build --release)"
            "$I_COMPILE  Compile (cargo build)"
            "$I_CLEAN  Clean (cargo clean)"
        )
    elif [ -f "$DIR/package.json" ]; then
        pm="npm"
        [ -f "$DIR/pnpm-lock.yaml" ] && pm="pnpm"
        [ -f "$DIR/yarn.lock" ] && pm="yarn"
        options+=(
            "$I_RUN  Run ($pm run dev)"
            "$I_TEST  Tests ($pm test)"
            "$I_BUILD  Build ($pm run build)"
            "$I_PULL  Install ($pm install)"
        )
    elif [ -f "$DIR/pyproject.toml" ] || [ -f "$DIR/requirements.txt" ]; then
        if [ -f "$DIR/uv.lock" ]; then
            options+=("$I_RUN  Run (uv run)" "$I_TEST  Tests (uv run pytest)")
        else
            options+=("$I_RUN  Run (python)" "$I_TEST  Tests (pytest)")
        fi
    elif [ -f "$DIR/go.mod" ]; then
        options+=(
            "$I_RUN  Run (go run .)"
            "$I_TEST  Tests (go test ./...)"
            "$I_BUILD  Build (go build)"
        )
    elif [ -f "$DIR/Project.toml" ]; then
        options+=(
            "$I_RUN  Run (julia)"
            "$I_TEST  Tests (Pkg.test)"
        )
    elif [ -f "$DIR/Makefile" ]; then
        options+=(
            "$I_RUN  Run (make run)"
            "$I_TEST  Tests (make test)"
            "$I_BUILD  Build (make)"
        )
    fi

    options+=(
        "$I_GIT  Git commit"
        "$I_GH  Push to GitHub"
        "$I_PULL  Update main"
        "$I_SWAP  Change project"
    )

    action="$(printf '%s\n' "${options[@]}" | rofi -dmenu -i -p "$project" -theme "$RASI" \
        -theme-str 'mainbox {children: ["listview"];}' \
        -theme-str "listview {lines: ${#options[@]};}")"

    [ -z "$action" ] && exit 0

    case "$action" in
        *Terminal*)
            run_term "$project" "cd \"$DIR\" && exec bash"
            ;;
        *nvim*)
            run_term "$project — nvim" "cd \"$DIR\" && exec nvim ."
            ;;
        *"Open folder"*)
            xdg-open "$DIR" &
            exit 0
            ;;
        *"Run app"*)
            run_term "$project" "cd \"$DIR\" && java -cp target/classes Main"
            ;;
        *"Run (cargo run)"*)
            run_term "$project" "cd \"$DIR\" && cargo run"
            ;;
        *"Run (npm run dev)"*|*"Run (pnpm run dev)"*|*"Run (yarn run dev)"*)
            run_term "$project" "cd \"$DIR\" && $pm run dev"
            ;;
        *"Run (uv run)"*)
            run_term "$project" "cd \"$DIR\" && uv run ."
            ;;
        *"Run (python)"*)
            run_term "$project" "cd \"$DIR\" && python3 main.py 2>/dev/null || python3 ."
            ;;
        *"Run (go run .)"*)
            run_term "$project" "cd \"$DIR\" && go run ."
            ;;
        *"Run (julia)"*)
            run_term "$project" "cd \"$DIR\" && julia --project=."
            ;;
        *"Run (make run)"*)
            run_term "$project" "cd \"$DIR\" && make run"
            ;;
        *"Tests"*)
            case "$action" in
                *"mvn test"*) cmd="mvn test" ;;
                *"cargo test"*) cmd="cargo test" ;;
                *"pytest"*)
                    if [ -f "$DIR/uv.lock" ]; then cmd="uv run pytest"; else cmd="python3 -m pytest"; fi
                    ;;
                *"go test"*) cmd="go test ./..." ;;
                *"Pkg.test"*) cmd="julia --project=. -e 'using Pkg; Pkg.test()'" ;;
                *"make test"*) cmd="make test" ;;
                *) cmd="$pm test" ;;
            esac
            run_term "$project — Tests" "cd \"$DIR\" && $cmd 2>&1 | tee \"$LOG\"; echo '---'; tail -6 \"$LOG\"; echo; read -r _"
            ;;
        *"Build"*)
            case "$action" in
                *"mvn clean package"*) cmd="mvn clean package" ;;
                *"cargo build --release"*) cmd="cargo build --release" ;;
                *"go build"*) cmd="go build" ;;
                *"make"*) cmd="make" ;;
                *) cmd="$pm run build" ;;
            esac
            run_term "$project — Build" "cd \"$DIR\" && $cmd 2>&1 | tee \"$LOG\" | grep -E '(BUILD|ERROR|error|Compiling|Finished)' || true; echo '---'; tail -6 \"$LOG\"; echo; read -r _"
            ;;
        *"Compile"*)
            case "$action" in
                *"mvn compile"*) cmd="mvn -q compile" ;;
                *"cargo build"*) cmd="cargo build" ;;
                *) cmd="" ;;
            esac
            run_term "$project — Compile" "cd \"$DIR\" && $cmd 2>&1 | tee \"$LOG\"; echo '---'; tail -3 \"$LOG\"; echo; read -r _"
            ;;
        *"Clean"*)
            case "$action" in
                *"mvn clean"*) cmd="mvn -q clean" ;;
                *"cargo clean"*) cmd="cargo clean" ;;
                *) cmd="" ;;
            esac
            run_term "$project — Clean" "cd \"$DIR\" && $cmd; echo; read -r _"
            ;;
        *"Install"*)
            run_term "$project — Install" "cd \"$DIR\" && $pm install; echo; read -r _"
            ;;
        *"Git commit"*)
            msg="$(rofi -dmenu -theme "$RASI" -p "Commit" \
                -theme-str 'mainbox {children: ["inputbar"];}' \
                -theme-str 'entry {placeholder: "Commit message";}')"
            [ -z "$msg" ] && exit 0
            export PROJ="$DIR" MSG="$msg"
            run_term "$project — Commit" 'cd "$PROJ" && git add -A && git commit -m "$MSG"; echo; git log --oneline -3; echo; read -r _'
            ;;
        *"Push to GitHub"*)
            export PROJ="$DIR"
            run_term "$project — Push" 'cd "$PROJ" && git push -u origin HEAD; echo; git status -sb | head -3; echo; read -r _'
            ;;
        *"Update main"*)
            export PROJ="$DIR"
            run_term "$project — Pull main" 'cd "$PROJ" || exit 1; git fetch origin --prune; br="$(git rev-parse --abbrev-ref HEAD)"; if [ "$br" = "main" ]; then git pull --ff-only origin main; else echo "You are on branch $br, not main: nothing changed."; echo "Pending on origin/main:"; git log --oneline HEAD..origin/main | head -5; fi; echo; read -r _'
            ;;
        *"Change project"*)
            project="$(pick_project)"
            [ -z "$project" ] && exit 0
            printf '%s\n' "$project" > "$STATE"
            ;;
    esac
done
