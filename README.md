# MultiControlFix

리얼텍 RTL8851B 블루투스 동글이 멈춰 **삼성 멀티 컨트롤**에서 휴대폰이 사라질 때, 이를 감지해 자동으로 복구하는 작은 Windows 프로그램입니다.

[English summary](#english)

> [!IMPORTANT]
> 비공식 도구이며 삼성전자, TP-Link, Realtek과 관계가 없습니다. **PC 한 대에서만 확인했습니다.** 이 프로그램은 동글의 결함을 고치는 것이 아니라, 멈춘 동글을 다시 살리는 우회 방법입니다. 멈춤 자체를 없앤 방법은 [드라이버 교체](#멈춤-자체를-없앤-방법-드라이버-교체)에 있습니다.

## 설치

1. [Releases](../../releases/latest)에서 `MultiControlFix-Setup.exe`를 받아 더블클릭합니다.
2. **설치**를 누릅니다.

설치하면 바로 감시를 시작하고, 로그인할 때마다 자동으로 켜집니다. 코드 서명이 없어 SmartScreen 경고가 나올 수 있습니다. 걱정되면 [직접 빌드](#직접-빌드)하세요.

**제거:** 설정 → 앱 → 설치된 앱에서 `MultiControlFix`를 제거합니다.

## 어떤 증상에 쓰나요

- 멀티 컨트롤에 휴대폰이 보이다가 사라지고, 재부팅하면 잠깐 되다가 다시 안 됩니다.
- **이벤트 뷰어 → Windows 로그 → 시스템**에 `BTHUSB` 이벤트 3이 있습니다.
- Bluetooth와 Wi-Fi를 **함께** 껐다 켜면 다시 됩니다.

## 원인

갤럭시 커넥트가 BLE 확장 광고를 보내기 시작하면 동글이 응답을 멈추고 휴대폰 신호도 받지 못합니다. 관찰한 대부분의 경우 Windows는 약 60초 뒤에야 오류를 기록했습니다. 드라이버와 펌웨어를 함께 바꾸자 멈추지 않았으므로 둘 중 하나의 결함으로 추정합니다. 어느 쪽인지는 나눠서 확인하지 않았습니다.

## 작동 방식

1. 갤럭시 커넥트 로그에서 광고 송신이 시작되는지 지켜봅니다.
2. 8초 동안 BLE 신호를 재서 하나도 들리지 않으면 멈춘 것으로 판단합니다.
3. Bluetooth와 Wi-Fi를 함께 껐다가 켭니다. 멈춘 동글은 꺼지는 데만 1분 가까이 걸릴 수 있습니다.

| 상황 | 동작 |
|---|---|
| 블루투스 이어폰을 쓰지 않음 | 바로 복구하고 짧은 알림 표시 (10분에 최대 한 번) |
| 블루투스 이어폰으로 소리를 듣거나 통화 중 | 알림을 한 번만 띄우고, 클릭할 때까지 기다림 |
| 15분 안에 3번 복구했는데 또 멈춤 | 알림 후 30분 동안 쉼 |

## 하드웨어 ID 설정 (선택)

TP-Link Archer TX10UB Nano는 리얼텍 칩을 TP-Link 번호로 표시해, 갤럭시 커넥트가 지원하지 않는 장치로 볼 수 있습니다. 설치 창에서 이 항목을 선택하면 장치의 `HardwareID` 목록 맨 앞에 리얼텍 번호를 추가합니다. 원래 값은 지우지 않습니다.

| 장치 | 추가하는 값 |
|---|---|
| USB Composite (`VID_3625&PID_010B`) | `USB\VID_0BDA&PID_B851` |
| Bluetooth (`…&MI_00`) | `USB\VID_0BDA&PID_B851&MI_00` |
| Wi-Fi (`…&MI_02`) | `USB\VID_0BDA&PID_B851&MI_02` |

- **이미 잘 인식된다면 필요 없습니다.** 시스템 레지스트리를 바꾸므로 관리자 권한을 묻습니다.
- Windows가 값을 되돌릴 수 있어, 부팅할 때와 동글이 켜질 때 SYSTEM 권한의 예약 작업이 다시 적용합니다.
- 제거할 때 원래대로 되돌릴지 묻습니다. `hardware-id.ps1 -Action Status`로 현재 상태를 볼 수 있습니다.

### ID를 수정한 방식

각 장치의 레지스트리 키 `HKLM\SYSTEM\CurrentControlSet\Enum\USB\<장치>\<인스턴스>`에서 `HardwareID`(REG_MULTI_SZ) 값의 **맨 앞에 한 줄을 추가**했습니다. 시험한 PC에 적용된 전체 값은 다음과 같습니다. 굵은 줄이 추가한 것입니다.

| 장치 | 적용된 `HardwareID` (위에서부터) |
|---|---|
| USB Composite Device | **`USB\VID_0BDA&PID_B851`**<br>`USB\VID_3625&PID_010B&REV_0000`<br>`USB\VID_3625&PID_010B` |
| Bluetooth | **`USB\VID_0BDA&PID_B851&MI_00`**<br>`USB\VID_3625&PID_010B&REV_0000&MI_00`<br>`USB\VID_3625&PID_010B&MI_00` |
| Wi-Fi | **`USB\VID_0BDA&PID_B851&MI_02`**<br>`USB\VID_3625&PID_010B&REV_0000&MI_02`<br>`USB\VID_3625&PID_010B&MI_02` |

- `CompatibleIDs`와 동글 자체의 USB 번호(`VID_3625&PID_010B`)는 바꾸지 않았습니다.
- 이 값은 평소 SYSTEM만 쓸 수 있어서, 예약 작업 `MultiControlFix HardwareId`가 대신 씁니다.
- Windows는 재부팅하거나 동글을 다시 꽂거나 장치를 다시 시작하면 값을 원래대로 되돌립니다. 작업이 장치를 다시 시작한 뒤에는 약 2초, 부팅한 뒤에는 약 45초 만에 다시 적용했습니다.

## 멈춤 자체를 없앤 방법: 드라이버 교체

같은 칩(RTL8851B)을 쓰는 **UGREEN CM845**의 블루투스 드라이버와 펌웨어로 바꾸자, 시험한 PC에서는 동글이 더 이상 멈추지 않았습니다. 동글은 그대로 쓰고 Windows 안의 파일 두 개만 바꿉니다.

| | TP-Link (원래) | UGREEN CM845 (바꾼 것) |
|---|---|---|
| 블루투스 드라이버 | 1.1071.2406.1700 (2024-06-21) | 2.1071.2412.2702 (2025-02-19) |
| 펌웨어 번호 (HCI / LMP) | `01A2` / `654C` | `01E7` / `2405` |
| 갤럭시 커넥트의 광고 시작 | 7번 | 2번 |
| 그중 동글이 멈춤 | **7번** | **0번** |

> [!WARNING]
> **제조사가 지원하지 않는 방법이며 PC 한 대에서 이틀 동안 확인한 결과입니다.** 잘못되면 블루투스가 꺼질 수 있으니 유선 키보드와 마우스를 준비하세요. UGREEN 드라이버는 저작권 때문에 이 저장소에 넣지 않았습니다.

### 바꾸는 파일

| 파일 | 내용 | 사용하는 것 |
|---|---|---|
| `C:\Windows\System32\drivers\RtkBtfilter.sys` | 드라이버 | UGREEN |
| `C:\Windows\rtl8851b_mp_chip_bt40_fw_asic_rom_patch_new` | 펌웨어 | UGREEN |
| `C:\Windows\PidVid_List` | 펌웨어를 올릴 장치 목록 | **TP-Link 그대로** |

- **일반 설치로는 유지되지 않습니다.** UGREEN 드라이버는 `USB\VID_0BDA&PID_B851&MI_00`만 지원합니다. 위의 ID 설정으로 설치는 되지만, 장치가 다시 시작될 때 Windows가 ID를 되돌리면서 TP-Link 드라이버를 다시 고릅니다. 그래서 TP-Link 드라이버가 설치된 상태에서 파일만 바꿉니다. 장치 관리자에는 계속 TP-Link로 나옵니다.
- **`PidVid_List`까지 바꾸면 안 됩니다.** UGREEN 목록에는 이 동글(`3625`/`010B`)이 없어 펌웨어가 올라가지 않고 블루투스가 꺼집니다.
- **동글은 전원이 들어와 있는 동안 이전 펌웨어를 유지합니다.** 바꾼 뒤에도 펌웨어 번호가 그대로면 뽑았다가 다시 꽂아야 합니다.

### 순서

1. [UGREEN 공식 페이지](https://www.support.ugreen.com/download-center/CM845)에서 CM845 드라이버를 받아, 그 안의 Windows 11용 블루투스 드라이버를 Windows 드라이버 저장소에 등록합니다. 시험할 때는 설치 프로그램을 실행하지 않고 드라이버 파일만 꺼내 관리자 터미널에서 등록했습니다. 설치 프로그램으로도 등록될 것으로 보이지만 확인하지 않았습니다.

   ```powershell
   pnputil /add-driver .\Rtkfilter.inf /install
   ```

2. PC를 다시 시작합니다. Windows가 TP-Link 드라이버로 돌아온 상태여야 합니다.
3. 이 저장소를 내려받아(**Code → Download ZIP**) 압축을 풀고, 그 폴더의 관리자 터미널에서 실행합니다.

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\driver-swap.ps1 -Action Apply
   ```

4. 안내가 나오면 동글을 뽑고 10초 뒤 같은 자리에 꽂습니다.

`-Action Status`는 지금 쓰는 파일과 펌웨어를 보여 주고, `-Action Restore`는 TP-Link 파일로 되돌립니다. 스크립트는 시험한 버전의 파일인지 SHA-256으로 확인하고, 블루투스가 켜지지 않으면 TP-Link 파일로 되돌립니다.

### 교체할 때 주의할 점

- **드라이버 저장소에서 UGREEN 드라이버를 지우지 마세요.** 바꾼 드라이버 파일의 서명을 확인하는 데 쓰입니다.
- Windows 업데이트나 TP-Link 드라이버 재설치로 파일이 되돌아갈 수 있습니다. 그러면 3번부터 다시 하세요.
- 자동 복구 프로그램은 함께 켜 두는 것을 권합니다.
- 시험한 PC의 블루투스 장치에는 BLE 확장 광고 설정(`Device Parameters\1a75888d-6e63-4978-b88e-b92747df5e8c`의 `LEExtendedAdvertisingOptIn`)이 `1`로 들어 있었습니다. TP-Link 드라이버의 설치 파일에는 이 설정이 없고 UGREEN 것에는 있습니다.
- 종료했다가 켠 뒤(빠른 시작)에도 유지됐습니다. **Windows의 "다시 시작" 뒤에도 유지되는지와 실제 동글에서 `Restore`가 되는지는 확인하지 못했습니다.**
- 실제 교체는 같은 순서로 동작하는 이전 스크립트로 했습니다. 이 저장소의 `driver-swap.ps1`은 모의 시험과 실제 PC에서의 `Status`만 확인했습니다.

## 확인한 환경과 시험 결과

| 항목 | 값 |
|---|---|
| 동글 | TP-Link Archer TX10UB Nano (RTL8851B, `USB\VID_3625&PID_010B`) |
| 메인보드 | ASRock B550M Pro RS (데스크톱) |
| 블루투스 드라이버 | TP-Link 1.1071.2406.1700, 이후 UGREEN CM845 2.1071.2412.2702로 교체 |
| Wi-Fi 드라이버 | TP-Link 5001.19.113.1 (바꾸지 않음) |
| Windows | 11 Home Insider Preview, 64비트, 빌드 26320 |
| 갤럭시 커넥트 / 멀티 컨트롤 | 4.6.1327.0 / 2.7.1300.0 |

- TP-Link 드라이버에서 실제 멈춤을 일곱 번 모두 알아챘습니다. 처음 두 번은 복구 순서 문제로 오류가 났고, 이를 고친 뒤로는 **다섯 번 모두 자동으로 복구했습니다.** 감지부터 복구까지 1분 남짓 걸렸습니다.
- UGREEN 드라이버로 바꾼 뒤에는 이틀 동안 멈춤이 없었습니다.
- 하드웨어 ID는 재부팅하거나 동글을 다시 꽂은 뒤 예약 작업이 실제 장치에 다시 적용하는 것을 확인했습니다. **원래대로 되돌리는 것은 임시 레지스트리 키에서만 시험했습니다.**
## 알아두실 점

- **복구할 때 PC의 모든 블루투스와 Wi-Fi가 끊깁니다.** 블루투스 키보드와 마우스도 포함됩니다.
- **Wi-Fi가 자동으로 다시 연결되지 않을 수 있습니다.** 유선 랜을 함께 쓰는 것을 권합니다.
- 휴대폰 통화를 PC로 받는 경우는 감지하지 못해, 그때 복구되면 통화가 끊길 수 있습니다.
- 주변에 블루투스 신호가 하나도 없으면 정상인 동글도 멈춘 것으로 보고 껐다 켤 수 있습니다.
- 갤럭시 커넥트가 업데이트되어 로그 형식이 바뀌면 빠른 감지가 안 될 수 있습니다. 그래도 `BTHUSB` 이벤트 3으로는 감지합니다.
- 네트워크로 아무것도 보내지 않습니다. 기록은 설치 폴더(`%LOCALAPPDATA%\MultiControlFix`)의 `log.txt`에만 남습니다.

## 직접 빌드

Windows에 들어 있는 C# 컴파일러만 있으면 됩니다. 설치파일은 `dist` 폴더에 만들어집니다.

```powershell
powershell -ExecutionPolicy Bypass -File .\build.ps1
powershell -ExecutionPolicy Bypass -File .\tests\simulate.ps1
powershell -ExecutionPolicy Bypass -File .\tests\hardware-id.ps1
powershell -ExecutionPolicy Bypass -File .\tests\driver-swap.ps1
```

시험은 모의로 돌리며 실제 무선과 장치 설정은 건드리지 않습니다.

## English

A small Windows utility that brings **Samsung Multi Control** back when a Realtek RTL8851B USB dongle hangs.

On the one PC tested, the dongle stopped responding when Galaxy Connect started BLE extended advertising. Windows usually logged `BTHUSB` event 3 about 60 seconds later. Turning Bluetooth and Wi-Fi off together and on again revived it.

The watcher follows the Galaxy Connect log, listens for BLE packets for 8 seconds, and resets both radios if it hears none. If Bluetooth audio is in use, it asks once and waits. It is a workaround; the driver swap below is what stopped the hangs.

- **Install:** run `MultiControlFix-Setup.exe` from the [latest release](../../releases/latest). It is not code-signed, so SmartScreen may warn.
- **Uninstall:** Settings → Apps → Installed apps.
- **Optional hardware ID setting:** adds the Realtek ID in front of the TP-Link dongle's `HardwareID` lists, for PCs where Galaxy Connect does not recognise the dongle. Needs administrator rights, installs a SYSTEM scheduled task that keeps it applied, and can be undone.
- **Side effect:** every Bluetooth and Wi-Fi connection drops during a reset, and Wi-Fi may not reconnect by itself.
- **Status:** with the TP-Link driver it caught all seven real hangs. The first two resets failed because of an ordering problem; after the fix it recovered the next five in a little over a minute each. Re-applying the hardware IDs is confirmed on the real dongle; restoring them has only been tested on a throwaway registry key.

### Driver swap that stopped the hangs

The UGREEN CM845 has the same RTL8851B chip and a newer Bluetooth driver. With its driver and firmware, the TP-Link dongle did not hang in 2 of 2 advertising starts over two days; with TP-Link's it hung in 7 of 7. One PC only, unsupported by the vendors.

- **Tested on:** TP-Link Archer TX10UB Nano (`USB\VID_3625&PID_010B`), ASRock B550M Pro RS, Windows 11 build 26320, Galaxy Connect 4.6.1327.0, Multi Control 2.7.1300.0.
- **Drivers:** TP-Link 1.1071.2406.1700 replaced by UGREEN 2.1071.2412.2702. Running firmware (HCI/LMP) went from `01A2`/`654C` to `01E7`/`2405`.
- **Hardware IDs:** the Realtek ID (`USB\VID_0BDA&PID_B851`, with `&MI_00` for Bluetooth and `&MI_02` for Wi-Fi) is added as the first line of each device's `HardwareID` value; the original lines stay. Windows resets it whenever the device restarts, so a SYSTEM task adds it again. For the same reason a normal install of the UGREEN driver does not stay.
- **What is replaced:** `System32\drivers\RtkBtfilter.sys` and `C:\Windows\rtl8851b_mp_chip_bt40_fw_asic_rom_patch_new`. Keep TP-Link's `C:\Windows\PidVid_List`: UGREEN's lacks this dongle, and without it no firmware loads and Bluetooth is dead.
- **How:** add the Bluetooth driver from the [official UGREEN package](https://www.support.ugreen.com/download-center/CM845) to the driver store (`pnputil /add-driver .\Rtkfilter.inf /install`), restart, run `driver-swap.ps1 -Action Apply` in an administrator terminal, and unplug the dongle for 10 seconds if asked. `-Action Restore` goes back. UGREEN's files are not included here. Keep its driver in the driver store, because its catalog holds the signature.
- **Not verified:** whether it survives a full Windows restart (it survived shutdown and fast startup), and `Restore` on the real dongle. The swap itself was done with an earlier script that follows the same steps; this version has passed mock tests and `Status` on the real PC.

Unofficial. Not affiliated with Samsung, TP-Link or Realtek.

## License

[MIT](LICENSE)
