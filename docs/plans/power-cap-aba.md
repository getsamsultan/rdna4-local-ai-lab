# Plan: tighten the rig (power cap, heat, links, cost)

Four checks taken from mining practice, applied to the 2× R9700 rig. Each one is measured before anything is changed for good.

## 1. Power cap A-B-A

Generation mostly waits on memory, so a lower power cap should cost generation little and prompt reading more. That is the claim to test, not to assume.

**Run:**
```bash
cd ~/rdna4-local-ai-lab/bench-kit/scripts
./stop-services.sh            # or: docker stop lab-llm lemon
./power-cap-aba.sh <model.gguf>                         # stock, 270, 240, 210, 180 W, stock
CAPS="250 220" ./power-cap-aba.sh <model.gguf>          # a narrower sweep once the curve is known
./restore-services.sh
```
Use a model that fits both cards and that has a baseline already, so the stock numbers can be checked against earlier data. The script restores the stock cap when it exits, and the cap resets on reboot anyway.

**Guesses (write these before the first run):**

| Cap | pp speed vs stock | tg speed vs stock | GPU watts vs stock | Peak memory temp |
|---|---|---|---|---|
| 270 W | | | | |
| 240 W | | | | |
| 210 W | | | | |
| 180 W | | | | |

**Read the result like this:**
- Stock drift over 2% between the first and last run means the run is too noisy to read the caps. Rerun before deciding anything.
- Pick the lowest cap where generation loses under 3% and prompt reading under 10%. That is the daily cap.
- The script measures GPU watts from the driver. Check the chosen cap once against the wall meter (Finding 03 method), because the wall number is the one that goes into cost.

**Make it stick (after the decision):** a small systemd unit that writes the chosen cap to `power1_cap` for each card at boot. Not before, because a cap that is always on hides itself in every later benchmark. Record the cap in `provenance.sh` output when it is in force.

**Later, not now:** a true undervolt (voltage offset through `pp_od_clk_voltage`) needs the `amdgpu.ppfeaturemask` kernel parameter. Do it only after the cap curve is known, one change at a time.

## 2. Heat

`gpu-logger.sh` records edge temperature only. `power-cap-aba.sh` adds junction and memory temperature (hwmon `temp2` and `temp3`). The number that matters for card life is memory temperature under a long run, not uptime. Watch for memory sitting within about 10 °C of its throttle point during sustained generation. Earlier runs logged junction at 53 to 55 °C on three cards, so two cards with more space between them should do better. Measure rather than assume.

## 3. Links (the miner's riser lesson)

Finding 01 measured the chipset slot at −12% generation. With two cards, both should be on CPU lanes. Check the links under load:
```bash
sudo lspci -vv | grep -E "^[0-9a-f]{2}:.*(VGA|Display)|LnkSta:"
```
Expect each R9700 at its full width and speed. `bench.env` still lists three upstream ports in `UPSTREAM_PORTS`: update it to the two that remain.

## 4. Cost

Finding 03 has the cost per million tokens at A$0.3214/kWh for three cards. After the cap is chosen, rerun the wall-meter numbers for two cards at the cap and update the workbook. Also check idle: the serving stack added about 37 W with nothing loaded, which over a year at 24/7 is about A$104 for nothing.
