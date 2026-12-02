#!/bin/bash
cd "$(dirname "$0")/.."
INIT=$(ls -d runs/2*ash1v2-kl02-s1/)model.pt; BCA=$(ls -d runs/2*bc1v2-ash-s1/)model.pt
C="--preset 1v1 --agent-hero ash --init $INIT --ref $BCA --minutes 120 --anneal 0 --max-minutes 30 --min-type-entropy 0.01 --eval-every 1e7 --eval-every-games 50 --eval-games 200 --threads 3 --tag ash1-par"
nohup .venv/bin/python train_ppo.py $C --name parA-kl01 --kl-ref 0.1 --lr 1e-4 --ent 0.003 > runs/parA.log 2>&1 &
nohup .venv/bin/python train_ppo.py $C --name parB-kl005-lr2e4 --kl-ref 0.05 --lr 2e-4 --ent 0.003 > runs/parB.log 2>&1 &
nohup .venv/bin/python train_ppo.py $C --name parC-kl01-ent01 --kl-ref 0.1 --lr 1e-4 --ent 0.01 > runs/parC.log 2>&1 &
