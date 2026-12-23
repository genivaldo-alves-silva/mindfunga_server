#!/bin/bash
set -eu
r=$OMPI_COMM_WORLD_LOCAL_RANK
IFS=, read -ra placas <<< "$PLACAS"
if (( NG > 0 )); then
 export CUDA_VISIBLE_DEVICES="${placas[r%NG]}"
else
 export CUDA_VISIBLE_DEVICES=""
fi
echo "$r $$ $CUDA_VISIBLE_DEVICES" > mapa.$r
exec "$MB" "$1"
