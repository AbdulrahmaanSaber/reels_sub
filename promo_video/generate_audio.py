import argparse
import asyncio
import json
import math
import os
import subprocess
import urllib.error
import urllib.parse
import urllib.request
import wave
from pathlib import Path

import edge_tts
import numpy as np

BASE_DIR = Path(__file__).resolve().parent
OUT_DIR = BASE_DIR / "out"
VO_DIR = OUT_DIR / "vo"
SFX_DIR = OUT_DIR / "sfx"


def load_local_env():
    env_path = BASE_DIR / ".env"
    if not env_path.exists():
        return
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        os.environ.setdefault(key.strip(), value.strip().strip('"').strip("'"))


load_local_env()

SCENES = [
    {
        "id": "scene1",
        "title": "Hook",
        "text": "بِتِعْمِل رِيلْز بِالمَصْرِي، وَكُلّ بَرَامِج التَّرْجَمَة بِتْبَوَّظ الكَلَام وَتِطَلَّعُه غَلَط؟ جَرَّب رِيلْز صَبّ!",
        "leadIn": 0.25,
        "tailPad": 0.35,
    },
    {
        "id": "scene2",
        "title": "API Keys Setup",
        "text": "الخَطْوَة الأُولَى، وَمِش بِتِعْمِلْهَا غِير مَرَّة وَاحْدَة بَسّ: اُدْخُل عَلَى جْرُوك كُونْسُول وَهَات المِفْتَاح المَجَّانِي، وَمِن جُوجِل إِيه آي سْتُودْيُو هَات مِفْتَاح التَّصْحِيح، وَحُطُّهُم فِي إِعْدَادَات التَّطْبِيق وَدُوس حِفْظ.",
        "leadIn": 0.25,
        "tailPad": 0.40,
    },
    {
        "id": "scene3",
        "title": "Pick Video",
        "text": "الخَطْوَة التَّانْيَة: دُوس بيك فِيدْيُو، وَاخْتَار الرِّيل بِتَاعَك مِن الجَالِيرِي فِي ثَانْيَة.",
        "leadIn": 0.25,
        "tailPad": 0.35,
    },
    {
        "id": "scene4",
        "title": "Transcribe & Polish",
        "text": "دُوس تْرَانْسْكْرَايْب.. التَّطْبِيق بِيفَرَّغ كَلَامَك بِالثَّانْيَة، وَبِيصَلَّح العَامِّيَّة وَالأَرْقَام وَالأَسْعَار لِوَحْدُه، مِن غِير مَا التَّوْقِيت يِتْحَرَّك مِلِّي!",
        "leadIn": 0.25,
        "tailPad": 0.40,
    },
    {
        "id": "scene5",
        "title": "CapCut Text & Drag",
        "text": "فِي مُحَرِّر النَّصّ، دُوس إِنْتَر تِقْسِم السَّطْر فِي لَحْظَة، وَاسْحَب التَّرْجَمَة بِإِيدَك فُوق أَو تَحْت عَلَى الفِيدْيُو زَيّ مَا تْحِبّ.",
        "leadIn": 0.25,
        "tailPad": 0.35,
    },
    {
        "id": "scene6",
        "title": "Templates & Fonts",
        "text": "اخْتَار بِين تَلَات سْتَايْلَات عَرْض، وَخُطُوط عَرَبِيَّة تِقِيلَة زَيّ كَايْرُو وَتَجَوَّال وَإِسْكِنْدِرِيَّة، مَع تَلْوِين تِلْقَائِي لِلأَرْقَام وَالعُرُوض!",
        "leadIn": 0.25,
        "tailPad": 0.35,
    },
    {
        "id": "scene7",
        "title": "Export & Outro",
        "text": "وَفِي الآخِر دُوس إِكْسْبُورْت.. التَّرْجَمَة بِتِتْحَرِق عَلَى مُوبَايْلَك بِأَعْلَى جَوْدَة، وَبِتِتْحَفِظ فِي الجَالِيرِي جَاهْزَة لِلشِّير فَوْراً!",
        "leadIn": 0.25,
        "tailPad": 1.45,
    },
]


def probe_duration(path: Path) -> float:
    out = subprocess.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(path),
        ],
        text=True,
    )
    return float(out.strip())


def split_chunks(text: str, max_len: int = 160):
    words = text.split()
    chunks = []
    cur = []
    for w in words:
        candidate = " ".join(cur + [w])
        if len(candidate) > max_len and cur:
            chunks.append(" ".join(cur))
            cur = [w]
        else:
            cur.append(w)
    if cur:
        chunks.append(" ".join(cur))
    return chunks


