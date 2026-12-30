# Shared by the scripts here: works from the project folder, with temporary files in .tmp and the Godot 4.8 editor.
# Where the editor is: the variable GODOT, or a path in the file .godot-path, or the command "godot".
mkdir -p .tmp; TEMP=$(cygpath -w "$PWD/.tmp" 2>/dev/null || echo "$PWD/.tmp"); export TEMP TMP="$TEMP" PYTHONIOENCODING=utf8
GD=${GODOT:-$(cat .godot-path 2>/dev/null || echo godot)}
