#!/usr/bin/env sh
# Compile the report with Docker (no local LaTeX needed): sh build.sh  ->  main.pdf
# On Overleaf, simply compile main.tex with pdfLaTeX.
cd "$(dirname "$0")"
docker build -q -t rapport-latex . >/dev/null
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W 2>/dev/null || pwd)":/doc -w /doc rapport-latex \
  sh -c "pdflatex -interaction=nonstopmode -halt-on-error main.tex >/dev/null; pdflatex -interaction=nonstopmode -halt-on-error main.tex | grep -E '^!|Output written'"
