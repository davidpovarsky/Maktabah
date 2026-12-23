#!/bin/bash
# TRIAL ONLY: rebuild the host, then run it, in one queue turn.
S=/Users/m1/builds/maayanot-anytype-trial-20261223/scripts
uptime; $S/build-host.sh && $S/run-host.sh; uptime; echo ALLDONE
