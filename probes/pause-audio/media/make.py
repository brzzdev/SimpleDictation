import math, struct, subprocess, wave
for name, hz in [("music", 330), ("safari", 440), ("chrome", 550), ("vlc", 660), ("chromepaused", 770)]:
    one = b"".join(struct.pack("<h", int(8000 * math.sin(2 * math.pi * hz * i / 48000))) for i in range(48000))
    with wave.open(f"{name}.wav", "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(48000); f.writeframes(one * 600)
    subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", f"{name}.wav", f"{name}.m4a"], check=True)
    open(f"{name}.html", "w").write(f"<title>{name}</title><h1>{name}</h1><audio id=a controls loop src={name}.m4a></audio><button onclick='a.play()'>Play {name}</button><script>if(location.hash=='#auto')a.play()</script>")
