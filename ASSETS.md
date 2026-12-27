# WH-1000XM6 product photos

The installer and source build fetch six original photos directly from Sony. Neither the GitHub repository nor the release archive includes these images.

- [Black](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Black?fmt=png-alpha&wid=800)
- [Platinum Silver](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Platinum_Silver?fmt=png-alpha&wid=800)
- [Midnight Blue](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Midnight_Blue?fmt=png-alpha&wid=800)
- [Sand Pink](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Sand-pink?fmt=png-alpha&wid=800)
- [Olive Gray](https://sony.scene7.com/is/image/sonyglobalsolutions/WH1000XM6_Primary_image_Olive_Gray?fmt=png-alpha&wid=800)
- [Sandstone](https://sony.cdn-nhncommerce.com/Mall-No-A3ju/20260519/155009.35590348/133556897_6.png) shows the folded headphones from [Sony Korea’s product gallery](https://store.sony.co.kr/product-view/133556897).

Both the installer and the build verify each PNG against `photos/SHA256SUMS`, copy the originals into the app unchanged and generate the app icon locally from the Black photo.

XM6 Bar uses the Bluetooth finish code to select a photo for the menu bar and panel. It shows Black while the finish is unknown. You can choose a different photo in **Headphone Photo**.

The MIT license covers the project code only. It excludes Sony’s product images, including their use in the app icon.
