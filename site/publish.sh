#!/bin/zsh
# Собирает сайт и кладёт готовые файлы в ветку gh-pages: её показывает GitHub Pages.
set -e
cd "${0:h}/.."
node site/make.mjs
for f in film-ru.mp4 film-en.mp4; do [[ -s build/site/$f ]] || { echo "нет build/site/$f"; exit 1; }; done
repo=$PWD; export GIT_DIR=$repo/.git GIT_INDEX_FILE=$repo/build/pages.index; rm -f $GIT_INDEX_FILE
cd build/site; git --work-tree=. add -A -f .; tree=$(git write-tree)
git fetch -q origin gh-pages 2>/dev/null && old=$(git rev-parse FETCH_HEAD) || old=
git push origin "$(git commit-tree $tree ${old:+-p $old} -m 'Publish site'):refs/heads/gh-pages"
rm -f $GIT_INDEX_FILE
