#!/bin/sh
# Launcher for the dung project.
#
# This machine is a 32-bit Pentium Core 2 Duo with a GeForce 9400M and the
# nouveau driver. Godot's default Forward+ renderer needs Vulkan, which is
# unavailable here and segfaults under llvmpipe, so the project is pinned to
# the GL Compatibility renderer.
#
# Usage:
#   ./run.sh          run the game
#   ./run.sh editor   open the editor

set -e

GODOT="${GODOT:-$HOME/godot}"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -x "$GODOT" ]; then
	echo "Godot binary not found at $GODOT" >&2
	echo "Set GODOT=/path/to/godot and try again." >&2
	exit 1
fi

case "${1:-game}" in
	editor)
		exec "$GODOT" --editor --path "$PROJECT_DIR" --rendering-driver opengl3
		;;
	game)
		exec "$GODOT" --path "$PROJECT_DIR" --rendering-driver opengl3
		;;
	*)
		echo "Usage: $0 [game|editor]" >&2
		exit 1
		;;
esac
