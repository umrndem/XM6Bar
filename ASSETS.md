# WH-1000XM6 product photos

Setup tries to fetch six original photos directly from Sony. Compiling and running the app work offline. This repository includes screenshots and a demo showing those photos within the app interface.

- [Black](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Black?fmt=png-alpha&wid=800)
- [Platinum Silver](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Platinum_Silver?fmt=png-alpha&wid=800)
- [Midnight Blue](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Midnight_Blue?fmt=png-alpha&wid=800)
- [Sand Pink](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Sand-pink?fmt=png-alpha&wid=800)
- [Olive Gray](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Olive_Gray?fmt=png-alpha&wid=800)
- [Sandstone](https://sony.scene7.com/is/image/sonyglobalsolutions/WH-1000XM6_Primary_image_Sandstone?fmt=png-alpha&wid=800)

Setup verifies each PNG against `photos/SHA256SUMS` and caches available originals in `~/Library/Application Support/XM6 Bar/Finishes`. XM6 Bar checks the bytes against its bundled manifest before displaying them. A missing or changed photo gets a system headphones symbol. The Finder icon is built locally from original vector artwork.

Sony’s 800-pixel Sandstone photo has more transparent padding on the right. XM6 Bar shifts the artwork 37 source pixels to the right when drawing it in the panel, photo picker and menu bar. The original PNG stays unchanged.

## How automatic selection works

The Bluetooth reader requests series and color over Sony MDR and checks for a four-byte `05 03 30 xx` reply. Only the last byte identifies the finish. The [WH-1000XM6 artwork table in Hush](https://github.com/dmitthedazed/hush/blob/6c6eaddee22245984e2c053929dffdbf5f5da3ea/devices/sony/src/main/java/com/occaecat/hush/sony/SonyArt.kt#L63-L70) maps these codes to Sound Connect artwork. The [general MDR color list](https://github.com/AndreasOlofsson/mdr-protocol/blob/367bfa55a398e7bba1ec872062d4c3de9b7aac56/packets/CONNECT_XXX_DEVICE_INFO.md#enum-modelcolor) covers other models as well.

| Code (hex) | Photo |
| --- | --- |
| `01` | Black |
| `03` | Platinum Silver |
| `05` | Midnight Blue |
| `06` | Sand Pink |
| `08` | Olive Gray |
| `0D` | Sandstone |

Black is the default image while waiting for a reply, for `00` and for any unrecognized code. Those states stay unknown in the detected finish field. The menu bar and panel both follow **Settings → Headphone Photo**. A manual choice applies to that reported finish code on this Mac. Pick **Automatic** to clear it.

Black was tested on hardware. Tests exercise all 256 color bytes using simulated replies and compare the six recognized choices against their expected photo files.

The MIT license covers the project code only. It excludes Sony’s product images, including their appearance in the app icon, screenshots and demo.
