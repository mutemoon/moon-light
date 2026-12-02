#!/bin/bash
cd "$(dirname "$0")/.."
INIT=runs/20261201-175134-parF-refB-s1/model.pt
C="--agent-hero ash --init $INIT --ref $INIT --minutes 120 --anneal 0 --max-minutes 30 --min-type-entropy 0.01 --eval-every 1e7 --eval-every-games 50 --eval-games 200 --threads 3 --ent 0.003 --tag ash-par3"
nohup .venv/bin/python train_ppo.py $C --preset 1v1 --name parG-refF-kl005 --kl-ref 0.05 --lr 2e-4 > runs/parG.log 2>&1 &
nohup .venv/bin/python train_ppo.py $C --preset 1v1 --name parH-refF-kl002 --kl-ref 0.02 --lr 2e-4 > runs/parH.log 2>&1 &
nohup .venv/bin/python train_ppo.py $C --preset 5v5 --name parJ-5v5-fromF --kl-ref 0.05 --lr 2e-4 --vf-warmup 10 > runs/parJ.log 2>&1 &
