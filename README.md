<p align="center"><img src="docs/icon.png" width="128" alt="SplashBar icon"></p>

# SplashBar

**[繁體中文](#繁體中文) · [English](#english)**

A macOS menu bar app that runs the [Splash](https://github.com/incoai/splash) local LLM server as a background service, and shows unified memory usage at a glance.

> SplashBar is an unofficial community tool and is not affiliated with inco.ai or the Splash project.

![menu bar](docs/menubar.png)

---

## 繁體中文

SplashBar 是 macOS 狀態列小程式，把 [Splash](https://github.com/incoai/splash) 本機 LLM 伺服器註冊成背景服務（LaunchAgent），讓你用滑鼠就能開關、切換啟動參數，同時監看統一記憶體。

### 為什麼做這個

Splash 設成背景服務後，每次開關都要打開終端機打 `launchctl` 指令，很麻煩。大模型又很吃記憶體，常常想順便看一下現在用了多少、Splash 有沒有在跑、模型載入好了沒。所以做了這個狀態列小程式：點一下就能開關 Splash，抬頭就能看到記憶體用量和 Splash 狀態。

### 功能

- **服務管理**：註冊、啟動、停止、套用設定、解除註冊，不必再寫 shell 腳本或 `launchctl` 指令
- **狀態**：已停止／啟動中（模型載入中）／執行中（API 就緒），以及目前 Port 和 Splash 佔用的記憶體
- **SSD 快取**：面板顯示 Splash 快取佔用的磁碟空間，可一鍵清除
- **記憶體**：狀態列外圈是記憶體用量環（< 75% 綠、75–90% 橘、≥ 90% 紅），文字可切換顯示 % 或 GB；面板顯示已使用、聯動、已壓縮、macOS 記憶體壓力
- **Profile**：把一組啟動參數存成 profile，可載入、另存、匯入（JSON）、設為預設
- **防呆**：啟動時檢查 splash 執行檔是否存在；啟動前檢查 Port 是否被其他程式佔用
- **登入項目**：可選擇登入時自動開啟 SplashBar、登入時自動啟動 Splash

### 需求

- Apple silicon（M3 或更新），macOS 26 以上（Splash 的需求）
- 編譯 SplashBar 需要 Xcode（Swift 6）

### 1. 安裝 Splash

用 [Homebrew](https://brew.sh) 安裝 Splash CLI：

```bash
brew install incoai/tap/splash
splash --version
```

預設安裝在 `/opt/homebrew/bin/splash`，SplashBar 也預設用這個路徑。

### 2. 下載模型

**方法 A：讓 Splash 自動下載（最簡單）**

`--model` 指定 Hugging Face 上的模型，冒號後面是 GGUF 量化版本。第一次啟動會自動下載模型和對應的 DFlash2 draft，之後重複使用：

```bash
splash serve --model unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_M
```

看到 `Ready` 後打開 <http://127.0.0.1:8000> 就能聊天。確認沒問題後按 Ctrl+C 停掉，改由 SplashBar 管理。支援的模型見 [Splash 的 Models 說明](https://github.com/incoai/splash#models)。

**方法 B：自己下載到本機資料夾（離線使用、自訂量化版）**

用 Hugging Face CLI（`pip install -U huggingface_hub`，指令是 `hf`）只下載需要的量化檔。以 [Qwen4-35B-A3B Heretic](https://huggingface.co/synthetic0x/Qwen4-35B-A3B-Heretic-GGUF) 的 Q8_0（約 59 GB）為例：

```bash
hf download synthetic0x/Qwen4-35B-A3B-Heretic-GGUF \
  --include "Qwen4-35B-A3B-Heretic-Q8_0.gguf" \
  --local-dir ~/models/Qwen4-35B-A3B-Heretic-GGUF
```

然後在 profile 裡用 `--model-dir` 指向下載的 `.gguf` 檔，`--model` 則是 API 回報的名稱：

```
serve
--model local/qwen4-heretic
--model-dir $HOME/models/Qwen4-35B-A3B-Heretic-GGUF/Qwen4-35B-A3B-Heretic-Q8_0.gguf
```

同一個 repo 還有 Q6_K、Q4_K_M 等較小的版本，把 `--include` 和 `--model-dir` 的檔名換掉即可。

要視覺功能就再加 `--mmproj <mmproj 檔案>`；不寫 `--draft-model` 時，Splash 會用 Hub 快取裡該模型家族的 draft。詳見 [local model files](https://github.com/incoai/splash/blob/main/docs/models.md#local-model-files)。

> 模型很大（數 GB 到上百 GB），下載前請確認 SSD 空間。

### 3. 安裝 SplashBar

**方法 A：下載編譯好的版本**

1. 到 [Releases](../../releases/latest) 下載 `SplashBar-x.y.zip`，解壓縮後把 `SplashBar.app` 拖到「應用程式」
2. 這個版本沒有經過 Apple 公證，第一次打開會被 macOS 擋下。請到「系統設定 › 隱私權與安全性」，往下找到 SplashBar，按「強制打開」；或在終端機執行：

   ```bash
   xattr -dr com.apple.quarantine /Applications/SplashBar.app
   ```

編譯好的版本只支援 Apple silicon（arm64），App 本身最低 macOS 15，但 Splash 需要 macOS 26，所以實際上要 macOS 26 以上。除了 Splash 以外不需要安裝其他套件。

**方法 B：自己編譯**

```bash
git clone https://github.com/<owner>/SplashBar.git
cd SplashBar
./build.sh        # 編譯並安裝到 /Applications/SplashBar.app
open /Applications/SplashBar.app
```

`./build.sh --no-install` 只編譯到 `build/`，不安裝。

### 4. 使用方法

**第一次設定**

1. 打開 SplashBar，狀態列會出現水滴圖示，點它打開面板
2. 按「服務設定…」，在 Profile 選一個按「載入」（第一次啟動會自動建立範例 profile；`examples/profiles/` 的範例可以用「匯入 profile…」載入），或直接編輯執行檔、Port、參數
3. 按「儲存並註冊」，SplashBar 會把 Splash 註冊成背景服務
4. 回到面板打開 Splash 右邊的開關，就會開始啟動。水滴變成黃色空心代表模型載入中，變成青色實心就可以用了

**日常使用**

- 開關 Splash：點狀態列圖示，切換面板最上面的開關
- 換模型：在面板的 profile 下拉選單選另一個，按「切換」。SplashBar 會先停止目前的 Splash、等記憶體釋放，再用新的 profile 啟動；Splash 沒在跑時按鈕是「啟動」
- 改參數：「服務設定…」→ 載入 profile 或修改參數 →「儲存並套用」，正在執行的 Splash 會自動重新啟動
- 看 Splash 輸出：面板的「開啟 Log」。Log 每天封存到 `~/Library/Logs/SplashBar/` 並清空（超過 20 MB 時提前），封存超過 7 天自動刪除

### 畫面說明

**狀態列**

![狀態列](docs/menubar.png)

水滴是 Splash 狀態，外圈是記憶體使用率，右邊文字是使用率（可在面板切換成已用 GB）。顏色意思見下方「圖示說明」。

**面板**（點狀態列圖示）

<img src="docs/panel.png" width="300" alt="面板">

| 區塊 | 說明 |
| --- | --- |
| Splash 列 | 狀態燈與文字（已停止／啟動中／執行中），右邊開關啟動或停止 Splash |
| Profile 選單 | 列出所有 profile，目前設定標「（使用中）」；選一個按「切換」（執行中會先確認，因為進行中的請求會中斷）或「啟動」 |
| 模型 | 執行中顯示 API 回報的模型名稱；停止時顯示設定裡的名稱 |
| Port、Splash 佔用 | 目前的 port，以及 Splash 所有程序加起來佔用的記憶體 |
| SSD 快取 | Splash 快取（`--persistent-cache`）佔用的磁碟空間；「清除」會清空快取，Splash 執行中時會先確認，然後停止、清除、重新啟動 |
| 統一記憶體 | 整台 Mac 的已使用量、聯動（被鎖定，主要是 GPU 用的模型權重）、已壓縮，以及 macOS 判斷的記憶體壓力 |
| 狀態列顯示 | 狀態列文字顯示百分比或 GB |
| 登入時自動開啟 | 登入 macOS 時自動開 SplashBar |
| 按鈕 | 服務設定…、開啟 Log、結束 SplashBar（不會停止 Splash） |

需要處理的事會以橘色或紅色顯示在面板上，例如「服務設定已變更」（按「套用設定」）、找不到 splash 執行檔、port 被其他程式佔用。

**服務設定視窗**

<img src="docs/settings.png" width="640" alt="服務設定">

| 區塊 | 說明 |
| --- | --- |
| Profile | 選擇 profile 後可「載入」到下面的欄位、「設為預設」、「刪除」；「另存為 profile…」把目前欄位存成新 profile；「匯入 profile…」載入 JSON 檔 |
| 執行檔 | splash 的路徑，找不到時欄位下方會顯示紅字 |
| Port | Splash API 的 port（預設 8000） |
| 參數 | `splash` 後面的參數，一行一個 flag，可用 `$HOME` 或 `~` |
| 登入時自動啟動 Splash | 登入 macOS 時直接啟動 Splash（RunAtLoad） |
| 按鈕 | 「儲存」只存設定；「儲存並套用」會重新註冊服務並重啟 Splash；「解除註冊…」停止並移除服務 |

### 範例：MacBook Pro M5 Max 128 GB 的 profile

`examples/profiles/MacBook Pro M5 Max 128G.json` 是作者在 MacBook Pro M5 Max（128 GB 統一記憶體）上實際使用的設定，跑本機的 Qwen4-35B-A3B（Heretic 微調版，Q8_0 GGUF）加上視覺與 DFlash2 draft。

使用前要先把這三樣檔案放到 `~/models`（路徑可在設定視窗修改）：

| 參數 | 檔案 |
| --- | --- |
| `--model-dir` | `~/models/Qwen4-35B-A3B-Heretic-GGUF/Qwen4-35B-A3B-Heretic-Q8_0.gguf` |
| `--mmproj` | `~/models/Qwen4-35B-A3B-Heretic-GGUF/mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf`（視覺） |
| `--draft-model` | `~/models/Qwen4-35B-A3B-Dflash2`（DFlash2 draft 資料夾） |

下載指令：

```bash
# 模型 Q8_0（59.4 GB）
hf download synthetic0x/Qwen4-35B-A3B-Heretic-GGUF \
  --include "Qwen4-35B-A3B-Heretic-Q8_0.gguf" \
  --local-dir ~/models/Qwen4-35B-A3B-Heretic-GGUF

# 視覺 mmproj BF16（903 MB）
hf download hf://synthetic0x/Qwen4-35B-A3B-Heretic-GGUF/mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf \
  --local-dir ~/models/Qwen4-35B-A3B-Heretic-GGUF

# DFlash2 draft（790 MB）
hf download RadixArk/Qwen4-35B-A3B-Dflash2 --local-dir ~/models/Qwen4-35B-A3B-Dflash2
```

三個合計約 61 GB。mmproj 要放在跟模型同一個資料夾，才會對上 profile 裡 `--mmproj` 的路徑。

模型來源：[synthetic0x/Qwen4-35B-A3B-Heretic-GGUF](https://huggingface.co/synthetic0x/Qwen4-35B-A3B-Heretic-GGUF)、[RadixArk/Qwen4-35B-A3B-Dflash2](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2)。記憶體較少可改用同一個 repo 的 Q6_K 或 Q4_K_M，並修改 `--model-dir` 的檔名。

參數說明：

| 參數 | 作用 |
| --- | --- |
| `--model local/qwen4-heretic` | 使用本機檔案，這是 API 的模型 ID |
| `--served-model-name qwen4-heretic` + `--announce-served-name` | API 對外回報的模型名稱改成 `qwen4-heretic` |
| `--max-memory 48G` | Metal 記憶體上限 48 GB，留空間給其他程式 |
| `--ple-memory 2G` | Qwen4 的 PLE 表只在 RAM 快取 2 GB，其餘從 SSD 讀 |
| `--max-cache-disk 64G` + `--persistent-cache` | SSD prefix cache 最多 64 GB，重啟後保留 |
| `--max-context 500000` | 上下文上限 50 萬 tokens |
| `--kv-format bf16` | KV cache 用 BF16（比預設 INT8 精確，較吃記憶體） |
| `--cached-states exact` | 快取的遞迴狀態不量化，還原結果完全一致 |
| `--default-reasoning-effort low` | 請求沒指定時，思考強度預設 low |
| `--thinking-token-budget 4096` | 思考最多 4096 tokens |

在這台機器上，模型載入時 Splash 約佔 41 GB：Q8_0 檔案 59 GB 裡，約 20 GB 的 PLE 表留在 SSD 串流讀取（`--ple-memory 2G` 只在 RAM 放 2 GB 快取），其餘權重與快取才放進記憶體。閒置 10 分鐘沒有請求時 Splash 會釋放權重，只剩約 5 GB，下一個請求進來約 4 秒重新載入。記憶體較小的 Mac 請調低 `--max-memory`、`--max-context`，或改用 Q4 量化版。用「匯入 profile…」選這個檔案即可載入。

> 備註：部分設定參考自 AI Agent 研究所〈[Qwen 4 無審查模型 Mac 實測](https://lifecheatslab.com/qwen4-35b-uncensored-mac-local-test/)〉。

### 圖示說明

| 圖示 | 意思 |
| --- | --- |
| 青色實心水滴 | Splash 執行中，API 就緒 |
| 黃色空心水滴 | Splash 啟動中，模型載入中 |
| 灰色空心水滴 | Splash 已停止 |
| 外圈綠／橘／紅 | 記憶體使用率 < 75% ／ 75–90% ／ ≥ 90% |

### 檔案位置

| 項目 | 路徑 |
| --- | --- |
| 目前設定 | `~/Library/Application Support/SplashBar/config.json` |
| Profile | `~/Library/Application Support/SplashBar/Profiles/*.json` |
| LaunchAgent | `~/Library/LaunchAgents/local.splash.plist`（label `local.splash`） |
| Splash log | `~/Library/Logs/splash.out.log`、`splash.err.log` |
| 封存的 log | `~/Library/Logs/SplashBar/`（保留 7 天） |

### 解除安裝

在「服務設定…」按「解除註冊…」，關掉「登入時自動開啟」，再刪除 `/Applications/SplashBar.app` 和 `~/Library/Application Support/SplashBar`。

---

## English

### Why

With Splash running as a background service, every start or stop meant opening a terminal and typing `launchctl` commands. Large models also eat memory, so I kept wanting to check how much is in use, whether Splash is running and whether the model has finished loading. SplashBar puts all of that in the menu bar: one click to switch Splash on or off, and memory and Splash status always in view.

### Features

- **Service management** – register, start, stop, apply settings and unregister Splash as a LaunchAgent, no shell scripts or `launchctl` needed
- **Status** – stopped / starting (model loading) / running (API ready), current port and Splash's memory footprint
- **SSD cache** – the panel shows how much disk Splash's cache uses, with one-click clear
- **Memory** – a ring in the menu bar shows unified memory usage (green < 75%, orange 75–90%, red ≥ 90%), with % or GB text; the panel shows used, wired, compressed and macOS memory pressure
- **Profiles** – save sets of launch arguments, load, import (JSON) and pick a default
- **Safety checks** – verifies the `splash` executable on launch and that the port is free before starting
- **Login items** – optionally open SplashBar and/or start Splash at login

### Requirements

- Apple silicon (M3 or newer) on macOS 26 or later (Splash's requirement)
- Xcode (Swift 6) to build SplashBar

### 1. Install Splash

```bash
brew install incoai/tap/splash
```

### 2. Get a model

**Option A – let Splash download it.** Pass a Hugging Face repo with a GGUF variant after `:`. The first run downloads the model and its matching DFlash2 draft:

```bash
splash serve --model unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_M
```

Open <http://127.0.0.1:8000> once it prints `Ready`, then stop it with Ctrl+C and let SplashBar take over. See the [supported models](https://github.com/incoai/splash#models).

**Option B – download files yourself** (offline use, custom quantizations) with the Hugging Face CLI (`pip install -U huggingface_hub`):

Example with the [Qwen4-35B-A3B Heretic](https://huggingface.co/synthetic0x/Qwen4-35B-A3B-Heretic-GGUF) Q8_0 GGUF (about 59 GB):

```bash
hf download synthetic0x/Qwen4-35B-A3B-Heretic-GGUF \
  --include "Qwen4-35B-A3B-Heretic-Q8_0.gguf" \
  --local-dir ~/models/Qwen4-35B-A3B-Heretic-GGUF
```

Then point a profile at the `.gguf` file with `--model-dir`; `--model` becomes the name the API reports:

```
serve
--model local/qwen4-heretic
--model-dir $HOME/models/Qwen4-35B-A3B-Heretic-GGUF/Qwen4-35B-A3B-Heretic-Q8_0.gguf
```

The same repo also has smaller quantizations such as Q6_K and Q4_K_M. See [local model files](https://github.com/incoai/splash/blob/main/docs/models.md#local-model-files).

### 3. Install SplashBar

**Option A – download a release.** Get `SplashBar-x.y.zip` from [Releases](../../releases/latest), unzip and move `SplashBar.app` to Applications. The build is not notarized, so macOS blocks the first launch: open **System Settings › Privacy & Security** and click **Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/SplashBar.app`. The release is Apple silicon (arm64) only; the app needs macOS 15+, and Splash itself needs macOS 26+. Nothing else besides Splash needs to be installed.

**Option B – build from source:**

```bash
git clone https://github.com/<owner>/SplashBar.git
cd SplashBar
./build.sh        # builds and installs /Applications/SplashBar.app
open /Applications/SplashBar.app
```

### 4. Use it

The UI is in Traditional Chinese; English names are given in brackets below.

**First run**

1. Open SplashBar and click the drop icon in the menu bar to open the panel
2. Click **服務設定… (Service settings)**, pick a profile and click **載入 (Load)** (an example profile is created on first launch; import the ones in `examples/profiles/` with **匯入 profile… (Import profile)**), or edit the executable, port and arguments directly
3. Click **儲存並註冊 (Save & register)** to register Splash as a background service
4. Turn on the switch next to Splash in the panel. The drop turns hollow yellow while the model loads and solid teal when it's ready

**Day to day**

- Start or stop Splash with the switch at the top of the panel
- To change model: pick another profile in the panel's drop-down and click **切換 (Switch)**. SplashBar stops the current Splash, waits for its memory to be freed, then starts the new profile (the button reads **啟動 (Start)** when Splash isn't running)
- To change flags: Service settings → load a profile or edit → **儲存並套用 (Save & apply)**; a running Splash restarts automatically
- **開啟 Log (Open log)** shows Splash's output. Logs are archived daily to `~/Library/Logs/SplashBar/` and emptied (earlier if over 20 MB); archives older than 7 days are deleted

### Screens

**Menu bar** – the drop shows Splash's state, the ring shows memory usage, and the text shows usage in % or GB.

![menu bar](docs/menubar.png)

**Panel**

<img src="docs/panel.png" width="300" alt="panel">

- **Splash row** – status light and text (stopped / starting / running) and the on/off switch
- **Profile drop-down** – all profiles, the current one marked **（使用中）(in use)**; pick one and click **切換 (Switch)** (asks first while running, since requests in progress are cut off) or **啟動 (Start)**
- **模型 (Model)** – the model name reported by the API while running, or from your settings when stopped
- **Port, Splash 占用 (Splash memory)** – the port, and memory used by all Splash processes
- **SSD 快取 (SSD cache)** – disk used by Splash's cache (`--persistent-cache`); **清除 (Clear)** empties it, and while Splash is running it asks first, then stops Splash, clears and starts it again
- **統一記憶體 (Unified memory)** – used, wired (locked, mostly GPU model weights), compressed, and macOS memory pressure
- **狀態列顯示 (Menu bar shows)** – % or GB; **登入時自動開啟 (Open at login)** – launch SplashBar at login
- Buttons: Service settings, Open log, Quit SplashBar (Splash keeps running)

Things that need attention appear in orange or red: settings not yet applied (**套用設定 / Apply settings**), a missing `splash` executable, or a port used by another program.

**Service settings**

<img src="docs/settings.png" width="640" alt="service settings">

- **Profile** – load, set as default, delete, save the current fields as a profile, or import a JSON profile
- **執行檔 (Executable)**, **Port**, **參數 (Arguments)** – one flag per line, `$HOME` and `~` allowed
- **登入時自動啟動 Splash (Start Splash at login)** – RunAtLoad
- **儲存 (Save)** stores settings only; **儲存並套用 (Save & apply)** re-registers the service and restarts Splash; **解除註冊… (Unregister)** stops and removes the service

### Example: MacBook Pro M5 Max 128 GB profile

`examples/profiles/MacBook Pro M5 Max 128G.json` is the author's daily setup on a MacBook Pro M5 Max with 128 GB: a local Qwen4-35B-A3B (Heretic fine-tune, Q8_0 GGUF) with vision and a DFlash2 draft. Put these files under `~/models` first: `Qwen4-35B-A3B-Heretic-GGUF/Qwen4-35B-A3B-Heretic-Q8_0.gguf` (`--model-dir`), `Qwen4-35B-A3B-Heretic-GGUF/mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf` (`--mmproj`) and the `Qwen4-35B-A3B-Dflash2` folder (`--draft-model`). It caps Metal memory at 48 GB, keeps a 64 GB persistent SSD cache, allows 500K tokens of context, uses BF16 KV and exact cached states, and defaults to low reasoning effort with a 4096-token thinking budget. With the model loaded Splash uses about 41 GB (about 20 GB of the 59 GB Q8_0 file, the PLE table, streams from the SSD); after 10 idle minutes it releases the weights and drops to about 5 GB, reloading in about 4 s on the next request. On smaller Macs lower `--max-memory` and `--max-context`, or use a Q4 quantization.

```bash
# Model, Q8_0 (59.4 GB)
hf download synthetic0x/Qwen4-35B-A3B-Heretic-GGUF \
  --include "Qwen4-35B-A3B-Heretic-Q8_0.gguf" \
  --local-dir ~/models/Qwen4-35B-A3B-Heretic-GGUF

# Vision projector, mmproj BF16 (903 MB)
hf download hf://synthetic0x/Qwen4-35B-A3B-Heretic-GGUF/mmproj-Qwen4-35B-A3B-Heretic-BF16.gguf \
  --local-dir ~/models/Qwen4-35B-A3B-Heretic-GGUF

# DFlash2 draft (790 MB)
hf download RadixArk/Qwen4-35B-A3B-Dflash2 --local-dir ~/models/Qwen4-35B-A3B-Dflash2
```

About 61 GB in total. Keep the mmproj next to the model so it matches the profile's `--mmproj` path.

Sources: [synthetic0x/Qwen4-35B-A3B-Heretic-GGUF](https://huggingface.co/synthetic0x/Qwen4-35B-A3B-Heretic-GGUF), [RadixArk/Qwen4-35B-A3B-Dflash2](https://huggingface.co/RadixArk/Qwen4-35B-A3B-Dflash2). Some settings are based on [this Mac field test](https://lifecheatslab.com/qwen4-35b-uncensored-mac-local-test/) (Traditional Chinese) by AI Agent 研究所.

### Files

| What | Where |
| --- | --- |
| Current settings | `~/Library/Application Support/SplashBar/config.json` |
| Profiles | `~/Library/Application Support/SplashBar/Profiles/*.json` |
| LaunchAgent | `~/Library/LaunchAgents/local.splash.plist` (label `local.splash`) |
| Splash logs | `~/Library/Logs/splash.out.log`, `splash.err.log` |
| Archived logs | `~/Library/Logs/SplashBar/` (kept 7 days) |

## License

MIT – see [LICENSE](LICENSE). Splash itself is licensed under Apache-2.0 by its authors.
