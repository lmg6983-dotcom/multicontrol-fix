# MultiControlFix

리얼텍 RTL8851B 블루투스 동글이 멈춰 **삼성 멀티 컨트롤**에서 휴대폰이 사라질 때, 이를 감지해 자동으로 복구하는 작은 Windows 프로그램입니다.

[English summary](#english)

> [!IMPORTANT]
> 비공식 도구이며 삼성전자, TP-Link, Realtek과 관계가 없습니다. **PC 한 대에서만 확인했습니다.** 동글의 결함을 고치는 것이 아니라, 멈춘 동글을 다시 살리는 우회 방법입니다.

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

갤럭시 커넥트가 BLE 확장 광고를 보내기 시작하면 동글이 응답을 멈추고 휴대폰 신호도 받지 못합니다. 관찰한 대부분의 경우 Windows는 약 60초 뒤에야 오류를 기록했습니다. 펌웨어나 드라이버의 결함으로 추정하지만 확인된 것은 아닙니다.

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

## 확인한 환경과 시험 결과

| 항목 | 값 |
|---|---|
| 동글 | TP-Link Archer TX10UB Nano (RTL8851B, `USB\VID_3625&PID_010B`) |
| 블루투스 드라이버 | 1.1071.2406.1700 |
| Windows | 11, 64비트 |
| 갤럭시 커넥트 / 멀티 컨트롤 | 4.6.1327.0 / 2.7.1300.0 |

- 실제 멈춤을 세 번 알아챘습니다. 처음 두 번은 복구 순서 문제로 오류가 났고, 이를 고친 2.0.0이 **세 번째 멈춤을 자동으로 복구했습니다.** 감지부터 복구까지 약 1분 걸렸습니다.
- 하드웨어 ID를 유지하는 예약 작업은 실제 PC에 등록되고 실행되는 것을 확인했습니다.
- 그 PC에는 값이 이미 적용돼 있어서, **실제 장치의 값을 새로 쓰거나 되돌리는 것은 아직 확인하지 못했습니다.** 이 부분은 임시 레지스트리 키에서만 시험했습니다.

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
```

시험은 모의로 돌리며 실제 무선과 장치 설정은 건드리지 않습니다.

## English

A small Windows utility that brings **Samsung Multi Control** back when a Realtek RTL8851B USB dongle hangs.

On the one PC tested, the dongle stopped responding when Galaxy Connect started BLE extended advertising. Windows usually logged `BTHUSB` event 3 about 60 seconds later. Turning Bluetooth and Wi-Fi off together and on again revived it.

The watcher follows the Galaxy Connect log, listens for BLE packets for 8 seconds, and resets both radios if it hears none. If Bluetooth audio is in use, it asks once and waits. It is a workaround, not a fix for the dongle.

- **Install:** run `MultiControlFix-Setup.exe` from the [latest release](../../releases/latest). It is not code-signed, so SmartScreen may warn.
- **Uninstall:** Settings → Apps → Installed apps.
- **Optional hardware ID setting:** adds the Realtek ID in front of the TP-Link dongle's `HardwareID` lists, for PCs where Galaxy Connect does not recognise the dongle. Needs administrator rights, installs a SYSTEM scheduled task that keeps it applied, and can be undone.
- **Side effect:** every Bluetooth and Wi-Fi connection drops during a reset, and Wi-Fi may not reconnect by itself.
- **Status:** the detection caught three real hangs. The first two resets failed because of an ordering problem; 2.0.0 fixes it and recovered the third in about a minute. The hardware ID task registers and runs on a real PC, but writing or restoring the values has only been tested on a throwaway registry key.

Unofficial. Not affiliated with Samsung, TP-Link or Realtek.

## License

[MIT](LICENSE)