def google_tts_fallback(text: str, target_mp3: Path):
    chunks = split_chunks(text, 160)
    part_files = []
    for i, chunk in enumerate(chunks):
        q = urllib.parse.quote(chunk)
        url = f"https://translate.google.com/translate_tts?ie=UTF-8&client=tw-ob&tl=ar&q={q}"
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
        part_path = target_mp3.with_name(f"{target_mp3.stem}_part{i}.mp3")
        with urllib.request.urlopen(req, timeout=15) as resp:
            part_path.write_bytes(resp.read())
        part_files.append(part_path)

    if len(part_files) == 1:
        part_files[0].replace(target_mp3)
    else:
        concat_list = target_mp3.with_name(f"{target_mp3.stem}_concat.txt")
        concat_list.write_text(
            "\n".join(f"file '{p.resolve()}'" for p in part_files),
            encoding="utf-8",
        )
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-f",
                "concat",
                "-safe",
                "0",
                "-i",
                str(concat_list),
                "-c",
                "copy",
                str(target_mp3),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        concat_list.unlink(missing_ok=True)
        for p in part_files:
            p.unlink(missing_ok=True)


def elevenlabs_tts(
    text: str,
    target_mp3: Path,
    api_key: str,
    voice_id: str,
    model_id: str,
):
    if not api_key.strip():
        raise ValueError("ElevenLabs API key is empty.")
    url = f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id.strip()}"
    if model_id == "eleven_v3":
        voice_settings = {"stability": 0.5}
    else:
        voice_settings = {
            "stability": 0.45,
            "similarity_boost": 0.78,
            "style": 0.25,
            "use_speaker_boost": True,
        }

    payload = json.dumps(
        {
            "text": text,
            "model_id": model_id,
            "voice_settings": voice_settings,
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=payload,
        method="POST",
        headers={
            "xi-api-key": api_key.strip(),
            "Content-Type": "application/json",
            "Accept": "audio/mpeg",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            target_mp3.write_bytes(resp.read())
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"HTTP {err.code}: {body}") from err


async def synthesize_vo_clip(
    text: str,
    target_mp3: Path,
    provider: str,
    elevenlabs_key: str,
    elevenlabs_voice_id: str,
    elevenlabs_model: str,
    force: bool,
) -> str:
    if provider == "custom_vo":
        if target_mp3.exists() and target_mp3.stat().st_size > 1000:
            return "custom_vo (ElevenLabs Web MP3)"
        print(f"  [WARN] Missing {target_mp3.name}; generating fallback with ar-EG-ShakirNeural")

    if not force and target_mp3.exists() and target_mp3.stat().st_size > 5000:
        return f"{provider} (cached)"

    if provider == "elevenlabs":
        try:
            elevenlabs_tts(
                text=text,
                target_mp3=target_mp3,
                api_key=elevenlabs_key,
                voice_id=elevenlabs_voice_id,
                model_id=elevenlabs_model,
            )
            if target_mp3.exists() and target_mp3.stat().st_size > 1000:
                return f"elevenlabs ({elevenlabs_voice_id} / {elevenlabs_model})"
        except Exception as exc:
            print(f"  [WARN] ElevenLabs failed ({exc}); falling back to Egyptian edge-tts")

    voice = "ar-EG-SalmaNeural" if provider == "edge_salma" else "ar-EG-ShakirNeural"
    for attempt in range(1, 4):
        try:
            comm = edge_tts.Communicate(
                text=text,
                voice=voice,
                rate="+6%",
            )
            await comm.save(str(target_mp3))
            if target_mp3.exists() and target_mp3.stat().st_size > 1000:
                return f"edge-tts ({voice})"
        except Exception as exc:
            print(f"  [WARN] edge-tts attempt {attempt}/3 failed: {exc}")
            await asyncio.sleep(1.5 * attempt)

    google_tts_fallback(text, target_mp3)
    return "google-tts-fallback (ar)"


def write_wav(path: Path, samples: np.ndarray, sr: int = 44100):
    clipped = np.clip(samples, -1.0, 1.0)
    pcm = (clipped * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def generate_sfx_assets(total_duration: float):
    SFX_DIR.mkdir(parents=True, exist_ok=True)
    sr = 44100

    dur_pop = 0.055
    t_pop = np.linspace(0, dur_pop, int(sr * dur_pop), endpoint=False)
    freq_pop = 820.0 * np.exp(-t_pop * 34.0) + 220.0
    phase_pop = 2 * np.pi * np.cumsum(freq_pop) / sr
    env_pop = np.exp(-t_pop * 58.0) * (1.0 - np.exp(-t_pop * 600.0))
    pop = 0.42 * np.sin(phase_pop) * env_pop
    write_wav(SFX_DIR / "pop.wav", pop, sr)

    dur_w = 0.24
    n_w = int(sr * dur_w)
    t_w = np.linspace(0, dur_w, n_w, endpoint=False)
    rng = np.random.default_rng(42)
    noise = rng.normal(0, 1, n_w)
    kernel = np.ones(28) / 28.0
    smooth_noise = np.convolve(noise, kernel, mode="same")
    env_w = np.sin(np.pi * t_w / dur_w) ** 1.6
    sweep = 0.12 * np.sin(2 * np.pi * (160 + 260 * (t_w / dur_w)) * t_w)
    whoosh = (0.35 * smooth_noise + sweep) * env_w
    write_wav(SFX_DIR / "whoosh.wav", whoosh, sr)

    dur_c = 0.70
    t_c = np.linspace(0, dur_c, int(sr * dur_c), endpoint=False)
    chime = np.zeros_like(t_c)
    for idx, freq in enumerate([523.25, 659.25, 783.99]):
        offset = idx * 0.075
        dt = np.maximum(0.0, t_c - offset)
        active = (t_c >= offset).astype(float)
        env = active * np.exp(-dt * 6.5) * (1.0 - np.exp(-dt * 240.0))
        chime += 0.22 * env * (np.sin(2 * np.pi * freq * dt) + 0.25 * np.sin(4 * np.pi * freq * dt))
    write_wav(SFX_DIR / "chime.wav", chime, sr)

    n_amb = int(sr * (total_duration + 0.5))
    t_a = np.linspace(0, total_duration + 0.5, n_amb, endpoint=False)
    pad = (
        0.35 * np.sin(2 * np.pi * 110.0 * t_a)
        + 0.24 * np.sin(2 * np.pi * 164.81 * t_a)
        + 0.20 * np.sin(2 * np.pi * 220.0 * t_a)
        + 0.14 * np.sin(2 * np.pi * 261.63 * t_a)
    )
    lfo = 0.75 + 0.25 * np.sin(2 * np.pi * 0.22 * t_a)
    fade_in = np.minimum(1.0, t_a / 0.8)
    fade_out = np.minimum(1.0, np.maximum(0.0, (total_duration + 0.2 - t_a) / 1.0))
    ambient = 0.045 * pad * lfo * fade_in * fade_out
    write_wav(SFX_DIR / "ambient.wav", ambient, sr)


def mix_master_audio(timeline: dict):
    scenes = timeline["scenes"]
    total_dur = timeline["totalDuration"]
    master_out = OUT_DIR / "audio_master.m4a"

    inputs = ["-i", str(SFX_DIR / "ambient.wav")]
    filter_parts = ["[0:a]aresample=48000,aformat=channel_layouts=mono[amb]"]
    mix_labels = ["[amb]"]
    idx = 1

    for s in scenes:
        inputs.extend(["-i", s["voFile"]])
        delay_ms = int(round(s["voStart"] * 1000))
        lbl = f"vo{idx}"
        filter_parts.append(
            f"[{idx}:a]aresample=48000,aformat=channel_layouts=mono,"
            f"adelay={delay_ms},volume=1.15[{lbl}]"
        )
        mix_labels.append(f"[{lbl}]")
        idx += 1

    for s in scenes[1:]:
        inputs.extend(["-i", str(SFX_DIR / "whoosh.wav")])
        delay_ms = max(0, int(round((s["start"] - 0.08) * 1000)))
        lbl = f"wh{idx}"
        filter_parts.append(
            f"[{idx}:a]aresample=48000,aformat=channel_layouts=mono,"
            f"adelay={delay_ms},volume=0.38[{lbl}]"
        )
        mix_labels.append(f"[{lbl}]")
        idx += 1

    tap_times = [
        scenes[1]["start"] + scenes[1]["duration"] * 0.85,
        scenes[2]["start"] + scenes[2]["duration"] * 0.42,
        scenes[3]["start"] + scenes[3]["duration"] * 0.16,
        scenes[4]["start"] + scenes[4]["duration"] * 0.25,
        scenes[5]["start"] + scenes[5]["duration"] * 0.35,
        scenes[6]["start"] + scenes[6]["duration"] * 0.12,
    ]
    for t_tap in tap_times:
        inputs.extend(["-i", str(SFX_DIR / "pop.wav")])
        delay_ms = max(0, int(round(t_tap * 1000)))
        lbl = f"pop{idx}"
        filter_parts.append(
            f"[{idx}:a]aresample=48000,aformat=channel_layouts=mono,"
            f"adelay={delay_ms},volume=0.55[{lbl}]"
        )
        mix_labels.append(f"[{lbl}]")
        idx += 1

    chime_time = scenes[6]["start"] + scenes[6]["duration"] * 0.56
    inputs.extend(["-i", str(SFX_DIR / "chime.wav")])
    delay_ms = max(0, int(round(chime_time * 1000)))
    lbl = f"ch{idx}"
    filter_parts.append(
        f"[{idx}:a]aresample=48000,aformat=channel_layouts=mono,"
        f"adelay={delay_ms},volume=0.55[{lbl}]"
    )
    mix_labels.append(f"[{lbl}]")

    n_inputs = len(mix_labels)
    filter_parts.append(
        f"{''.join(mix_labels)}amix=inputs={n_inputs}:duration=longest,"
        f"volume={n_inputs},"
        f"atrim=0:{total_dur:.3f},"
        f"loudnorm=I=-16:TP=-1.5:LRA=11,"
        f"aresample=48000,"
        f"aformat=channel_layouts=stereo[outa]"
    )

    cmd = [
        "ffmpeg",
        "-y",
        *inputs,
        "-filter_complex",
        ";".join(filter_parts),
        "-map",
        "[outa]",
        "-c:a",
        "aac",
        "-ar",
        "48000",
        "-b:a",
        "192k",
        str(master_out),
    ]
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return master_out


def parse_args():
    parser = argparse.ArgumentParser(description="Generate Egyptian Arabic VO & SFX master audio")
    parser.add_argument(
        "--provider",
        choices=["edge_shakir", "edge_salma", "custom_vo", "elevenlabs"],
        default=os.environ.get("VOICE_PROVIDER", "edge_shakir"),
    )
    parser.add_argument(
        "--elevenlabs-key",
        default=os.environ.get("ELEVENLABS_API_KEY", ""),
    )
    parser.add_argument(
        "--elevenlabs-voice-id",
        default=os.environ.get("ELEVENLABS_VOICE_ID", "sGrGObAE8lZI283Df4vK"),
        help="Default: Anas (Egyptian Commercial). Note: ElevenLabs library voices require a paid plan for API, or are free via ElevenLabs Web UI + custom_vo.",
    )
    parser.add_argument(
        "--elevenlabs-model",
        choices=["eleven_multilingual_v2", "eleven_v3", "eleven_flash_v2_5"],
        default=os.environ.get("ELEVENLABS_MODEL", "eleven_multilingual_v2"),
    )
    parser.add_argument("--force", action="store_true")
    return parser.parse_args()


async def main():
    args = parse_args()
    VO_DIR.mkdir(parents=True, exist_ok=True)
    cursor = 0.0
    timeline_scenes = []
    engines_used = set()

    for scene in SCENES:
        target_mp3 = VO_DIR / f"{scene['id']}.mp3"
        engine = await synthesize_vo_clip(
            text=scene["text"],
            target_mp3=target_mp3,
            provider=args.provider,
            elevenlabs_key=args.elevenlabs_key,
            elevenlabs_voice_id=args.elevenlabs_voice_id,
            elevenlabs_model=args.elevenlabs_model,
            force=args.force,
        )
        engines_used.add(engine)
        vo_dur = probe_duration(target_mp3)
        scene_start = round(cursor, 3)
        vo_start = round(scene_start + scene["leadIn"], 3)
        scene_dur = round(scene["leadIn"] + vo_dur + scene["tailPad"], 3)
        scene_end = round(scene_start + scene_dur, 3)

        timeline_scenes.append(
            {
                "id": scene["id"],
                "title": scene["title"],
                "voFile": str(target_mp3),
                "voDuration": round(vo_dur, 3),
                "voStart": vo_start,
                "start": scene_start,
                "end": scene_end,
                "duration": scene_dur,
            }
        )
        cursor = scene_end
        print(
            f"{scene['id']} ({scene['title']}) [{engine}]: vo={vo_dur:.2f}s -> [{scene_start:.2f}s .. {scene_end:.2f}s]"
        )

    timeline = {
        "fps": 30,
        "width": 1080,
        "height": 1920,
        "totalDuration": round(cursor, 3),
        "totalFrames": math.ceil(cursor * 30),
        "ttsEngines": sorted(engines_used),
        "scenes": timeline_scenes,
    }
    timeline_path = OUT_DIR / "timeline.json"
    timeline_path.write_text(json.dumps(timeline, indent=2, ensure_ascii=False), encoding="utf-8")

    generate_sfx_assets(timeline["totalDuration"])
    master = mix_master_audio(timeline)
    master_dur = probe_duration(master)
    print(
        f"Master audio ready: {master} ({master_dur:.2f}s), "
        f"timeline={timeline['totalDuration']:.2f}s / {timeline['totalFrames']} frames"
    )


if __name__ == "__main__":
    asyncio.run(main())
