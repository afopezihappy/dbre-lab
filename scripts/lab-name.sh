#!/bin/bash
# Prints the name of the lab in this folder. A second lab has its name in .lab/name.
cat "$(dirname "$0")/../.lab/name" 2> /dev/null || echo dbre-lab
