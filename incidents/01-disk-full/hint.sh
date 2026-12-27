#!/bin/bash
case ${1:-1} in
  1) echo "Can the server still save anything? Check every disk, not only the main one.";;
  2) echo "Two commands measure space in different ways. Do they agree?";;
  3) echo "A deleted file can still use space while a program has it open. How could you list those files?";;
  *) echo "There are 3 hints. Example: sudo lab hint 01 2";;
esac
