"""Show the official QR image in a separate process. No file or clipboard."""

import io
import sys
import tkinter as tk

from PIL import Image, ImageTk

img = Image.open(io.BytesIO(sys.stdin.buffer.read(512 * 1024)))
if not (0 < img.width <= 1024 and 0 < img.height <= 1024):
    sys.exit(1)
root = tk.Tk()
root.title("Glow · 小米账号登录")
root.attributes("-topmost", True)
tk.Label(root, text="请用米家扫码，仅查询底盘灯 0210 固件", pady=14, padx=20).pack()
picture = ImageTk.PhotoImage(img)
tk.Label(root, image=picture).pack()
tk.Button(root, text="取消", command=root.destroy).pack(pady=12)
root.mainloop()
