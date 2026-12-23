# 🌌 Terminal Starry Night

Một pixel shader biến nền **Windows Terminal** thành cả một vũ trụ chuyển động, chữ vẫn đọc được.
*An animated space scene behind your Windows Terminal text.*

![Đại chiến không gian](media/battle.gif)

![Hố đen nuốt sao Hỏa](media/blackhole.gif)

> ⏳ **Lần mở tab đầu tiên nền sẽ trống khoảng 1 phút** (trên card tích hợp AMD Vega 3) vì Terminal
> biên dịch shader, và tab mới nào cũng phải chờ như vậy. Máy mạnh hơn có thể nhanh hơn (chưa đo).
> *A new tab stays blank while Terminal compiles the shader: about a minute on an integrated Vega 3.*

## Có gì trong đó

- Sao lấp lánh, tinh vân mây bụi, sao chổi
- Mặt trăng, sao Hỏa, sao Thổ
- Hố đen kiểu Interstellar, và cảnh nó **nuốt sao Hỏa**
- Sao neutron, siêu tân tinh, hai thiên hà va nhau, cực quang, mưa sao băng, phi hành gia, lỗ sâu
- Hạm đội bay qua cổng dịch chuyển (lấy cảm hứng từ Cowboy Bebop)
- **Đại chiến không gian**: laser, tên lửa, tàu nổ tung

Các cảnh lớn chạy lần lượt theo một lịch chung, hết một vòng khoảng 8 phút.

## Cài đặt (dán một dòng vào PowerShell)

```powershell
irm https://raw.githubusercontent.com/jkvhvjhkjhx/terminal-starry-night/main/install.ps1 | iex
```

Script sẽ tải `starry.hlsl` vào `~\.config\terminal`, **sao lưu** `settings.json` rồi gắn hiệu ứng.
Lưu ý: file `settings.json` được ghi lại, chú thích `//` trong đó sẽ mất (bản sao lưu vẫn còn).

> Nên đọc [install.ps1](install.ps1) trước khi chạy, như với mọi lệnh `irm ... | iex`.

### Cài tay

Tải `starry.hlsl`, rồi thêm vào `settings.json` (phím `Ctrl+,` → *Open JSON file*), trong `profiles.defaults`:

```json
"experimental.pixelShaderPath": "C:\\Users\\TEN_BAN\\.config\\terminal\\starry.hlsl"
```

Muốn nền trong mờ như ảnh gốc thì thêm `"opacity": 70, "useAcrylic": true`.

## Dùng

| Việc | Cách |
|---|---|
| Bật/tắt hiệu ứng | `Ctrl+Alt+S` |
| Đổi thứ tự, độ dài cảnh | `ORDER`, `LASTS`, `GAP` ở đầu `starry.hlsl` |
| Tinh vân đậm/nhạt | hàm `nebula` |
| Gỡ | chép lại file `settings.json.backup-...` |

## Máy yếu bị giật?

Shader vẽ lại mỗi khung hình nên tốn GPU, nhất là card tích hợp. Tắt bằng `Ctrl+Alt+S`,
hoặc bỏ bớt cảnh trong `ORDER` / `LASTS` (nhớ sửa `SCENES` cho khớp).
