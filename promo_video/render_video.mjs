import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import puppeteer from 'puppeteer-core';

const OUT_DIR = path.resolve('out');
const TIMELINE_PATH = path.join(OUT_DIR, 'timeline.json');
const AUDIO_PATH = path.join(OUT_DIR, 'audio_master.m4a');
const OUTPUT_MP4 = path.join(OUT_DIR, 'ReelsSub_Explainer_9x16.mp4');

function resolveChromeExecutable() {
  const candidates = [
    process.env.CHROME_PATH,
    '/usr/bin/google-chrome',
    '/usr/bin/google-chrome-stable',
    '/usr/bin/chromium-browser',
    '/usr/bin/chromium',
  ].filter(Boolean);

  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(
    `No Chrome/Chromium binary found. Checked: ${candidates.join(', ')}`,
  );
}

async function main() {
  const timeline = JSON.parse(fs.readFileSync(TIMELINE_PATH, 'utf8'));
  const { fps, width, height, totalFrames } = timeline;
  const executablePath = resolveChromeExecutable();
  console.log(`Using Chrome executable: ${executablePath}`);

  const browser = await puppeteer.launch({
    executablePath,
    headless: 'new',
    args: [
      '--no-sandbox',
      '--disable-setuid-sandbox',
      '--disable-dev-shm-usage',
      '--allow-file-access-from-files',
    ],
  });

  const page = await browser.newPage();
  await page.setViewport({ width, height, deviceScaleFactor: 1 });

  const sceneUrl = pathToFileURL(path.resolve('scene.html')).href;
  await page.goto(sceneUrl, { waitUntil: 'networkidle0' });
  await page.evaluate(async (tl) => {
    await document.fonts.ready;
    window.initTimeline(tl);
    window.setTime(0);
  }, timeline);

  const ffmpeg = spawn('ffmpeg', [
    '-y',
    '-f',
    'image2pipe',
    '-vcodec',
    'mjpeg',
    '-r',
    String(fps),
    '-i',
    '-',
    '-i',
    AUDIO_PATH,
    '-c:v',
    'libx264',
    '-preset',
    'medium',
    '-crf',
    '17',
    '-pix_fmt',
    'yuv420p',
    '-c:a',
    'copy',
    '-movflags',
    '+faststart',
    '-shortest',
    OUTPUT_MP4,
  ]);

  let stderrBuf = '';
  ffmpeg.stderr.on('data', (chunk) => {
    stderrBuf += chunk.toString();
  });

  const ffmpegDone = new Promise((resolve, reject) => {
    ffmpeg.on('close', (code) => {
      if (code === 0) resolve();
      else reject(new Error(`ffmpeg exited with code ${code}\n${stderrBuf.slice(-1500)}`));
    });
    ffmpeg.on('error', reject);
  });

  console.log(`Rendering ${totalFrames} frames at ${width}x${height} @ ${fps}fps (JPEG pipe)...`);
  for (let frame = 0; frame < totalFrames; frame++) {
    const t = frame / fps;
    await page.evaluate((timeSec) => {
      window.setTime(timeSec);
    }, t);

    const jpgBuffer = await page.screenshot({ type: 'jpeg', quality: 92 });
    const canContinue = ffmpeg.stdin.write(jpgBuffer);
    if (!canContinue) {
      await new Promise((resolve) => ffmpeg.stdin.once('drain', resolve));
    }

    if (frame % 90 === 0 || frame === totalFrames - 1) {
      console.log(`  Frame ${frame + 1}/${totalFrames} (${((frame + 1) / totalFrames * 100).toFixed(0)}%)`);
    }
  }

  ffmpeg.stdin.end();
  await ffmpegDone;
  await browser.close();
  console.log(`Video render complete: ${OUTPUT_MP4}`);
}

main().catch((err) => {
  console.error('Render failed:', err);
  process.exit(1);
});
