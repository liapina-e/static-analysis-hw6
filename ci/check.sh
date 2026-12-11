#!/usr/bin/env bash
name="$1"
shift

{
  echo "## $name"
  echo
  echo '```'
  echo "\$ $*"
} >> report.md

"$@" > out.txt 2>&1
code=$?

cat out.txt
{
  cat out.txt
  echo '```'
  echo
  echo "Код возврата: $code"
  echo
} >> report.md

exit $code