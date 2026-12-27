#!/bin/bash
case ${1:-1} in
  1) echo "The error says there is no space, but df -h shows free space. What else can a disk run out of?";;
  2) echo "df has an option that counts files instead of space. Which folder holds most of the files?";;
  3) echo "Something is still creating files. Stop that first, or every slot you free will be used again.";;
  *) echo "There are 3 hints. Example: sudo lab hint 02 2";;
esac
