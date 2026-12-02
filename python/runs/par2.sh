#!/bin/bash
cd "$(dirname "$0")/.."
INIT=runs/20261201-154325-parB-kl005-lr2e4-s1/model.pt; BCA=$(ls -d runs/2*bc1v2-ash-s1/)model.pt
C="--preset 1v1 --agent-hero ash --init $INIT --minutes 120 --anneal 0 --max-minutes 30 --min-type-entropy 0.01 --eval-every 1e7 --eval-every-games 50 --eval-games 200 --threads 3 --ent 0.003 --tag ash1-par2"
nohup .venv/bin/python train_ppo.py $C --name parD-kl002 --ref $BCA --kl-ref 0.02 --lr 2e-4 > runs/parD.log 2>&1 &
nohup .venv/bin/python train_ppo.py $C --name parE-kl005-lr3e4 --ref $BCA --kl-ref 0.05 --lr 3e-4 > runs/parE.log 2>&1 &
nohup .venv/bin/python train_ppo.py $C --name parF-refB --ref $INIT --kl-ref 0.05 --lr 2e-4 > runs/parF.log 2>&1 &
