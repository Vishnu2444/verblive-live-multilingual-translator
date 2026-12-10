import json
import threading
import time
import tkinter as tk
from websockets.sync.client import connect


DARK_OVERLAY_THEME = {
    "outer_bg": "#111318",
    "card_bg": "#1E2025",
    "accent": "#FB725E",
    "handle_fg": "#A78A86",
    "pill_bg": "#282A2F",
    "pill_fg": "#E2E2E9",
    "source_fg": "#E2E8F0",
    "translated_fg": "#FFFFFF",
}

LIGHT_OVERLAY_THEME = {
    "outer_bg": "#EEF1F7",
    "card_bg": "#FFFFFF",
    "accent": "#FB725E",
    "handle_fg": "#7B8394",
    "pill_bg": "#E0E5EF",
    "pill_fg": "#171A24",
    "source_fg": "#474E5E",
    "translated_fg": "#111318",
}


def format_sync_timestamp(start_sec=None, end_sec=None) -> str:
    """Format start/end seconds as compact MM:SS overlay badge."""
    if start_sec is None:
        return ""
    s_total = max(0, int(start_sec))
    s_min, s_rem = divmod(s_total, 60)
    if end_sec is not None and end_sec > start_sec:
        e_total = max(s_total, int(end_sec))
        e_min, e_rem = divmod(e_total, 60)
        return f"{s_min:02d}:{s_rem:02d}-{e_min:02d}:{e_rem:02d}"
    return f"{s_min:02d}:{s_rem:02d}"


class FloatingSubtitleHUD:
    """
    Windows floating subtitle overlay window:
    - Always on top
    - Draggable across screen
    - Top header dark/light theme toggle (Dark <-> Light Neumorphic)
    - Synchronized timestamp display & monotonic sequence gating
    - Connects to LiveLingo local WebSocket stream
    """

    def __init__(self, ws_url="ws://127.0.0.1:8000/ws/live", is_dark=True):
        self.ws_url = ws_url
        self.is_dark = bool(is_dark)
        self._last_sequence = -1
        self._clear_timer = None
        self.root = tk.Tk()
        self.root.title("LiveLingo Floating Subtitles")

        # Window settings
        self.root.overrideredirect(True)  # Frameless window
        self.root.wm_attributes("-topmost", True)  # Always on top
        self.root.wm_attributes("-alpha", 0.90)  # Translucent

        # Sizing and positioning: bottom center
        screen_w = self.root.winfo_screenwidth()
        screen_h = self.root.winfo_screenheight()
        w = int(screen_w * 0.70)
        h = 108
        x = int((screen_w - w) / 2)
        y = int(screen_h - h - 100)
        self.root.geometry(f"{w}x{h}+{x}+{y}")

        # Outer border frame (Neumorphic coral accent border)
        self.container = tk.Frame(
            self.root,
            highlightthickness=1,
            padx=16,
            pady=8,
        )
        self.container.pack(fill=tk.BOTH, expand=True, padx=4, pady=4)

        # Header bar on top (Drag Handle + Sync Timestamp + Dark/Light Toggle + Close)
        self.header = tk.Frame(self.container)
        self.header.pack(fill=tk.X)

        self.handle = tk.Label(
            self.header,
            text="══  LiveLingo HUD  ══",
            font=("Segoe UI", 9, "bold"),
            cursor="fleur",
        )
        self.handle.pack(side=tk.LEFT)

        self.sync_label = tk.Label(
            self.header,
            text="00:00",
            font=("Segoe UI", 8, "bold"),
            padx=6,
            pady=1,
        )
        self.sync_label.pack(side=tk.LEFT, padx=(8, 0))

        self.close_btn = tk.Button(
            self.header,
            text="✕",
            bd=0,
            font=("Segoe UI", 10, "bold"),
            command=self.root.destroy,
            cursor="hand2",
            padx=6,
        )
        self.close_btn.pack(side=tk.RIGHT)

        self.theme_btn = tk.Button(
            self.header,
            text="☀ Light" if self.is_dark else "🌙 Dark",
            bd=0,
            font=("Segoe UI", 8, "bold"),
            command=self.toggle_theme,
            cursor="hand2",
            padx=8,
            pady=1,
        )
        self.theme_btn.pack(side=tk.RIGHT, padx=(0, 6))

        # Subtitle Text Labels
        self.source_label = tk.Label(
            self.container,
            text="Waiting for live audio stream...",
            font=("Segoe UI", 11),
            wraplength=w - 40,
        )
        self.source_label.pack(fill=tk.X, pady=(2, 0))

        self.translated_label = tk.Label(
            self.container,
            text="லைவ்லிங்கோ வசனங்கள் தயார்",
            font=("Segoe UI", 14, "bold"),
            wraplength=w - 40,
        )
        self.translated_label.pack(fill=tk.X, pady=(2, 0))

        self.apply_theme(self.is_dark)

        # Dragging logic
        self.drag_x = 0
        self.drag_y = 0
        self.handle.bind("<ButtonPress-1>", self._start_drag)
        self.handle.bind("<B1-Motion>", self._on_drag)
        self.container.bind("<ButtonPress-1>", self._start_drag)
        self.container.bind("<B1-Motion>", self._on_drag)

        # Start WebSocket listener thread
        self.ws_thread = threading.Thread(target=self._ws_loop, daemon=True)
        self.ws_thread.start()

    def apply_theme(self, is_dark: bool):
        self.is_dark = bool(is_dark)
        palette = DARK_OVERLAY_THEME if self.is_dark else LIGHT_OVERLAY_THEME
        self.root.configure(bg=palette["outer_bg"])
        self.container.configure(
            bg=palette["card_bg"],
            highlightbackground=palette["accent"],
        )
        self.header.configure(bg=palette["card_bg"])
        self.handle.configure(bg=palette["card_bg"], fg=palette["handle_fg"])
        self.sync_label.configure(bg=palette["pill_bg"], fg=palette["pill_fg"])
        self.theme_btn.configure(
            bg=palette["pill_bg"],
            fg=palette["pill_fg"],
            activebackground=palette["accent"],
            activeforeground="#FFFFFF",
            text="☀ Light" if self.is_dark else "🌙 Dark",
        )
        self.close_btn.configure(bg=palette["card_bg"], fg=palette["accent"])
        self.source_label.configure(bg=palette["card_bg"], fg=palette["source_fg"])
        self.translated_label.configure(
            bg=palette["card_bg"],
            fg=palette["translated_fg"],
        )

    def toggle_theme(self):
        self.apply_theme(not self.is_dark)

    def _start_drag(self, event):
        self.drag_x = event.x
        self.drag_y = event.y

    def _on_drag(self, event):
        dx = event.x - self.drag_x
        dy = event.y - self.drag_y
        x = self.root.winfo_x() + dx
        y = self.root.winfo_y() + dy
        self.root.geometry(f"+{x}+{y}")

    def update_captions(
        self,
        original,
        translated,
        start_sec=None,
        end_sec=None,
        sequence=None,
        display_duration_ms=None,
    ):
        def _update():
            if sequence is not None and sequence < self._last_sequence:
                return
            if sequence is not None:
                self._last_sequence = sequence

            if original:
                self.source_label.config(text=original)
            if translated:
                self.translated_label.config(text=translated)
            ts_text = format_sync_timestamp(start_sec, end_sec)
            if ts_text:
                self.sync_label.config(text=ts_text)

            if self._clear_timer is not None:
                try:
                    self.root.after_cancel(self._clear_timer)
                except Exception:
                    pass
                self._clear_timer = None

            if display_duration_ms and display_duration_ms > 0:
                hold_ms = max(1500, int(display_duration_ms))
                self._clear_timer = self.root.after(
                    hold_ms,
                    lambda: self.sync_label.config(text="LIVE"),
                )

        self.root.after(0, _update)

    def _ws_loop(self):
        while True:
            try:
                with connect(self.ws_url) as ws:
                    print("[FloatingHUD] Connected to LiveLingo WebSocket server")
                    for message in ws:
                        msg = json.loads(message)
                        if msg.get("type") == "caption":
                            orig = msg.get("original", "")
                            trans = msg.get("translated", "")
                            self.update_captions(
                                orig,
                                trans,
                                start_sec=msg.get("startSec"),
                                end_sec=msg.get("endSec"),
                                sequence=msg.get("sequence"),
                                display_duration_ms=msg.get("displayDurationMs"),
                            )
                        elif msg.get("type") == "theme" and "isDark" in msg:
                            self.root.after(0, lambda d=bool(msg["isDark"]): self.apply_theme(d))
            except Exception:
                time.sleep(2)

    def run(self):
        self.root.mainloop()


if __name__ == "__main__":
    hud = FloatingSubtitleHUD()
    hud.run()
